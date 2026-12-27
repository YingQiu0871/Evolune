# Evolune（月序）

> 面向 Android 与 Wear OS 的激素用药记录、提醒和浓度趋势工具。

[![Build Debug APK](https://github.com/YingQiu0871/Evolune/actions/workflows/apkdebug.yml/badge.svg?branch=main)](https://github.com/YingQiu0871/Evolune/actions/workflows/apkdebug.yml)
[![GitHub Downloads](https://img.shields.io/github/downloads/YingQiu0871/Evolune/total?style=flat&logo=github&label=Downloads)](https://github.com/YingQiu0871/Evolune/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](../../LICENSE)

Evolune 是一个以本地数据为中心的 Android/Wear OS 用药记录工具。它用于记录日常用药、管理周期方案、安排提醒，并通过药代动力学模型展示雌二醇浓度的历史与预测趋势。所有个人记录默认保存在本机。

> [!IMPORTANT]
> Evolune 仅用于学习、研究和个人记录，不构成诊断、处方或治疗建议。医疗相关决策请咨询具备资质的专业人士，并以实际检验结果为准。

当前发布与实现边界以 [Current Status](CURRENT_STATUS.md) 为准。

> [!NOTE]
> v1.0 的 Phone/Wear Data Layer 应用身份不一致问题已在 v1.1 开发主线修复：Phone 与 Wear 安装包使用同一应用 ID；Wear Kotlin namespace 保持独立。已安装 v1.0 Wear APK 的用户仍需执行一次卸载/重装，Phone 应用及其 Room 数据不受影响。详见 [Wear v1.1 身份迁移说明](WEAR_V11_MIGRATION.md)。

## 当前稳定版本

**Evolune v1.12.0** 已于 2026-10-24 发布，请从 [Evolune v1.12.0 GitHub Release](https://github.com/YingQiu0871/Evolune/releases/tag/v1.12.0) 下载经过签名的 Phone APK 与 Wear APK（并附 `SHA256SUMS.txt`）。上一封存发布版为 [v1.11.1](https://github.com/YingQiu0871/Evolune/releases/tag/v1.11.1)。

v1.12.0 新增「化验结果」记录（历史页入口，独立数据库 `evolune_labs`），以及实验性、默认关闭的「按化验校准 E2 曲线」开关，校准参数尚待独立科学审阅；含化验结果的加密备份为 payload schema v3，旧版本无法恢复。另修复预测性返回时页面透出下层的问题。详见 [v1.12.0 发布说明](v1.12.0/V1120_RELEASE_NOTES.md)。

v1.11.1 是修复版本：「记录」页恰好新增一条记录时自动滚动到该记录。v1.11.0 为五个主页面的顶栏与底部导航栏加入毛玻璃效果，并把记录/方案变化后的 Widget 刷新与手表同步移出主线程；v1.10.0 新增默认关闭的 CPA 估算曲线、历史页返回保留位置与设置页按用途重排。v1.10–v1.11.1 均无 Room schema 迁移、无备份或 Portable 格式变化，E2 用药计算语义不变。此前 v1.6 Widget Gallery 已通过独立复审、真实 Phone/Wear 覆盖安装与项目负责人真实手表验收；v1.7 History & Insights、v1.8 全局卫生与 v1.9 维护清理亦已发布。

GitHub Actions 的 `Build Debug APK` 产物只用于开发和测试。Debug 与 Release 使用不同的应用 ID 和签名，可同时安装，但数据不会自动互通。

## 主要功能

- **用药记录**：添加、编辑和删除用药事件。
- **历史、时间线与洞察**：按日历日查看计划时点与实际摄入，按月浏览时间线，查看 7/30/90 天事实性汇总；不输出依从率评分。
- **回顾性 PK**：基于所选历史区间的已记录摄入重建模型估算浓度曲线（不是实测血药浓度）。
- **多种给药途径**：支持肌肉注射、口服、舌下含服、透皮凝胶及贴片应用或移除。
- **用药方案**：创建每日、每周或自定义间隔方案，并配置稳定、有序的用药时间槽。
- **提醒与签到**：根据启用的方案安排系统通知，并可从通知快速确认本次用药。
- **浓度趋势**：根据药物、剂量、途径、体重和历史记录计算当前浓度及未来趋势。
- **CPA 估算曲线（可选，默认关闭）**：在首页浓度图上叠加醋酸环丙孕酮估算虚线（右侧 ng/mL 轴），只计入明确标为 CPA 的记录与方案；属于模型估算，会低估单次服药峰值，不影响 E2 数值、Widget、Wear 与回顾性 PK。
- **桌面小组件**：四个独立入口显示今日计划、下一次服药、当前 E2 和 E2 趋势；支持独立外观配置、响应式布局和快速记录。
- **Wear OS 支持**：Wear App、三个新 Tile、兼容 E2 曲线 Tile 和三个 Complication；支持确认、撤销和 occurrence 级“跳过本次”。
- **数据导入导出**：Evolune Portable JSON v1（导出与增量导入）和 CSV v1（仅导出）；并保留通过文件或剪贴板导入、导出旧版 JSON 的路径，兼容 `hrt.mahiro.uk` 数据格式。
- **同步与备份**：可选 Health Connect 前台体重读取；原生加密备份与恢复预览；手动 Google Drive 备份/恢复。
- **个性化设置**：设置页按血药浓度计算、外观、备份与数据、关于与帮助四组排列；深浅色/OLED 主题、Dynamic 取色与 8 个预设配色、12/24 小时制、自动检查更新，以及包含功能教程与首次引导的「使用帮助」。主页面顶栏与底部导航栏为毛玻璃效果。

生产代码由 `app` 和 `wear` 两个 Android application 模块及共享的 `experience-core` 模块组成。Phone Room/Repository 是唯一事实来源；Wear 使用版本化快照、可重建缓存和 Data Layer 动作协议。

## 系统要求与身份

- 手机端：Android 12 及以上（`minSdk = 31`），应用 ID `io.github.yingqiu0871.evolune`
- 手表端：Wear OS / Android API 30 及以上（`minSdk = 30`），应用 ID `io.github.yingqiu0871.evolune`（Kotlin namespace `io.github.yingqiu0871.evolune.wear`）
- v1.12.0：Phone `versionCode = 101120000`；Wear `versionCode = 1101120000`
- 历史 v1.0.0：Phone/Wear 使用 `versionCode = 10060`；不代表当前升级目标。

## 快速上手

1. 在“设置”中填写体重，用于浓度模型计算。
2. 在“记录”中添加已有的用药记录。
3. 在“方案”中创建未来计划，并按需启用提醒。
4. 返回“主页”查看当前浓度、历史曲线和未来预测。
5. 在“历史”中回看已记录的用药活动，并按需进入时间线、洞察或回顾性 PK。
6. 在“设置 → 备份与数据”中按需使用 Portable JSON/CSV 导出与导入、Health Connect 或 Google Drive 加密备份/恢复；恢复前检查预览并保管好备份口令。
7. 在桌面小组件选择器选择四类入口；在手表添加 Tile 或编辑支持 Short Text 的表盘槽位。详见 [快速开始](QUICK_START_GUIDE.md)。

## 本地开发构建

构建环境：JDK 21、Android SDK 36 和 Git。JDK 21 由 `gradle/gradle-daemon-jvm.properties`（`toolchainVersion=21`）指定，CI 工作流同样使用 JDK 21；模块的 `compileOptions` 字节码目标仍为 Java 11。

```powershell
.\gradlew.bat test assembleDebug
```

macOS / Linux 使用 `./gradlew test assembleDebug`。Debug APK 通常位于：

```text
app/build/outputs/apk/debug/app-debug.apk
wear/build/outputs/apk/debug/wear-debug.apk
```

Release signing 需要项目维护者控制的持久外部签名身份；开发者不应以 Debug 签名或临时密钥替代正式发布签名。

## 项目结构

```text
app/      Android 手机端、桌面小组件、提醒、Room、Repository 与 PK 模型
wear/     Wear OS Tile、方案/浓度缓存与手机 Data Layer
experience-core/  共享 occurrence、展示契约与版本化 Wear 协议
docs/     当前文档、历史设计、工程报告与来源记录
reviews/  外部审阅报告和逐项处置记录
```

项目使用 Kotlin、Jetpack Compose、Room、DataStore、Kotlin Serialization、Android RemoteViews、Wearable Data Layer 和 Wear Tiles。

## 数据与隐私

- 用药记录、方案和设置保存在设备本地；主库 `AppDatabase`（`evolune_database`，Room v3）是核心事实来源。化验结果保存在独立库 `LabDatabase`（`evolune_labs` v1），不改主库 schema。
- Health Connect 只在前台显式授权后读取体重；用药数据仍由 Phone 管理。
- Google Drive 仅提供用户主动的加密备份/恢复；不提供后台或实时云同步。
- 网络访问用于 GitHub 更新检查以及用户授权的 Google Drive 备份/恢复等已实现服务。
- 导出的 JSON 文件由用户自行保存和管理，内容可能包含敏感健康数据。
- 当前数据库使用 Room 默认存储，未启用 SQLCipher 或其他数据库透明加密。
- Phone 与 Wear 的 Android Auto Backup 和设备迁移规则排除全部应用私有数据；该规则不禁用应用内的 JSON 导出/导入或原生加密备份。

## 当前限制

- Health Connect 前台体重读取和手动 Google Drive 加密备份已在 v1.2 发布；后台读取、用药写入和实时云同步不在当前范围。
- Phone Widget Completion 与 Widget Gallery 已分别在 v1.1 和 v1.6 完成并关闭。
- 轻量 Wear OS App、Tile/Complication Gallery 与 Data Layer 动作已进入 v1.6 稳定版本。
- History & Insights（v1.7）、全局卫生（v1.8）、维护清理（v1.9）、CPA 估算曲线与设置重排（v1.10）、毛玻璃导航栏（v1.11）以及化验结果与实验性 E2 校准（v1.12.0）已发布并封版。
- v1.2–v1.12.0 的已发布历史以 [Roadmap](ROADMAP.md) 为准；CPA 曲线仅显示在首页浓度图，不进入备份/导出，不提供 Widget、Wear 或回顾性 PK 中的 CPA 显示。
- Tracked Date 仍为 deferred，没有实体或产品入口。
- PK 2.0 个性化：v1.12.0 加入化验结果与默认关闭的 E2 幅度校准（仅首页与回顾性页面；PKState、Widget、Wear 不校准）；个人清除率拟合评估后暂不实现。

## 常见问题

### 为什么曲线与实际化验结果不同？

模型使用通用参数进行估算，个体吸收、代谢、给药误差和检测时间都会造成偏差。请以实际检验结果和专业医疗建议为准。

### 为什么没有收到提醒？

请确认方案已经启用，并检查通知权限、精确闹钟权限及设备的后台省电限制。

### 如何迁移或备份数据？

在“设置 → 备份与数据”使用 JSON 数据交换或 Google Drive 加密备份/恢复。两种格式的覆盖范围不同，不能把兼容 JSON 当成完整原生备份；恢复前核对预览，并保存备份口令。Android Auto Backup 和设备迁移不会复制 Evolune 私有数据。

## 致谢与许可证

- 上游项目：[NaiveTomcat/HRTTracker](https://github.com/NaiveTomcat/HRTTracker)
- 灵感来源：[SmirnovaOyama/Oyama-s-HRT-Tracker](https://github.com/SmirnovaOyama/Oyama-s-HRT-Tracker)
- PK 参考实现：[LaoZhong-Mihari/HRT-Recorder-PKcomponent-Test](https://github.com/LaoZhong-Mihari/HRT-Recorder-PKcomponent-Test)

Evolune 是 HRTTracker 的独立延续与大规模重构。当前由盈秋（[`YingQiu0871`](https://github.com/YingQiu0871)）维护，公共仓库为 [`YingQiu0871/Evolune`](https://github.com/YingQiu0871/Evolune)。Git 历史直接继承 `upstream/master` 的 MIT 基线，公开包名为 `io.github.yingqiu0871.evolune`。

当前 PK 实现实质上派生自 HRT-Recorder-PKcomponent-Test。2026-08-14，原作者明确授权 Evolune 使用、复制、修改、移植、二次开发、分发修改后的源代码和编译后的应用，并将相应衍生代码按 MIT License 开源发布；授权仅覆盖作者本人拥有相关权利或有权授权的内容。项目保留来源及相关贡献者的归属、版权和许可说明。该授权不表示整个上游仓库自动变为 MIT，也不代表第三方贡献者授予权利。

根 [MIT License](../../LICENSE) 适用于 Evolune 自有工作、兼容继承内容及上述明确授权范围内的相应衍生代码。详见 [NOTICE](../../NOTICE)、[来源追踪记录](../SOURCE_PROVENANCE.md) 与 [第三方许可证与通知](../../THIRD_PARTY_NOTICES.md)。

## 文档索引

### Current documentation

- [Current Status](CURRENT_STATUS.md)
- [截至 v1.6 的版本回顾与文档盘点](DOCUMENTATION_REVIEW_V16_2026-09-12.md)
- [完整文档索引](DOCUMENTATION_INDEX.md)
- [Wear v1.1 身份迁移说明](WEAR_V11_MIGRATION.md)
- [产品概览](PRODUCT_OVERVIEW.md)
- [架构](ARCHITECTURE.md)
- [功能矩阵](FEATURE_MATRIX.md)
- [路线图](ROADMAP.md)
- [架构决策记录](DECISIONS.md)

### Provenance / licensing

- [来源追踪记录](../SOURCE_PROVENANCE.md)
- [NOTICE](../../NOTICE)
- [第三方许可证与通知](../../THIRD_PARTY_NOTICES.md)

### Historical design / evidence

- [Pre-v1 Migration Plan](MIGRATION_PLAN.md)
- [Phase 0 Report](../PHASE_0_REPORT.md)
- [Phase 1 reports](../phase-reports/)
- [External review records](../../reviews/)
