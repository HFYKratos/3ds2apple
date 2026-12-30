//
//  PackSigner.swift - the only public signing entry (Lead 10:58 + contract final).
//
//  PackSigner.signFile(jobID:) receives ONLY a job id: no URL, no bytes, no
//  identity. It resolves the active, user-confirmed job through
//  BuildJobCoordinator, streams the draft through PackStreamSigner and marks
//  the job signed. Import Here / inbox / Export Here / arbitrary files can
//  never reach this path because they never register a job.
//
import Foundation

enum PackSigner {
    static func signFile(jobID: String) throws -> StreamingSignResult {
        let coordinator = BuildJobCoordinator.shared
        do {
            let context = try coordinator.signingContext(jobID: jobID)
            let result = try PackStreamSigner.signStream(draftURL: context.draftDylibURL, outputURL: context.outputURL, identity: context.identity, profile: context.profile, bundleId: context.bundleId, wwdrG3DER: context.wwdrG3DER, appleRootDER: context.appleRootDER, signingTime: context.signingTime, options: StreamingSignOptions(), progress: nil, isCancelled: nil)
            coordinator.completeSigning(jobId: jobID, result: result)
            return result
        } catch let error as SigningError {
            coordinator.failSigning(jobId: jobID, error: error)
            throw error
        } catch {
            let mapped = SigningError.map(error)
            coordinator.failSigning(jobId: jobID, error: mapped)
            throw mapped
        }
    }
}
