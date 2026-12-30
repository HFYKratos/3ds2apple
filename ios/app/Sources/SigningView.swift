//
//  SigningView.swift - minimal Signing identity UI (channel A + channel B) for v2.
//
//  Minimal but functional: Settings -> Other -> Signing identity; file picker
//  (.p12/.pfx) + password sheet; launcher inbox banner/pending; remove identity.
//  No password / p12 bytes / private key / subject CN are ever displayed/logged.
//
import SwiftUI
import UniformTypeIdentifiers

final class SigningModel: ObservableObject {
    static let shared = SigningModel()
    @Published var statusValue: String = "state=none"
    @Published var statusText: String = "Not set"
    @Published var pending: SigningInboxPending?
    @Published var errorToken: String?
    @Published var successMessage: String?
    @Published var showPicker = false
    @Published var showPasswordSheet = false
    @Published var password = ""
    @Published var busy = false
    @Published var attempts = 0

    private let store = SigningIdentityStore.shared
    private var pendingImportData: Data?
    private var pendingImportSource: String = "file"
    private var pendingInbox: SigningInboxPending?

    func refresh() {
        switch store.status() {
        case .none:
            statusValue = "state=none"; statusText = L10n.tr("No signing identity imported.")
        case .active(let s), .expired(let s), .profileMismatch(let s):
            statusValue = s.accessibilityValue
            statusText = "team=\(s.teamID) cert=\(s.certificateShort)"
        case .invalid(let s, let error):
            statusValue = s.accessibilityValue; statusText = error.token
        }
    }

    func scanInbox() {
        #if V2_TEST_JOB_HOOK
        let registeredJobs = TestJobHook.scan()
        if !registeredJobs.isEmpty { NotificationCenter.default.post(name: .buildJobsChanged, object: nil) }
        #endif
        guard let dir = SigningInbox.defaultDirectory() else { return }
        do {
            pending = try SigningInbox.scan(directory: dir)
        } catch let error as SigningError {
            pending = nil
            errorToken = error.token
            SigningInbox.writeScanFailureResult(directory: dir, error: error)
        } catch {
            pending = nil
        }
    }

    func beginInboxImport() {
        guard let pending else { return }
        guard let data = try? SigningInbox.readP12(pending) else { errorToken = SigningError.inboxMissing.token; return }
        pendingImportData = data; pendingImportSource = "launcher-inbox"; pendingInbox = pending; attempts = 0; password = ""; errorToken = nil; showPasswordSheet = true
    }

    func beginFileImport(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url), data.count > 0, data.count <= 1024 * 1024 else { errorToken = SigningError.invalidP12.token; return }
        pendingImportData = data; pendingImportSource = "file"; pendingInbox = nil; attempts = 0; password = ""; errorToken = nil; showPasswordSheet = true
    }

    func submitPassword() {
        guard let data = pendingImportData else { showPasswordSheet = false; return }
        guard let profile = DeviceSigningProfile.read() else { errorToken = SigningError.profileMismatch.token; return }
        busy = true
        defer { busy = false }
        do {
            let outcome = try SigningImportService.importP12(data: data, password: password, profile: profile, profileExpiresAt: SigningImportService.profileExpirationDate(), now: Date())
            let meta = try store.install(outcome.identity, source: pendingImportSource, profile: profile, certificateExpiresAt: outcome.certificateExpiresAt, profileExpiresAt: outcome.profileExpiresAt)
            if let inbox = pendingInbox, let dir = SigningInbox.defaultDirectory() { try? SigningInbox.finishSuccess(pending: inbox, meta: meta, directory: dir) }
            finishSheet(); successMessage = L10n.tr("Signing identity imported."); refresh(); scanInbox()
        } catch let error as SigningError {
            attempts += 1
            // Clear the rejected passphrase FIRST (programmatic clear must not wipe
            // the error we are about to show), then surface the token.
            password = ""
            errorToken = error.token
            if error == .wrongPassword, let inbox = pendingInbox, attempts >= SigningInbox.maxAttemptsPerRequest, let dir = SigningInbox.defaultDirectory() {
                try? SigningInbox.finishFailure(pending: inbox, error: .wrongPassword, directory: dir, moveToFailed: false)
                finishSheet(); pending = nil; scanInbox()
            } else if error != .wrongPassword, let inbox = pendingInbox, let dir = SigningInbox.defaultDirectory() {
                try? SigningInbox.finishFailure(pending: inbox, error: error, directory: dir, moveToFailed: false)
                finishSheet(); pending = nil; scanInbox()
            }
        } catch {
            errorToken = SigningError.map(error).token
        }
    }

    func cancelPassword() {
        if let inbox = pendingInbox, let dir = SigningInbox.defaultDirectory() { try? SigningInbox.finishCancelled(pending: inbox, directory: dir) }
        finishSheet(); errorToken = nil; refresh(); scanInbox()
    }

    private func finishSheet() {
        showPasswordSheet = false; password = ""; pendingImportData = nil; pendingInbox = nil; attempts = 0
    }

    func removeIdentity() {
        do { try store.remove(); successMessage = L10n.tr("Signing identity removed.") } catch let error as SigningError { errorToken = error.token } catch { errorToken = SigningError.storageFailed.token }
        refresh()
    }

    func clearMessages() { errorToken = nil; successMessage = nil }
}

struct SigningPasswordSheet: View {
    @ObservedObject var model: SigningModel
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Enter p12 password").font(.headline)
                .accessibilityIdentifier("signing-password-sheet")
            Text("The password is used once for this import and is never stored.").font(.footnote).foregroundStyle(.secondary)
            SecureField("p12 password", text: $model.password)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("signing-password-field")
                .onChange(of: model.password) { newValue in
                    if !newValue.isEmpty && model.errorToken == SigningError.wrongPassword.token { model.errorToken = nil }
                }
            if let token = model.errorToken {
                Text(token).foregroundStyle(.red).font(.footnote)
                    .accessibilityIdentifier("signing-error")
                    .accessibilityValue("identity: \(token)")
            }
            HStack {
                Button(L10n.tr("Cancel")) { model.cancelPassword() }
                    .accessibilityIdentifier("signing-password-cancel")
                Spacer()
                Button(L10n.tr("Confirm")) { model.submitPassword() }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.password.isEmpty || model.busy)
                    .accessibilityIdentifier("signing-password-confirm")
            }
        }
        .padding(20)
        .presentationDetents([.medium])
    }
}

struct SigningIdentityPage: View {
    @ObservedObject var model = SigningModel.shared
    private var allowedTypes: [UTType] {
        var types: [UTType] = []
        if let p12 = UTType(filenameExtension: "p12") { types.append(p12) }
        if let pfx = UTType(filenameExtension: "pfx") { types.append(pfx) }
        if types.isEmpty { types.append(.data) }
        return types
    }

    var body: some View {
        SettingsPageScaffold(title: "Signing identity") {
            Section {
                Text(model.statusText).accessibilityIdentifier("signing-status").accessibilityValue(model.statusValue)
                if model.pending != nil {
                    Text("Signing identity import requested from launcher.")
                        .font(.footnote)
                        .accessibilityIdentifier("signing-inbox-pending")
                    Button(L10n.tr("Enter p12 password")) { model.beginInboxImport() }
                        .accessibilityIdentifier("signing-inbox-import")
                }
                if let error = model.errorToken {
                    Text(error).foregroundStyle(.red).font(.footnote)
                        .accessibilityIdentifier("signing-error")
                        .accessibilityValue("identity: \(error)")
                }
                if let success = model.successMessage {
                    Text(success).foregroundStyle(.green).font(.footnote)
                        .accessibilityIdentifier("signing-success")
                }
            } header: { Text("Identity") }
            Section {
                Button(L10n.tr("Import .p12 file...")) { model.showPicker = true }
                    .accessibilityIdentifier("signing-import-button")
                Button(L10n.tr("Check signing inbox")) { model.scanInbox() }
                    .accessibilityIdentifier("signing-inbox-scan-button")
                Button(L10n.tr("Remove identity"), role: .destructive) { model.removeIdentity() }
                    .accessibilityIdentifier("signing-remove-button")
            } header: { Text("Actions") }
            Section {
                Text("The signing identity is stored only in this device Keychain (not synced, not backed up). It is used only to sign builds created on this device; it is never used to build or to sign the app itself.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .fileImporter(isPresented: $model.showPicker, allowedContentTypes: allowedTypes, allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first { model.beginFileImport(url) }
        }
        .sheet(isPresented: $model.showPasswordSheet) { SigningPasswordSheet(model: model) }
        .onAppear { model.refresh(); model.scanInbox() }
    }
}

/// Home top banner shown when the launcher inbox has a pending p12 request.
struct SigningInboxBanner: View {
    @ObservedObject var model = SigningModel.shared
    var body: some View {
        VStack(spacing: 0) {
            if let pending = model.pending {
                Button { model.beginInboxImport() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "key.fill")
                        Text("Signing identity import requested - tap to enter the p12 password.").font(.footnote)
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                    .background(Color.accentColor.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("signing-inbox-banner")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(isPresented: $model.showPasswordSheet) { SigningPasswordSheet(model: model) }
        .onAppear { model.scanInbox() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in model.scanInbox() }
    }
}
