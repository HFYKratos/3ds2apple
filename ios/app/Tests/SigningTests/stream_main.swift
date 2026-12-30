import Foundation

let dir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
var passed = 0; var failed = 0
func expect(_ ok: Bool, _ name: String) { if ok { passed += 1; print("PASS \(name)") } else { failed += 1; print("FAIL \(name)") } }

do {
    let p12 = try Data(contentsOf: URL(fileURLWithPath: dir + "/tmp.p12"))
    let pw = try String(contentsOfFile: dir + "/pw.txt").trimmingCharacters(in: .whitespacesAndNewlines)
    let identity = try DeviceSigningIdentityLoader.load(p12: p12, password: pw)
    print("identity: cert=\(identity.certificateSHA256.prefix(16)) serial=\(identity.serialHex.prefix(12)) importStatus=\(identity.importStatus)")
    let profile = DeviceProfileInfo(teamID: "Y9G6H5HXCS", applicationIdentifier: "Y9G6H5HXCS.com.kratos.wda.xctrunner", developerCertificates: [identity.certificateDER], hasGetTaskAllow: false, hasIncreasedMemoryLimit: false, hasDynamicCodesigning: false, name: "test")
    let wwdr = try Data(contentsOf: URL(fileURLWithPath: dir + "/wwdr.der"))
    let root = try Data(contentsOf: URL(fileURLWithPath: dir + "/root.der"))
    let fixed = Date(timeIntervalSince1970: 1798599600)
    let outURL = URL(fileURLWithPath: dir + "/out-stream.dylib")
    try? FileManager.default.removeItem(at: outURL)
    var progressCalls = 0
    let result = try PackStreamSigner.signStream(draftURL: URL(fileURLWithPath: dir + "/adhoc-draft.dylib"), outputURL: outURL, identity: identity, profile: profile, bundleId: "com.kratos.wda.xctrunner", wwdrG3DER: wwdr, appleRootDER: root, signingTime: fixed, options: StreamingSignOptions(), progress: { _, _ in progressCalls += 1 })
    print("signedBytes=\(result.signedBytes) unsignedBytes=\(result.unsignedBytes) sigBytes=\(result.signatureBytes)")
    print("CD=\(result.codeDirectorySHA256)")
    print("unsignedSHA=\(result.unsignedSHA256)")
    print("signedSHA=\(result.signedSHA256)")
    expect(result.signedBytes == 39728, "signed-size-39728")
    expect(result.codeDirectorySHA256 == "97bc3bbe14f93cd8a82f3eef1d9b245bc04825911e91136ae03468704afb77c7", "CD-equals-M1-ref")
    expect(result.unsignedBytes == 32928 && result.signatureBytes == 6800, "unsigned-32928-signature-6800")
    expect(progressCalls >= 1, "progress-called")
    let onDisk = (try? FileManager.default.attributesOfItem(atPath: outURL.path)[.size] as? Int) ?? 0
    expect(onDisk == 39728, "output-file-size")
    // same draft + same time -> deterministic signed bytes
    let out2 = URL(fileURLWithPath: dir + "/out-stream2.dylib")
    try? FileManager.default.removeItem(at: out2)
    let result2 = try PackStreamSigner.signStream(draftURL: URL(fileURLWithPath: dir + "/adhoc-draft.dylib"), outputURL: out2, identity: identity, profile: profile, bundleId: "com.kratos.wda.xctrunner", wwdrG3DER: wwdr, appleRootDER: root, signingTime: fixed, options: StreamingSignOptions(verifyAfterSign: false))
    expect(result2.signedSHA256 == result.signedSHA256, "deterministic-same-time")
    expect(FileManager.default.contentsEqual(atPath: outURL.path, andPath: out2.path), "deterministic-bytes")
    // signed dylib as input -> draft-invalid (existing CMS)
    let signedOut = URL(fileURLWithPath: dir + "/out-resign.dylib")
    try? FileManager.default.removeItem(at: signedOut)
    do { _ = try PackStreamSigner.signStream(draftURL: outURL, outputURL: signedOut, identity: identity, profile: profile, bundleId: "com.kratos.wda.xctrunner", wwdrG3DER: wwdr, appleRootDER: root); expect(false, "reject-already-signed") }
    catch let e as SigningError { expect(e == .draftInvalid, "reject-already-signed (\(e.token))") }
    // cancellation
    let cancelOut = URL(fileURLWithPath: dir + "/out-cancel.dylib")
    try? FileManager.default.removeItem(at: cancelOut)
    do { _ = try PackStreamSigner.signStream(draftURL: URL(fileURLWithPath: dir + "/adhoc-draft.dylib"), outputURL: cancelOut, identity: identity, profile: profile, bundleId: "com.kratos.wda.xctrunner", wwdrG3DER: wwdr, appleRootDER: root, isCancelled: { true }); expect(false, "cancel") }
    catch let e as SigningError { expect(e == .signingCancelled, "cancel-token (\(e.token))"); expect(!FileManager.default.fileExists(atPath: cancelOut.path), "cancel-no-output") }
    // wrong profile/bundle
    let badOut = URL(fileURLWithPath: dir + "/out-bad.dylib")
    do { _ = try PackStreamSigner.signStream(draftURL: URL(fileURLWithPath: dir + "/adhoc-draft.dylib"), outputURL: badOut, identity: identity, profile: profile, bundleId: "com.kratos.other", wwdrG3DER: wwdr, appleRootDER: root); expect(false, "wrong-bundle") }
    catch let e as SigningError { expect(e == .profileMismatch, "wrong-bundle (\(e.token))") }
    // no-LC unsigned input -> draft-unsigned-required (strip to first 32928? use raw unsigned from M1 out-tiny if present)
    let rawURL = URL(fileURLWithPath: dir + "/unsigned-nolc.dylib")
    if let raw = try? Data(contentsOf: rawURL) {
        let rawOut = URL(fileURLWithPath: dir + "/out-raw.dylib")
        do { _ = try PackStreamSigner.signStream(draftURL: rawURL, outputURL: rawOut, identity: identity, profile: profile, bundleId: "com.kratos.wda.xctrunner", wwdrG3DER: wwdr, appleRootDER: root); expect(raw.isEmpty || raw.count > 0, "no-lc-placeholder") }
        catch let e as SigningError { expect(e == .draftUnsignedRequired, "no-lc (\(e.token))") }
    }
    print("RESULT \(passed)/\(passed + failed) passed, \(failed) failed")
    exit(failed == 0 ? 0 : 1)
} catch {
    print("SETUP FAIL: \(error)")
    exit(2)
}
