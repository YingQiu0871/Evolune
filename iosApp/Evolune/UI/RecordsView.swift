import SwiftUI

struct RecordsView: View {
    @EnvironmentObject private var session: AppSession
    @State private var model: RecordsViewModel?

    var body: some View {
        Group {
            if let model {
                RecordsScreen(model: model)
            } else {
                ProgressView()
            }
        }
        .onAppear {
            if model == nil {
                model = RecordsViewModel(session: session)
            }
        }
    }
}

private struct RecordsScreen: View {
    @EnvironmentObject private var session: AppSession
    @ObservedObject var model: RecordsViewModel

    var body: some View {
        NavigationStack {
            List {
                if !model.enabledPlans.isEmpty {
                    Section("从方案快速记录") {
                        ForEach(model.enabledPlans) { plan in
                            HStack(alignment: .center, spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(plan.name)
                                        .font(.headline)
                                    Text(DisplayFormat.medicationSummary(
                                        route: plan.route,
                                        ester: plan.ester,
                                        doseMG: plan.doseMG,
                                        extras: plan.extras
                                    ))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                                }
                                Spacer(minLength: 8)
                                Button("记录") {
                                    model.quickRecord(plan: plan, slot: model.slots(for: plan).first)
                                }
                                .buttonStyle(.borderedProminent)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }

                if model.groupedEvents.isEmpty {
                    Section {
                        Text("还没有用药记录。可以点右上角添加，或从上方方案快速记录。")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    ForEach(model.groupedEvents, id: \.day) { group in
                        Section(group.day) {
                            ForEach(group.events) { event in
                                Button {
                                    model.beginEdit(event)
                                } label: {
                                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(DisplayFormat.compoundTitle(
                                                route: event.route,
                                                ester: event.ester,
                                                extras: event.extras
                                            ))
                                            .font(.headline)
                                            .foregroundStyle(.primary)
                                            Text(DisplayFormat.routeTitle(event.route))
                                                .font(.subheadline)
                                                .foregroundStyle(.secondary)
                                            Text(DisplayFormat.dateTime(event.occurredAtEpochMillis))
                                                .font(.footnote)
                                                .foregroundStyle(.secondary)
                                            if let note = session.eventNotes[event.id], !note.isEmpty {
                                                Text(note)
                                                    .font(.footnote)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        Spacer(minLength: 8)
                                        Text(DisplayFormat.doseLabel(event.doseMG))
                                            .font(.body.weight(.semibold))
                                            .foregroundStyle(.primary)
                                            .monospacedDigit()
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                            .onDelete { indexSet in
                                for index in indexSet {
                                    model.delete(group.events[index])
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("用药记录")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        model.beginCreate()
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("添加记录")
                }
            }
            .sheet(isPresented: $model.editorPresented) {
                DoseEventEditorView(model: model)
            }
        }
    }
}

struct DoseEventEditorView: View {
    @ObservedObject var model: RecordsViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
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
                    DatePicker("时间", selection: $model.draft.occurredAt)
                }
                Section("备注") {
                    TextField("可选", text: $model.draft.note, axis: .vertical)
                }
                if let message = model.validationMessage {
                    Section {
                        Text(message).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(model.draft.id == nil ? "添加记录" : "编辑记录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        if model.saveDraft() { dismiss() }
                    }
                }
            }
        }
    }
}
