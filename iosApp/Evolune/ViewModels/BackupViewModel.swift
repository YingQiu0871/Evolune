import Combine
import Foundation
import UniformTypeIdentifiers

struct BackupExportDocument: Equatable {
    var data: Data
    var filename: String
}

@MainActor
final class BackupViewModel: ObservableObject {
    private let session: AppSession
    private let kdfIterations: Int

    @Published var exportPassword = ""
    @Published var importPassword = ""
    @Published var exportDocument: BackupExportDocument?
    @Published var exporterPresented = false
    @Published var importerPresented = false
    @Published var passwordPrompt: PasswordPrompt?
    @Published var statusMessage: String?
    @Published var errorMessage: String?
    @Published var pendingImportBytes: Data?

    enum PasswordPrompt: Equatable {
        case export
        case importFile
    }

    init(session: AppSession, kdfIterations: Int = EvoluneBackupFormat.defaultKdfIterations) {
        self.session = session
        self.kdfIterations = kdfIterations
    }

    func beginExport() {
        exportPassword = ""
        errorMessage = nil
        passwordPrompt = .export
    }

    func beginImport() {
        importPassword = ""
        errorMessage = nil
        importerPresented = true
    }

    func handleImportedFile(_ result: Result<URL, Error>) {
        switch result {
        case .failure:
            errorMessage = "无法读取所选文件。"
        case .success(let url):
            let accessed = url.startAccessingSecurityScopedResource()
            defer {
                if accessed { url.stopAccessingSecurityScopedResource() }
            }
            do {
                pendingImportBytes = try Data(contentsOf: url)
                passwordPrompt = .importFile
            } catch {
                errorMessage = "无法读取所选文件。"
            }
        }
    }

    func confirmPassword() {
        switch passwordPrompt {
        case .export:
            exportNow()
        case .importFile:
            importNow()
        case .none:
            break
        }
        passwordPrompt = nil
    }

    func exportNow(now: Date = Date()) {
        let password = exportPassword
        guard !password.isEmpty else {
            errorMessage = BackupUserMessage.from(EvoluneBackupError.invalidSecret)
            return
        }
        do {
            let metadata = BackupProducerMetadata(
                createdAt: BackupTime.canonicalInstant(epochMillis: DisplayFormat.epochMillis(now)),
                producerAppVersionName: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.12.0",
                producerAppVersionCode: 1
            )
            let data = try session.backup.exportV3(
                passphrase: password,
                metadata: metadata,
                kdfIterations: kdfIterations
            )
            let stamp = DisplayFormat.localDateString(from: now).replacingOccurrences(of: "-", with: "")
            exportDocument = BackupExportDocument(data: data, filename: "evolune-backup-\(stamp).evolune.json")
            exporterPresented = true
            statusMessage = "备份已加密，请选择保存位置。"
            errorMessage = nil
        } catch {
            errorMessage = BackupUserMessage.from(error)
        }
    }

    func importNow() {
        guard let bytes = pendingImportBytes else {
            errorMessage = "请先选择备份文件。"
            return
        }
        let password = importPassword
        guard !password.isEmpty else {
            errorMessage = BackupUserMessage.from(EvoluneBackupError.invalidSecret)
            return
        }
        do {
            _ = try session.backup.importBackup(bytes: bytes, passphrase: password)
            session.reload()
            pendingImportBytes = nil
            statusMessage = "备份已导入。"
            errorMessage = nil
            Task { await session.rescheduleReminders() }
        } catch {
            errorMessage = BackupUserMessage.from(error)
        }
    }
}

extension BackupExportDocument {
    static var jsonType: UTType { .json }
}
