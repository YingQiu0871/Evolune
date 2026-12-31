import SwiftUI

struct LabsView: View {
    @EnvironmentObject private var session: AppSession
    @State private var model: LabsViewModel?

    var body: some View {
        Group {
            if let model {
                LabsScreen(model: model)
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

    var body: some View {
        NavigationStack {
            List {
                if model.labs.isEmpty {
                    Text("还没有化验记录。雌二醇化验可用于可选的 E2 曲线校准。")
                        .foregroundStyle(.secondary)
                }
                ForEach(model.labs) { lab in
                    Button {
                        model.beginEdit(lab)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(String(format: "%g", lab.value)) \(DisplayFormat.labUnitTitle(lab.unit))")
                                .foregroundStyle(.primary)
                            Text(DisplayFormat.dateTime(lab.measuredAtEpochMillis))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            if let note = session.labNotes[lab.id], !note.isEmpty {
                                Text(note)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .onDelete { indexSet in
                    for index in indexSet {
                        model.delete(model.labs[index])
                    }
                }
            }
            .navigationTitle("化验")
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
}

struct LabEditorView: View {
    @ObservedObject var model: LabsViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                TextField("数值", text: $model.draft.valueText)
                    .keyboardType(.decimalPad)
                Picker("单位", selection: $model.draft.unit) {
                    ForEach(DisplayFormat.labUnits, id: \.wire) { item in
                        Text(item.title).tag(item.wire)
                    }
                }
                DatePicker("时间", selection: $model.draft.measuredAt)
                TextField("备注（可选）", text: $model.draft.note, axis: .vertical)
                if let message = model.validationMessage {
                    Text(message).foregroundStyle(.red)
                }
            }
            .navigationTitle(model.draft.id == nil ? "添加化验" : "编辑化验")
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
