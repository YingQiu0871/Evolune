import SwiftUI

struct PlansView: View {
    @EnvironmentObject private var session: AppSession
    @State private var model: PlansViewModel?

    var body: some View {
        Group {
            if let model {
                PlansScreen(model: model)
            } else {
                ProgressView()
            }
        }
        .onAppear {
            if model == nil {
                model = PlansViewModel(session: session)
            }
        }
    }
}

private struct PlansScreen: View {
    @EnvironmentObject private var session: AppSession
    @ObservedObject var model: PlansViewModel

    var body: some View {
        NavigationStack {
            List {
                if model.plans.isEmpty {
                    Text("还没有用药方案。添加后可开启本地提醒。")
                        .foregroundStyle(.secondary)
                }
                ForEach(session.plans) { plan in
                    HStack(alignment: .center, spacing: 12) {
                        Button {
                            model.beginEdit(plan)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(plan.name).font(.headline)
                                Text(DisplayFormat.medicationSummary(
                                    route: plan.route,
                                    ester: plan.ester,
                                    doseMG: plan.doseMG,
                                    extras: plan.extras
                                ))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                                Text(planScheduleSummary(plan, slots: model.slots(for: plan)))
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Toggle("启用", isOn: Binding(
                            get: { plan.isEnabled },
                            set: { enabled in
                                Task { await model.setEnabled(plan, enabled: enabled) }
                            }
                        ))
                        .labelsHidden()
                    }
                    .padding(.vertical, 2)
                }
                .onDelete { indexSet in
                    Task {
                        for index in indexSet {
                            await model.delete(session.plans[index])
                        }
                    }
                }
            }
            .navigationTitle("用药计划")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        model.beginCreate()
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("添加方案")
                }
            }
            .sheet(isPresented: $model.editorPresented) {
                PlanEditorView(model: model)
            }
        }
    }

    private func planScheduleSummary(_ plan: LocalMedicationPlan, slots: [LocalScheduledDoseSlot]) -> String {
        let times = slots.map(\.localTime).joined(separator: "、")
        let schedule: String
        switch plan.scheduleType {
        case "WEEKLY":
            let days = plan.daysOfWeek.compactMap { day in
                DisplayFormat.weekdays.first(where: { $0.java == day })?.title
            }.joined(separator: " ")
            schedule = "每周 \(days)"
        case "CUSTOM":
            schedule = "每 \(plan.intervalDays) 天"
        default:
            schedule = "每天"
        }
        return "\(schedule) \(times)"
    }
}

struct PlanEditorView: View {
    @ObservedObject var model: PlansViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("方案名称", text: $model.draft.name)
                    Picker("途径", selection: $model.draft.route) {
                        ForEach(DisplayFormat.routes, id: \.wire) { item in
                            Text(item.title).tag(item.wire)
                        }
                    }
                    if model.draft.route == "ANTIANDROGEN" {
                        Picker("抗雄药物", selection: $model.draft.antiAndrogenType) {
                            ForEach(DisplayFormat.antiAndrogens, id: \.code) { item in
                                Text(item.title).tag(item.code)
                            }
                        }
                    } else {
                        Picker("药物", selection: $model.draft.ester) {
                            ForEach(DisplayFormat.esters, id: \.wire) { item in
                                Text(item.title).tag(item.wire)
                            }
                        }
                    }
                    DoseInputRow(text: $model.draft.doseMGText)
                }
                Section("周期") {
                    Picker("周期", selection: $model.draft.scheduleType) {
                        ForEach(DisplayFormat.scheduleTypes, id: \.wire) { item in
                            Text(item.title).tag(item.wire)
                        }
                    }
                    if model.draft.scheduleType == "WEEKLY" {
                        ForEach(DisplayFormat.weekdays, id: \.java) { day in
                            Toggle(day.title, isOn: Binding(
                                get: { model.draft.daysOfWeek.contains(day.java) },
                                set: { on in
                                    if on { model.draft.daysOfWeek.insert(day.java) }
                                    else { model.draft.daysOfWeek.remove(day.java) }
                                }
                            ))
                        }
                    }
                    if model.draft.scheduleType == "CUSTOM" {
                        Stepper("间隔 \(model.draft.intervalDays) 天", value: $model.draft.intervalDays, in: 1...30)
                    }
                }
                Section {
                    ForEach(model.draft.reminderTimes) { item in
                        HStack(spacing: 12) {
                            DatePicker(
                                "提醒时间",
                                selection: Binding(
                                    get: { model.reminderDate(for: item.id) },
                                    set: { model.setReminderTime(id: item.id, date: $0) }
                                ),
                                displayedComponents: .hourAndMinute
                            )
                            .labelsHidden()
                            .monospacedDigit()
                            Spacer(minLength: 8)
                            Button {
                                model.deleteReminderTime(id: item.id)
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(.red)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("删除提醒时间 \(item.localTime)")
                        }
                    }
                    .onDelete { offsets in
                        model.deleteReminderTimes(at: offsets)
                    }
                    Button {
                        model.addReminderTime()
                    } label: {
                        Label("添加提醒时间", systemImage: "plus.circle.fill")
                    }
                } header: {
                    Text("提醒时间")
                } footer: {
                    Text("点按时间即可调整。点红色减号或向左滑动可以删除。")
                }
                Section {
                    Toggle("启用方案", isOn: $model.draft.isEnabled)
                }
                if let message = model.validationMessage {
                    Section {
                        Text(message).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(model.draft.id == nil ? "添加方案" : "编辑方案")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        Task {
                            if await model.saveDraft() { dismiss() }
                        }
                    }
                }
            }
        }
    }
}
