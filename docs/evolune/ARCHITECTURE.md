# 架构

本文描述截至 v1.12.0 的生产架构（2026-12-27 更新；v1.6 基线于 2026-09-12 盘点，v1.7–v1.12.0 增补），历史兼容路径单独标注。事实依据为 v1.12.0 发布源码（`main` 合并提交 `ba6e501`）、v1.6.0 盘点与 [Current Status](CURRENT_STATUS.md)。

## Current Architecture (v1.6 baseline, extended through v1.12.0)

### 模块与逻辑边界

仓库包含 `:app`、`:wear` 两个 Android application 模块和共享 JVM 模块 `:experience-core`。后者承载 occurrence、共享展示和版本化 Wear 契约；Room 实现及用药 Repository 仍在 app 内。进一步物理拆分仍是候选：

```mermaid
flowchart TD
    PhoneUI["Phone UI / ViewModel"] --> Actions["Application actions"]
    Reminder["Reminder receivers"] --> Actions
    Widget["RemoteViews Widget"] --> Actions
    WearBridge["Phone Wear Data Layer"] --> Actions
    Actions --> DataAPI["core.dataapi Repository contracts"]
    RoomRepo["data.repository Room implementations"] --> DataAPI
    RoomRepo --> Room["AppDatabase Room v3"]
    LabRepo["Room lab repository"] --> LabDb["LabDatabase evolune_labs v1"]
    Room --> Domain["core.model domain objects"]
    Domain --> PkAdapter["DomainDoseEventToPkAdapter"]
    PkAdapter --> PK["PK simulation"]
    LabDb --> Calibration["optional E2 amplitude calibration"]
    PK --> Calibration
    Calibration --> HomeRetro["Home / Retrospective PK display"]
    Domain --> Widget
    Domain --> WearBridge
    WearBridge <--> Wear["Wear App / Tiles / Complications / derived cache"]
```

- `core.model` owns `DoseEvent`, `MedicationPlan`, `ScheduledDoseSlot` and related enums.
- `core.dataapi` owns Repository contracts and typed business results without exposing Room types.
- `data.repository` implements the contracts using Room entities, DAOs, mappings and transactions.
- `application` owns action orchestration and replay policies.
- `app` remains the composition root through `ProductionRepositoryProvider` and Android entry points.
- `history` (app package) owns the shared read side added in v1.7: `HistoryReadService`, projection/presentation models and the History, Timeline, Insights and Retrospective PK view models. Pure, Android-free projection, occurrence matching and insights aggregation live in `:experience-core`.

The target dependency direction `consumer -> core.dataapi <- Room implementation` is implemented as package boundaries. Further Gradle extraction remains optional future work.

### Room v3 as source of truth

`AppDatabase` is version 3 with `exportSchema = true` and three entities: `DoseEventEntity`, `MedicationPlanEntity`, and `ScheduledDoseSlotEntity`. The production file name is `evolune_database`. Schemas 2 and 3 are tracked in `app/schemas/`. This main database remains the medication-data source of truth; v1.12.0 did not change its schema or migration chain.

Since v1.12.0, lab results live in a separate Room database: `LabDatabase` version 1, file name `evolune_labs`, one entity `LabResultEntity`. It is kept apart so the sealed `AppDatabase` v3 schema, its migrations and downgrade safety stay untouched; an older app version never opens `evolune_labs`. Lab rows are not a second medication authority. Wear preferences, Widget render state and external JSON remain caches or exchange formats, not competing sources of truth.

The v2-to-v3 migration:

- validates all legacy event times and plan time lists before backfill;
- adds authoritative epoch-millisecond time and domain metadata while retaining compatibility columns;
- creates stable scheduled-dose slots;
- fails and rolls back on invalid legacy values instead of guessing, clamping, or dropping records;
- is covered by migration matrices and an explicit copy-based repair tool for exceptional v2 databases.

### Domain and persistence mapping

`DoseEvent.occurredAt: Instant` is authoritative. Optional `zoneId`, `localDate`, and `slotId` express calendar and schedule context; `source`, `status`, and `revision` express origin and update semantics. `DomainDoseEventToPkAdapter` is the explicit conversion boundary to the legacy PK hour representation.

`MedicationPlan.slots` is an ordered aggregate. Each slot's `position` must match its list index and its local time has minute precision. UUIDv5 provides deterministic slot identity for migration and repeated mapping. The persisted namespace input contains the historical `io.github.yuninggu.evolune` string and is intentionally immutable for compatibility.

Room event insert distinguishes `Inserted`, `Idempotent`, `Conflict`, and `Invalid`. Updates verify the expected revision and return explicit no-change, missing, invalid, or revision-conflict outcomes. Plan saves replace plan and slots in one transaction and verify the reloaded aggregate.

### Persistence before side effects

Phone UI, reminder, Widget and Wear record actions converge on typed application actions and Repository contracts. An action is accepted only after Room insert/idempotency policy succeeds. Widget refresh, toast/notification work, DataItem acknowledgement and other platform effects happen afterward; side-effect failure does not reinterpret a committed record as unpersisted.

### History, Insights and Retrospective PK (v1.7+)

History, Timeline, Insights and Retrospective PK are read-only consumers of one shared historical projection. They never write medication data and do not change the Room schema.

- **Authority.** Recorded intake (`DoseEvent`) is the historical authority; the current plan is schedule context only and cannot rewrite the past. Unmatched recorded events stay visible with their real source. `ReminderSkipStore` is short-term, non-authoritative state and cannot fabricate long-term skipped or missed history.
- **Time semantics.** A plan's wall-clock `HH:mm` and the valid instant it represents are separate concepts; DST fall-back keeps the earlier-offset occurrence materialization. Event time remains an absolute epoch-millisecond instant.
- **Matching.** Occurrence matching runs in bounded stages: (1) exact slot plus local date, (2) slot with a bounded one-hour adjustment, (3) null-slot bounded one-hour matching, (4) null-slot same-day legacy fallback. Every result carries provenance (exact, bounded, legacy or unmatched); cross-local-date legacy/null-slot matches are shown as inferred, never as exact. Future occurrences are classified as future context, not as missed doses.
- **Range reads.** History reads use two channels: a persisted `localDate` range widened by one day, plus an instant window widened around the requested range. Results are unioned and deduplicated by event ID, which keeps old rows with null local dates readable without a new schema index (the cost is a table scan, recorded as a deferred item).
- **Consumers.** Insights aggregates 7/30/90-day factual counts (no adherence rates). Retrospective PK reuses the production PK engine through the existing adapter over the recorded intake of the chosen range; it is always presented as a model estimate.
- **Ownership and dispatch (v1.8.0).** One Activity-owned `MainFeatureServices` graph shares `HistoryReadService` across History, Timeline, Insights and Retrospective PK. Room owns its query executors; post-query History projection and Retrospective PK run on `Default`. Home simulation also runs on `Default` with cooperative cancellation, and Home clock and boundary refresh follow the lifecycle. Startup restore keeps the reviewed `runBlocking(IO)` gate.
- **Export.** `export/` provides Evolune Portable JSON v1 (export and additive import with full prevalidation and stable event IDs) and CSV v1 (export only); it is independent of the encrypted `.evbackup` format.
- **Theme.** `theme/palette/` is the shared palette authority for the app and Widgets (Dynamic plus eight presets, and a legacy built-in theme preserved for upgrades). Theme state is part of backup schema v2; v1 backups remain restorable.
- **Refresh and scroll position (v1.10.0).** Returning to History from Insights, Retrospective PK or Timeline keeps the list position, and a refresh keeps already-loaded content instead of swapping in a loading placeholder (a deliberate adjustment of the v1.7 Phase A loading-state behavior).

### Optional CPA estimated curve (v1.10+)

A default-off cyproterone acetate (CPA) estimate shown only on the Home chart. Frozen semantics are in [v1.10/V110_CPA_CURVE_PLAN.md](v1.10/V110_CPA_CURVE_PLAN.md).

- **Separate path.** `pk/cpa/CpaPk.kt` (`CpaPkParameters`, `CpaSimulator`, `CpaSeries`, `isCpaEvent`/`isCpaPlan`) is an oral one-compartment Bateman model with Androcur-derived parameters (terminal t½ 43.9 h, F 0.88, Vd 13.3 L/kg, ka 1.0 h⁻¹). It never enters `PkSimulationCalculator`, `PKState` or `SimulationEngine`; the E2 engine and its golden tests are unchanged. The model underestimates single-dose peaks and is always labelled as an estimate.
- **Selection.** Only recorded anti-androgen events and enabled plans whose type code is CPA (`0.0`); missing or unknown type codes are never treated as CPA. No Room, backup or Portable format change.
- **Orchestration.** `HRTViewModel.cpaState` is computed on `Default` with cooperative cancellation only while `UserSettings.showCpaCurve` is true, on the same time grid as E2; otherwise it is `null` and no CPA work runs.
- **Presentation.** `ConcentrationChart` draws the series on its own right-hand ng/mL axis (E2 keeps pg/mL on the left; values are never summed). Widgets, Wear, Retrospective PK, Insights and History do not show it.
- **Setting.** `showCpaCurve` (DataStore key `show_cpa_curve`) is a local display preference: not written by the backup codec, not touched by `replaceSettings` on restore, not exported.

### App shell and navigation chrome (v1.10–v1.12)

- **Settings (v1.10.0).** The Settings page is grouped by purpose: concentration estimate (body weight, Health Connect weight sync, CPA curve), appearance, backup & data (Google Drive first; legacy Mahiro JSON import/export collapsed by default) and help & about. The former feature-tutorial and guide rows are one Help entry (`HelpScreen`, a full-screen child route) that links to the feature tutorial and the first-run guide.
- **Frosted bars (v1.11.0).** On the five primary tabs, content draws under the top app bar and the bottom navigation bar; in the navigation-rail (wide) layout only the top bar is frosted and the rail stays opaque. `ui/components/FrostedChrome.kt` records the content into a Compose `GraphicsLayer` and each bar redraws the part behind it through a RenderEffect blur under a 60% surface tint; scroll containers pad by the bar heights. No new dependency. Full-screen child routes keep the opaque, space-reserving layout.
- **Records list (v1.11.1).** When exactly one record is added, the Records list scrolls to it; first composition and multi-record imports do not scroll.
- **Predictive back (v1.12.0).** Every `NavHost` destination is registered through `opaqueComposable`, which wraps the page in a full-size `Box` painted with `MaterialTheme.colorScheme.surface`. During a predictive back gesture the popping and revealed entries are composed together; a transparent root would show the page underneath. Edges that show or hide the primary navigation chrome still use `EnterTransition.None` / `ExitTransition.None` (`PrimaryNavigationChrome.changes`); same-geometry edges keep the settled page motion.

### Lab results and experimental E2 calibration (v1.12.0)

Lab results are recorded from History (`LAB_RESULTS_ROUTE`) and persisted through `RoomLabResultRepository` into `LabDatabase`. Testosterone units may be stored; only estradiol units (pg/mL, pmol/L) can enter E2 calibration.

- **Default off.** Settings toggle `calibrateE2Curve` (`UserSettings.calibrateE2Curve`, DataStore key `calibrate_e2_curve`) defaults to `false`. While it is off, the lab database is not read and Home / retrospective curves match the uncalibrated model.
- **Multiplicative display layer.** When on, `E2CurveCalibrationCalculator` compares each comparable E2 lab with the uncalibrated model at the draw time, using the unchanged `SimulationEngine` and the full recorded dose history. `E2Calibrator.apply` scales concentrations and AUC by the fitted amplitude; the time grid is unchanged. Home applies that scale only to the displayed `SimulationResult`. Retrospective PK scales the approved series the same way. Calibration is never merged into `PKState`.
- **`SimulationEngine` is not modified.** Calibration is a separate layer on model output. The production E2 engine, its parameters and golden numerics stay as they were.
- **Widget and Wear stay uncalibrated.** Widget snapshot loading and Wear publication consume `PKState` / the uncalibrated model. They do not read `e2Calibration` or lab-fitted scale.
- **Experimental.** σ/τ remain engineering reference values pending independent scientific review. Personal clearance fitting and lab time weighting were evaluated and are not implemented. A calibrated curve is still a model estimate.

### Widget pipeline

The phone Widget is a RemoteViews AppWidget. `WidgetSnapshotLoader` reads enabled plans, their today's occurrences and PK events through Repository contracts, then builds a chronological responsive/scrollable snapshot with current concentration. Quick actions use a deterministic occurrence identity, validate plan and slot/date state, persist a `source=WIDGET` event with the actual click time, and only then refresh Widgets and show feedback.

Since v1.11.0, `requestEvoluneWidgetUpdate` switches to `Dispatchers.Default` itself, so the in-app refresh after every dose-event or plan change no longer runs on the main thread; the receiver-driven path already ran in the background. There is no separate Widget database and no production DAO bypass. v1.6 registers four providers:
`EvoluneWidgetReceiver` (today plan, preserving the old component), `NextDoseWidgetReceiver`,
`CurrentE2WidgetReceiver` and `PkChartWidgetReceiver`. Each instance retains independent appearance.
Today completion is part of today plan, not a fifth picker entry. `WidgetPresentation`/`WidgetUiMapper` and
the PK chart renderer consume the shared snapshot; the 48-hour/25-point display sampling does not
change PK mathematics. Glance is not the shipped renderer.

The final next-dose widget binds its panel to OPEN_APP only; direct confirmation is available in the
today-plan widget. Phone confirmation is gated twice: presentation must be `AVAILABLE`, and the action handler checks
current availability, occurrence identity and local date again before writing. Wear App/new Tiles
retain their versioned `UPCOMING`/`DUE` confirmation contract; do not silently unify these rules.

### Wear pipeline

The legacy v1.0 path remains available for compatibility:

```mermaid
sequenceDiagram
    participant Phone as Phone repositories
    participant Bridge as Phone Data Layer
    participant Watch as Wear cache / Tile
    Phone->>Bridge: Build enabled-plan + PK snapshot
    Bridge->>Watch: Put /hrt/plans DataItem
    Watch->>Watch: Persist cache and refresh Tile
    Watch->>Bridge: Put /hrt/dose-actions/<actionId>
    Bridge->>Bridge: Validate URI and payload identity
    Bridge->>Phone: Insert or accept eligible replay
    Phone-->>Bridge: Accepted / conflict / failure
    Bridge->>Bridge: Refresh Widget after acceptance
    Bridge->>Watch: Delete only the accepted action DataItem
```

The Wear action ID is also the stable DoseEvent ID. A matching previously accepted Wear event is replay-safe; a collision with different source/time is a conflict. The exact action DataItem is deleted only after persistence and the accepted side effect complete. Invalid, conflicting or failed actions remain undeleted; failed deletion is retried when the DataItem is observed again.

The legacy transport above does not describe all current Wear traffic. Since v1.3,
`experience-core/.../wear/WearAppProtocol.kt` defines protocol version 1 with separate
`/hrt/v1/wear-app/snapshot` and `/hrt/v1/wear-app/request` paths. Confirmation and undo have their
own contracts and Phone handlers, producer/revision checks and replay-safe results. v1.6 adds optional
snapshot tag 11 `todaySummary`; its denominator comes from Phone's full-day occurrences, not the
truncated upcoming list (maximum five occurrences).

On Phone, the Wear App snapshot publication and Wear dashboard sync that `MainActivity` launches after dose-event or plan changes capture their inputs and run on `Dispatchers.Default` since v1.11.0; the Wear module itself is unchanged.

`WearAppStore` is a rebuildable cache. Three new Tile services and three Short Text Complication
providers consume it and share refresh coordination. The old `DoseTileService` component remains.
Each Tile has a preview resource and Evolune icon in the production manifest. Snapshot refresh is
gated by Applied; action-result refresh accepts Applied/Duplicate under the existing policy.

v1.6 skip requests use `/hrt/v1/wear-app/skip-notification`. Phone validates the exact occurrence,
persists reminder suppression in `ReminderSkipStore`, cancels the matching alarm and filters delivery
and rescheduling races. Skip does not create a DoseEvent or count as a recorded dose. This Phone-side
reminder state is not a Wear medication database.

### JSON compatibility boundary

Mahiro JSON v1 has its own DTO, codec and domain adapter. Import maps legacy hour timestamps to `occurredAt`, marks source as `JSON_V1`, applies defined defaults for metadata absent from v1, and reports per-item conflict/invalid results. Export projects domain events back to the representable v1 form and explicitly rejects unrepresentable data.

### Backup and security boundary

Phone and Wear Manifests exclude private app domains from Android Auto Backup and device transfer.
This does not disable app-controlled backup. Since v1.2, `EvoluneBackupCodec` handles a versioned
encrypted envelope; `BackupRestoreCoordinator`, B2 restore transactions/journal and `PostRestoreCoordinator`
handle preview, validation, recovery and derived-state refresh. Google Drive is a manual, explicitly
authorized `appDataFolder` provider with read-back verification and three-generation retention.
It is separate from Mahiro JSON v1 exchange and does not implement background or real-time cloud sync.

Since v1.12.0, a backup payload that includes lab results is written as payload schema v3
(`PAYLOAD_SCHEMA_VERSION_LAB_RESULTS = 3`) with a `labResults` array. Lab-free payloads stay schema v2.
Readers accept v1, v2 and v3. Restoring a v3 backup replaces the lab database; restoring v1/v2 leaves
`evolune_labs` untouched. When the restore state includes lab results, the restore journal is format v2 so startup recovery can restore both databases.
Mahiro JSON v1 import/export carries `labResults`.

`AndroidHealthConnectWeightProvider` and `HealthConnectWeightSyncCoordinator` implement optional
foreground weight reads, with permission/provider states and local/manual freshness protection.
Neither Health Connect nor Drive becomes the authority for medication facts.

The Room database is not SQLCipher-encrypted. Release signing uses a persistent external identity and never falls back to Debug signing. Provenance and publication boundaries are recorded in [Decisions](DECISIONS.md) and [Source Provenance](../SOURCE_PROVENANCE.md).

## Future Architecture and Completed Evolution

### v1.1: Phone Widget Completion (completed)

- Existing Room/domain/repository source-of-truth architecture remains.
- Widget remains a derived presentation/action surface.
- Occurrence-driven rows, multi-slot independence, responsive/scrollable layouts and per-widget configuration are complete.
- Occurrence-scoped actions use actual click time and persistence-before-side-effects.
- Do not place the full Wear App here.

### v1.2: Google Integration & Data Continuity

Shipped as v1.2.0 on 2026-08-28. The implementation is wired from MainActivity and Settings' Sync & Backup screens.

Health Connect and Google cloud backup are separate batches:

- Health Connect reads authorized weight in the foreground; medication/PHR writes and background reads are outside the shipped scope.
- Native encrypted backup and manual Google Drive restore include validation, recovery and explicit authorization. SQLCipher and real-time cloud sync remain unimplemented.
- Health Connect and backup remain separately gated batches.

### v1.3: Wear OS Companion App

Shipped independently as v1.3.0; v1.3.1 corrected the Wear APK installation defect. These are implemented boundaries, not a future App proposal.

- Wear App consumes Phone-derived state/snapshots.
- Phone Room remains the authoritative source.
- Wear may cache last-known state; the cache is not authoritative.
- occurrence actions/undo resolve through authoritative Phone persistence.
- Keep the existing Tile alongside the App.
- Avoid creating an independent competing Wear database.

### v1.4: Onboarding / Terms / Permission Guidance

Shipped. Onboarding/tutorial state is separate from business data and is not restored as medication facts.

- presentation/platform flow;
- contextual permission requests;
- no new health-data authority.

### v1.5: Stability / Performance / Cleanup

Shipped with a recorded Energy/background owner waiver; no battery improvement is inferred from it.

Architecture changes here should be justified by measured/tested benefit, not refactoring for its own sake.

### v1.6: Widget Gallery

Shipped: four Phone providers, three new Tiles plus the compatible legacy Tile, and three Complications reuse shared presentation/domain boundaries. The [final gate](v1.6/V16_FINAL_RELEASE_GATE_2026-09-09.md) records actual evidence and product scope changes.

### v1.7: History & Insights (completed; v1.7.1–v1.7.4 maintenance)

Shipped as v1.7.0 (2026-09-17) and refined through v1.7.4. The shared historical projection, matching provenance, History/Timeline/Insights/Retrospective PK surfaces, Portable JSON/CSV export, flat Settings with app color schemes, and navigation stability/motion are implemented boundaries described in "History, Insights and Retrospective PK" above. Room schema and PK numerics were not changed.

### v1.8: Global hygiene (completed)

Shipped as v1.8.0 (2026-09-26): dispatcher ownership for History and Retrospective PK, empty-future reuse, lifecycle-aware Home clock, cooperative cancellation of Home simulation, Room/Wear boundary checks, and a fix so an interrupted restore no longer blocks startup (restore is journaled: prepare, write a PREPARED journal, replace Room, replace settings, verify, mark COMMITTED, delete the journal; a leftover PREPARED journal is rolled back at the next launch).

### v1.9: Maintenance (completed)

Shipped as v1.9.0 (2026-09-28): checkout-reproducible tests (path-scoped line-ending rules and a source-read seam so golden byte fixtures are deterministic on CRLF checkouts), removal of one redundant direct dependency declaration (still provided transitively by Compose) and of unused Glance catalog metadata and obsolete Glance/ActionCallback ProGuard rules. No schema, backup-format or medication-semantics change. Deferred with no demonstrated benefit: E-01 duplicated lifecycle bridges and T-03 device-test sleeps. v1.9.1 (2026-09-29) removed dead code, unused resources and imports without architectural change.

### v1.10: Optional CPA curve, History and Settings (completed)

Shipped as v1.10.0 (2026-09-30). The CPA candidate first proposed in an early v1.7 draft was implemented after a Phase 0 audit and an independent parameter review against the Androcur product information (an external reference project was used only for cross-checking): independent CPA series, same chart time domain/plot area, separate unit semantics, default off, E2 output unaffected whether on or off. See "Optional CPA estimated curve" above. History scroll-position return and the Settings regrouping shipped in the same release. No Room schema, backup or Portable format change; Wear module unchanged.

### v1.11: Frosted bars and off-main-thread sync (completed)

Shipped as v1.11.0 (2026-10-01): frosted-glass top and bottom bars on the primary tabs, and widget refresh plus Wear snapshot/dashboard sync moved off the main thread. v1.11.1 (2026-10-01) fixed the Records list so a newly added record scrolls into view. No Room schema, backup or Portable format change, no PK numerics change, Wear module unchanged.

### v1.12: Lab results, experimental E2 calibration and predictive back (completed)

Shipped as v1.12.0 (2026-10-24). Lab results use the separate `evolune_labs` v1 database; `AppDatabase` stays Room v3. Experimental default-off E2 amplitude calibration scales Home and retrospective display curves only and does not modify `SimulationEngine`. Widgets and Wear stay uncalibrated. Encrypted backups that include labs use payload schema v3. Predictive back no longer shows the page underneath: destinations are wrapped in `opaqueComposable`, and chrome show/hide edges keep the None transition. See the sections above and the [v1.12.0 release notes](v1.12.0/V1120_RELEASE_NOTES.md).

### Deferred evolution

- Gradle module extraction may follow stable package boundaries when build/test isolation justifies it.
- Tracked Date requires a separate product decision and domain design.
- Lab-based E2 amplitude calibration shipped in v1.12.0 as an experimental, default-off display option; σ/τ still await independent scientific review. Personal clearance fitting and lab time weighting were evaluated and are not implemented. A two-compartment CPA model, CPA on Widgets/Wear/Retrospective PK and other anti-androgen curves remain out of scope.
- SQLCipher requires a threat model and tested migration/key-recovery strategy.

Future work must preserve v1.0 migration compatibility, stable IDs, scoped PK attribution, sealed release history and the explicit publication boundary.
