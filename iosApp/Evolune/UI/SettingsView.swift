import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var session: AppSession
    @State private var backup: BackupViewModel?
    @State private var settingsModel: SettingsViewModel?

    var body: some View {
        Group {
            if let backup, let settingsModel {
                SettingsScreen(backup: backup, settingsModel: settingsModel)
            } else {
                ProgressView()
            }
        }
        .onAppear {
            if backup == nil {
                backup = BackupViewModel(session: session)
            }
            if settingsModel == nil {
                settingsModel = SettingsViewModel(session: session)
            } else {
                settingsModel?.refreshFromSession()
            }
        }
    }
}

private struct SettingsScreen: View {
    @EnvironmentObject private var session: AppSession
    @ObservedObject var backup: BackupViewModel
    @ObservedObject var settingsModel: SettingsViewModel

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink {
                        LabsView(showsOwnNavigationStack: false)
                    } label: {
                        LabeledContent("化验记录") {
                            Text(settingsModel.labCountSummary)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                } header: {
                    Text("健康数据")
                } footer: {
                    Text("雌二醇化验可用于可选的 E2 曲线校准。")
                }

                Section("浓度估算") {
                    WeightInputRow(text: $settingsModel.weightText)
                        .onChange(of: settingsModel.weightText) { _, _ in
                            settingsModel.weightTextDidChange()
                        }
                    HStack {
                        Button("保存") {
                            settingsModel.saveWeight()
                        }
                        .disabled(!settingsModel.canSaveWeight)
                        Spacer()
                        if settingsModel.savedConfirmationVisible {
                            Label("已保存", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                    if let message = settingsModel.validationMessage {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                    Toggle("显示 CPA 曲线", isOn: Binding(
                        get: { session.settings.showCpaCurve },
                        set: { value in
                            var settings = session.settings
                            settings.showCpaCurve = value
                            session.saveSettings(settings)
                        }
                    ))
                    Toggle("按化验校准 E2 曲线", isOn: Binding(
                        get: { session.settings.calibrateE2Curve },
                        set: { value in
                            var settings = session.settings
                            settings.calibrateE2Curve = value
                            session.saveSettings(settings)
                        }
                    ))
                    Text("用记录的雌二醇化验估算个人系数，按比例调整趋势页的 E2 曲线。校准后仍是模型估算，不是实测浓度。默认关闭。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("外观") {
                    Picker("主题", selection: Binding(
                        get: { session.settings.themeMode },
                        set: { value in
                            var settings = session.settings
                            settings.themeMode = value
                            session.saveSettings(settings)
                        }
                    )) {
                        Text("跟随系统").tag("SYSTEM")
                        Text("浅色").tag("LIGHT")
                        Text("深色").tag("DARK")
                    }
                }

                Section("加密备份") {
                    Button("导出 Schema v3 备份") { backup.beginExport() }
                    Button("导入加密备份") { backup.beginImport() }
                    if let status = backup.statusMessage {
                        Text(status).font(.footnote).foregroundStyle(.secondary)
                    }
                    if let error = backup.errorMessage {
                        Text(error).font(.footnote).foregroundStyle(.red)
                    }
                }

                Section("关于") {
                    LabeledContent("应用", value: "Evolune / 月序")
                    LabeledContent("版本", value: appVersion)
                    Text("曲线与当前浓度均为模型估算，不能替代化验或医嘱。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("设置")
            .onChange(of: session.settings.bodyWeightKg) { _, _ in
                settingsModel.refreshFromSession()
            }
            .fileExporter(
                isPresented: $backup.exporterPresented,
                document: BackupFileDocument(data: backup.exportDocument?.data ?? Data()),
                contentType: .json,
                defaultFilename: backup.exportDocument?.filename ?? "evolune-backup.evolune.json"
            ) { result in
                if case .failure = result {
                    backup.errorMessage = "导出未完成。"
                } else {
                    backup.statusMessage = "备份已导出。"
                }
            }
            .fileImporter(
                isPresented: $backup.importerPresented,
                allowedContentTypes: [.json, .data],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    if let url = urls.first {
                        backup.handleImportedFile(.success(url))
                    }
                case .failure(let error):
                    backup.handleImportedFile(.failure(error))
                }
            }
            .alert(backup.passwordPrompt == .export ? "设置备份密码" : "输入备份密码", isPresented: Binding(
                get: { backup.passwordPrompt != nil },
                set: { if !$0 { backup.passwordPrompt = nil } }
            )) {
                if backup.passwordPrompt == .export {
                    SecureField("密码", text: $backup.exportPassword)
                } else {
                    SecureField("密码", text: $backup.importPassword)
                }
                Button("取消", role: .cancel) { backup.passwordPrompt = nil }
                Button("继续") { backup.confirmPassword() }
            } message: {
                Text("备份使用密码加密。请牢记密码，应用无法找回。")
            }
        }
    }

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.12.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}

struct BackupFileDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
