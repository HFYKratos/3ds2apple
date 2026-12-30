import Foundation
var passed = 0; var failed = 0
func expect(_ ok: Bool, _ name: String) { if ok { passed += 1; print("PASS \(name)") } else { failed += 1; print("FAIL \(name)") } }
let fm = FileManager.default
let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : NSTemporaryDirectory()).appendingPathComponent("inbox-\(UUID().uuidString)")
let dir = root.appendingPathComponent("Signing Inbox")
let p12 = Data((0..<4096).map { UInt8($0 % 251) })
let sha = SigningInbox.sha256Hex(p12)
let now = Date(timeIntervalSince1970: 1798599600)
do {
    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    try p12.write(to: dir.appendingPathComponent("identity.p12"))
    let req: [String: Any] = ["format": "3ds2apple-p12-import", "schemaVersion": 1, "requestId": "req-001", "nonce": "n1", "file": "identity.p12", "bytes": p12.count, "sha256": sha, "createdAt": "2026-12-30T03:00:00Z", "createdBy": ["os": "windows", "version": "0.7.0"]]
    try JSONSerialization.data(withJSONObject: req).write(to: dir.appendingPathComponent("import.json"))
    let pending = try SigningInbox.scan(directory: dir, now: now)
    expect(pending?.requestId == "req-001" && pending?.request.nonce == "n1", "scan-valid")
    let data = try SigningInbox.readP12(pending!)
    expect(SigningInbox.sha256Hex(data) == sha, "read-p12")
    let meta = SigningIdentityMeta(schemaVersion: 1, generation: 1, mode: "identity", teamId: "Y9G6H5HXCS", certificateSha256: String(repeating: "a", count: 64), certificateSerial: "0592", certificateExpiresAt: "2027-01-05T04:13:00Z", profileExpiresAt: "2027-01-05T04:13:00Z", source: "launcher-inbox", importedAt: "2026-12-30T03:00:00Z", profileApplicationIdentifier: "Y9G6H5HXCS.com.kratos.3ds2apple.Y9G6H5HXCS")
    try SigningInbox.finishSuccess(pending: pending!, meta: meta, directory: dir, now: now)
    expect(!fm.fileExists(atPath: dir.appendingPathComponent("identity.p12").path), "success-removes-p12")
    expect(!fm.fileExists(atPath: dir.appendingPathComponent("import.json").path), "success-removes-manifest")
    let resultData = try Data(contentsOf: dir.appendingPathComponent("import-result.json"))
    let result = try JSONDecoder().decode(SigningInboxResult.self, from: resultData)
    expect(result.state == "imported" && result.error == nil && result.teamId == "Y9G6H5HXCS" && result.certificateSha256?.count == 64 && result.nonce == "n1", "success-result-canonical")
    let raw = String(decoding: resultData, as: UTF8.self)
    expect(!raw.contains("identity.p12") && !raw.contains("sha256") && !raw.contains("password"), "success-result-no-secret-or-p12")
    // cancel: keeps p12 + manifest, writes cancelled/identity-cancelled
    try p12.write(to: dir.appendingPathComponent("identity.p12"))
    try JSONSerialization.data(withJSONObject: req).write(to: dir.appendingPathComponent("import.json"))
    let p2 = try SigningInbox.scan(directory: dir, now: now)!
    try SigningInbox.finishCancelled(pending: p2, directory: dir, now: now)
    let r2 = try JSONDecoder().decode(SigningInboxResult.self, from: Data(contentsOf: dir.appendingPathComponent("import-result.json")))
    expect(r2.state == "cancelled" && r2.error == "identity-cancelled", "cancel-result")
    expect(fm.fileExists(atPath: dir.appendingPathComponent("identity.p12").path) && fm.fileExists(atPath: dir.appendingPathComponent("import.json").path), "cancel-keeps-p12-manifest")
    // failure: keeps p12 + manifest, failed/error token
    try SigningInbox.finishFailure(pending: p2, error: .wrongPassword, directory: dir, now: now)
    let r3 = try JSONDecoder().decode(SigningInboxResult.self, from: Data(contentsOf: dir.appendingPathComponent("import-result.json")))
    expect(r3.state == "failed" && r3.error == "identity-wrong-password", "failure-result")
    expect(fm.fileExists(atPath: dir.appendingPathComponent("identity.p12").path), "failure-keeps-p12")
    // tampered sha -> inboxMissing
    var badReq = req; badReq["sha256"] = String(repeating: "0", count: 64)
    try JSONSerialization.data(withJSONObject: badReq).write(to: dir.appendingPathComponent("import.json"))
    do { _ = try SigningInbox.scan(directory: dir, now: now); expect(false, "bad-sha") } catch let e as SigningError { expect(e == .inboxMissing, "bad-sha") }
    // traversal file name -> inboxInvalid
    var evil = req; evil["file"] = "../evil.p12"
    try JSONSerialization.data(withJSONObject: evil).write(to: dir.appendingPathComponent("import.json"))
    do { _ = try SigningInbox.scan(directory: dir, now: now); expect(false, "traversal") } catch let e as SigningError { expect(e == .inboxInvalid, "traversal") }
    // expired manifest -> inboxInvalid
    var expired = req; expired["expiresAt"] = "2020-01-01T00:00:00Z"
    try JSONSerialization.data(withJSONObject: expired).write(to: dir.appendingPathComponent("import.json"))
    do { _ = try SigningInbox.scan(directory: dir, now: now); expect(false, "expired") } catch let e as SigningError { expect(e == .inboxInvalid, "expired") }
    // ad-hoc: single p12 without manifest
    try fm.removeItem(at: dir.appendingPathComponent("import.json"))
    let p3 = try SigningInbox.scan(directory: dir, now: now)
    expect(p3?.isAdHoc == true && p3?.requestId.hasPrefix("adhoc-") == true, "adhoc-single-p12")
    print("RESULT \(passed)/\(passed + failed) passed, \(failed) failed")
    exit(failed == 0 ? 0 : 1)
} catch { print("SETUP FAIL: \(error)"); exit(2) }
