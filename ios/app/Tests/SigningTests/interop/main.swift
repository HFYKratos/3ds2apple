import Foundation

let dir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "/tmp/iosui-interop"
var passed = 0; var failed = 0
func expect(_ ok: Bool, _ name: String) { if ok { passed += 1; print("PASS \(name)") } else { failed += 1; print("FAIL \(name)") } }
func expectErr(_ name: String, _ body: () throws -> Void, _ check: (SigningError) -> Bool) { do { try body(); failed += 1; print("FAIL \(name) (no error)") } catch let e as SigningError { if check(e) { passed += 1; print("PASS \(name) (\(e.token))") } else { failed += 1; print("FAIL \(name) (\(e.token))") } } catch is BuildJobCoordinatorError { passed += 1; print("PASS \(name) (notAuthorized)") } catch { failed += 1; print("FAIL \(name) (other)") } }
let fm = FileManager.default
let root = URL(fileURLWithPath: dir)
let fixed = Date(timeIntervalSince1970: 1798599600)
let profileWDA = DeviceProfileInfo(teamID: "Y9G6H5HXCS", applicationIdentifier: "Y9G6H5HXCS.com.kratos.wda.xctrunner", developerCertificates: [], hasGetTaskAllow: false, hasIncreasedMemoryLimit: false, hasDynamicCodesigning: false, name: "wda")
let profileProd = DeviceProfileInfo(teamID: "Y9G6H5HXCS", applicationIdentifier: "Y9G6H5HXCS.com.kratos.3ds2apple.Y9G6H5HXCS", developerCertificates: [], hasGetTaskAllow: false, hasIncreasedMemoryLimit: false, hasDynamicCodesigning: false, name: "prod")
let coord = BuildJobCoordinator(rootURL: root.appendingPathComponent("BuildJobs"), identityProvider: { throw SigningError.missing }, profileProvider: { profileProd }, now: { fixed })

// 1) register gpu test jobs
do {
    let j32 = try coord.registerTestJob(directory: root.appendingPathComponent("test-jobs/job-32hex-pack-only"))
    expect(j32.titleID == "0004000000ABCDEF" && j32.jobId == "0123456789abcdef0123456789abcdef" && j32.state == .built, "register-job-32hex")
    let j16 = try coord.registerTestJob(directory: root.appendingPathComponent("test-jobs/job-16hex-full"))
    expect(j16.jobId == "f4a1b2c3d4e5f607" && j16.state == .built, "register-job-16hex")
    expect(coord.record(jobId: j32.jobId)?.attempts == 0, "register-does-not-consume-attempts")
    // tampered job dir rejected
    let bad = root.appendingPathComponent("negative/job-dir-mismatch")
    do { _ = try coord.registerTestJob(directory: bad); expect(false, "reject-negative-job-dir") } catch { expect(true, "reject-negative-job-dir") }

    // 2) Export Here: layout, receipt targetApp/romIncluded, manifest copy, cleanup match/mismatch
    let exportRoot = root.appendingPathComponent("ExportHere")
    let slot = try ExportHereService.export(jobID: j32.jobId, coordinator: coord, root: exportRoot, now: fixed, teamIdProvider: { "Y9G6H5HXCS" }, bundleIdProvider: { "com.kratos.3ds2apple.Y9G6H5HXCS" })
    for f in ["draft.32a", "manifest.json", "receipt.json", "README.txt"] { expect(fm.fileExists(atPath: slot.appendingPathComponent(f).path), "export-file-\(f)") }
    let receiptData = try Data(contentsOf: slot.appendingPathComponent("receipt.json"))
    let receipt = try JSONDecoder().decode(ExportHereReceipt.self, from: receiptData)
    expect(receipt.format == "3ds2apple-export-receipt" && receipt.status == "ready", "receipt-format-status")
    expect(receipt.targetApp.teamId == "Y9G6H5HXCS" && receipt.targetApp.bundleId == "com.kratos.3ds2apple.Y9G6H5HXCS", "receipt-targetApp")
    expect(receipt.draftId == j32.draftId && receipt.unsigned.sha256 == j32.draftId && receipt.unsigned.file == "GamePack-0004000000ABCDEF.dylib", "receipt-draftId-unsigned")
    expect(receipt.romIncluded == false, "receipt-romIncluded-from-manifest")
    let e32 = try PortableArchiveReader(url: slot.appendingPathComponent("draft.32a"))
    let eManifest = try e32.readEntryData(e32.entry(named: "manifest.json")!, maxBytes: 1 << 20)
    expect(eManifest == (try Data(contentsOf: slot.appendingPathComponent("manifest.json"))), "export-manifest-exact-copy")
    expect(ExportHereService.cleanupIfImported(titleID: "0004000000ABCDEF", unsignedSha256: String(repeating: "0", count: 64), root: exportRoot) == false, "cleanup-mismatch-keeps")
    expect(fm.fileExists(atPath: slot.path), "cleanup-mismatch-still-present")
    expect(ExportHereService.cleanupIfImported(titleID: "0004000000ABCDEF", unsignedSha256: j32.draftId, root: exportRoot) == true, "cleanup-match-removes")
    expect(!fm.fileExists(atPath: slot.path), "cleanup-match-gone")

    // 3) token/attempts: unauthorized, wrong token, authorize+consume, 3 attempts terminal
    expectErr("context-without-authorize", { _ = try coord.signingContext(jobID: j32.jobId) }, { $0 == .signFailed || $0 == .signingFailed })
    var token = try coord.beginSigning(jobId: j32.jobId)
    expect(coord.record(jobId: j32.jobId)?.attempts == 1, "beginSigning-increments-attempts-1")
    expectErr("authorize-wrong-token", { try coord.authorizeSigning(jobId: j32.jobId, token: "deadbeef") }, { _ in true })
    try coord.authorizeSigning(jobId: j32.jobId, token: token)
    // context may fail later on bundle/profile (CLI bundle id nil); it must NOT fail notAuthorized
    do { _ = try coord.signingContext(jobID: j32.jobId, now: fixed); expect(true, "context-after-authorize") } catch { expect(!(error as? SigningError == .signingFailed), "context-after-authorize-not-authz-error") }
    expectErr("context-replay-after-consume", { _ = try coord.signingContext(jobID: j32.jobId) }, { _ in true })
    coord.failSigning(jobId: j32.jobId, error: .signFailed)
    token = try coord.beginSigning(jobId: j32.jobId)
    expect(coord.record(jobId: j32.jobId)?.attempts == 2, "attempt-2")
    coord.failSigning(jobId: j32.jobId, error: .signFailed)
    token = try coord.beginSigning(jobId: j32.jobId)
    expect(coord.record(jobId: j32.jobId)?.attempts == 3, "attempt-3")
    coord.failSigning(jobId: j32.jobId, error: .signFailed)
    expectErr("attempt-4-refused", { _ = try coord.beginSigning(jobId: j32.jobId) }, { _ in true })
    _ = token

    // 4) DraftSealer: sign tiny-gamepack draft with 0592 (WDA context) -> seal signed v4 .32a
    let p12 = try Data(contentsOf: root.appendingPathComponent("p12/tmp.p12"))
    let pw = try String(contentsOf: root.appendingPathComponent("p12/pw.txt"), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
    let identity = try DeviceSigningIdentityLoader.load(p12: p12, password: pw)
    let profileWDAWithCert = DeviceProfileInfo(teamID: "Y9G6H5HXCS", applicationIdentifier: "Y9G6H5HXCS.com.kratos.wda.xctrunner", developerCertificates: [identity.certificateDER], hasGetTaskAllow: false, hasIncreasedMemoryLimit: false, hasDynamicCodesigning: false, name: "wda")
    let wwdr = try Data(contentsOf: root.appendingPathComponent("certs/wwdr.der"))
    let certRoot = try Data(contentsOf: root.appendingPathComponent("certs/root.der"))
    let draftURL = root.appendingPathComponent("test-jobs/job-32hex-pack-only/draft.32a")
    let dr = try PortableArchiveReader(url: draftURL)
    let tid = "0004000000ABCDEF"
    let dylibEntry = dr.entry(named: "GamePack-\(tid).dylib")!
    let draftDylib = root.appendingPathComponent("work/draft.dylib")
    try fm.createDirectory(at: draftDylib.deletingLastPathComponent(), withIntermediateDirectories: true)
    _ = try dr.extractEntry(dylibEntry, to: draftDylib, maxBytes: PortableV4Constants.maxPackBytes)
    let signedDylib = root.appendingPathComponent("work/signed.dylib")
    let result = try PackStreamSigner.signStream(draftURL: draftDylib, outputURL: signedDylib, identity: identity, profile: profileWDAWithCert, bundleId: "com.kratos.wda.xctrunner", wwdrG3DER: wwdr, appleRootDER: certRoot, signingTime: fixed)
    print("F4A signedDylib bytes=\(result.signedBytes) CD=\(result.codeDirectorySHA256)")
    let signed32a = root.appendingPathComponent("work/signed-f4a-wda.32a")
    try DraftSealer.seal(draftURL: draftURL, signedDylibURL: signedDylib, signing: result, signer: "device", signedAt: fixed, outputURL: signed32a)
    let outReader = try PortableArchiveReader(url: signed32a)
    let om = try outReader.readEntryData(outReader.entry(named: "manifest.json")!, maxBytes: 1 << 20)
    let omObj = try JSONSerialization.jsonObject(with: om) as! [String: Any]
    expect((omObj["state"] as? String) == "signed" && omObj["signature"] != nil, "seal-state-signed-signature")
    let sig = omObj["signature"] as! [String: Any]
    expect((sig["signer"] as? String) == "device" && (sig["signedAt"] as? String) == "2026-12-30T03:00:00Z" && (sig["unsignedSha256"] as? String) == j32.draftId, "seal-signature-fields")
    let pack = omObj["pack"] as! [String: Any]
    expect((pack["sha256"] as? String) == result.signedSHA256 && (pack["bytes"] as? UInt64) == result.signedBytes, "seal-pack-normalized")
    let prov = omObj["provenance"] as! [String: Any]
    expect((prov["origin"] as? String) == "device" && (prov["draftId"] as? String) == j32.draftId, "seal-provenance-preserved")
    let outDylib = root.appendingPathComponent("work/out.dylib")
    _ = try outReader.extractEntry(outReader.entry(named: "GamePack-\(tid).dylib")!, to: outDylib, maxBytes: PortableV4Constants.maxPackBytes)
    expect(try Data(contentsOf: outDylib) == (try Data(contentsOf: signedDylib)), "seal-dylib-entry-is-signed")
    print("INTEROP RESULT \(passed)/\(passed + failed) passed, \(failed) failed")
    exit(failed == 0 ? 0 : 1)
} catch {
    print("SETUP FAIL: \(error)")
    exit(2)
}
