import SwiftUI

struct LabsView: View {
    @EnvironmentObject private var session: AppSession
    @State private var model: LabsViewModel?
    var showsOwnNavigationStack: Bool = true

    var body: some View {
        Group {
            if let model {
                LabsScreen(model: model, showsOwnNavigationStack: showsOwnNavigationStack)
            } else {
                ProgressView()
            }
        }
        .onAppear {
            if model == nil {
                model = LabsViewModel(session: session)
            }
        }
    }
}

private struct LabsScreen: View {
    @EnvironmentObject private var session: AppSession
    @ObservedObject var model: LabsViewModel
    var showsOwnNavigationStack: Bool

    var body: some View {
        if showsOwnNavigationStack {
            NavigationStack {
                labsList
            }
        } else {
            labsList
        }
    }

    private var labsList: some View {
        List {
            if model.labs.isEmpty {
                Text("还没有化验记录。雌二醇化验可用于可选的 E2 曲线校准。")
                    .foregroundStyle(.secondary)
            }
            ForEach(model.labs) { lab in
                Button {
                    model.beginEdit(lab)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(DisplayFormat.dateTime(lab.measuredAtEpochMillis))
                                .font(.headline)
                                .foregroundStyle(.primary)
                            if let note = session.labNotes[lab.id], !note.isEmpty {
                                Text(note)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 8)
                        Text("\(String(format: "%g", lab.value)) \(DisplayFormat.labUnitTitle(lab.unit))")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.primary)
                            .monospacedDigit()
                    }
                }
            }
            .onDelete { indexSet in
                for index in indexSet {
                    model.delete(model.labs[index])
                }
            }
        }
        .navigationTitle("化验记录")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    model.beginCreate()
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("添加化验")
            }
        }
        .sheet(isPresented: $model.editorPresented) {
            LabEditorView(model: model)
        }
    }
}

struct LabEditorView: View {
    @ObservedObject var model: LabsViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("数值") {
                        TextField("0", text: $model.draft.valueText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                    }
                    Picker("单位", selection: $model.draft.unit) {
                        ForEach(DisplayFormat.labUnits, id: \.wire) { item in
                            Text(item.title).tag(item.wire)
                        }
                    }
                    DatePicker("时间", selection: $model.draft.measuredAt)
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
            .navigationTitle(model.draft.id == nil ? "添加化验" : "编辑化验")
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
