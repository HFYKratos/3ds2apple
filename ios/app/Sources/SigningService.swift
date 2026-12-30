//
//  SigningService.swift - F4a job signing + install pipeline (M2).
//
//  UI passes jobId + single-use token. Token is consumed by authorizeSigning;
//  PackSigner.signFile(jobID:) signs only the active job; DraftSealer builds a
//  signed v4 .32a; the existing importer validates/installs/loads it.
//
import Foundation

enum SigningService {
    /// Runs F4a end-to-end for an authorized job. Never accepts a URL or bytes.
    @discardableResult
    static func signAndInstall(jobId: String, token: String, coordinator: BuildJobCoordinator = .shared, now: Date = Date()) throws -> GameImportOutcome {
        try coordinator.authorizeSigning(jobId: jobId, token: token)
        let result = try PackSigner.signFile(jobID: jobId)
        guard let record = coordinator.record(jobId: jobId), record.state == .signed else { throw SigningError.signFailed }
        let outDir = URL(fileURLWithPath: record.outDir, isDirectory: true)
        let signedDylibURL = outDir.appendingPathComponent("signed-\(record.titleID).dylib")
        let signedPackageURL = outDir.appendingPathComponent("signed-\(record.titleID).32a")
        let draftURL = URL(fileURLWithPath: record.jobDir, isDirectory: true).appendingPathComponent("draft.32a")
        try DraftSealer.seal(draftURL: draftURL, signedDylibURL: signedDylibURL, signing: result, signer: "device", signedAt: now, outputURL: signedPackageURL)
        return try GameImportService.shared.importLocalSignedPackage(signedPackageURL)
    }
}
