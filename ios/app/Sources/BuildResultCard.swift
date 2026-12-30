//
//  BuildResultCard.swift - minimal F4a/F4b job card (Home).
//
//  Split out of SigningView.swift so the inbox banner can evolve independently.
//
import SwiftUI

extension Notification.Name {
    /// Posted after TestJobHook registers new test jobs so the Home card refreshes.
    static let buildJobsChanged = Notification.Name("com.kratos.3ds2apple.buildJobsChanged")
}

/// Minimal F4a/F4b job card (visible when a registered job exists).
struct BuildResultCard: View {
    @State private var job: BuildJobRecord?
    @State private var error: String?
    @State private var message: String?
    @State private var busy = false

    var body: some View {
        // Always-present container: an empty Group would never fire onAppear, so
        // refreshJob() would never run when the card starts with job == nil.
        VStack(spacing: 0) {
            if let job {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Build result: \(job.titleID)").font(.headline)
                        .accessibilityIdentifier("build-result-card")
                    Text("draft \(job.draftId.prefix(12))... state=\(job.state.rawValue)").font(.footnote).foregroundStyle(.secondary)
                    HStack {
                        Button(L10n.tr("Sign and install")) { signAndInstall(job.jobId) }
                            .buttonStyle(.borderedProminent)
                            .disabled(busy || job.state == .signed)
                            .accessibilityIdentifier("build-sign-button")
                        Button(L10n.tr("Export for PC signing")) { exportHere(job.jobId) }
                            .disabled(busy)
                            .accessibilityIdentifier("build-export-button")
                    }
                    if let error { Text(error).font(.footnote).foregroundStyle(.red).accessibilityIdentifier("build-error").accessibilityValue("signing: \(error)") }
                    if let message { Text(message).font(.footnote).foregroundStyle(.green) }
                }
                .padding(10)
                .background(Color.secondary.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { refreshJob() }
        .onReceive(NotificationCenter.default.publisher(for: .buildJobsChanged)) { _ in refreshJob() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in refreshJob() }
    }

    private func refreshJob() {
        #if V2_TEST_JOB_HOOK
        let ids = TestJobHook.scan()
        if let last = ids.last, let rec = BuildJobCoordinator.shared.record(jobId: last) { job = rec; return }
        // Fallback: read the real jobId from job.json in Test Jobs dirs (dir name is not the jobId).
        if let dir = TestJobHook.directory(), let entries = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for d in entries.sorted(by: { $0.lastPathComponent > $1.lastPathComponent }) {
                if let data = try? Data(contentsOf: d.appendingPathComponent("job.json")),
                   let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let jid = obj["jobId"] as? String, let rec = BuildJobCoordinator.shared.record(jobId: jid) { job = rec; return }
            }
        }
        job = nil
        #endif
    }

    private func signAndInstall(_ jobId: String) {
        busy = true; error = nil; message = nil; defer { busy = false }
        do {
            let token = try BuildJobCoordinator.shared.beginSigning(jobId: jobId)
            _ = try SigningService.signAndInstall(jobId: jobId, token: token)
            message = L10n.tr("Signed and installed.")
            refreshJob()
        } catch let caught { self.error = SigningError.map(caught).token }
    }

    private func exportHere(_ jobId: String) {
        busy = true; error = nil; message = nil; defer { busy = false }
        do { _ = try ExportHereService.export(jobID: jobId); message = L10n.tr("Exported for PC signing.") }
        catch let caught { self.error = SigningError.map(caught).token }
    }
}
