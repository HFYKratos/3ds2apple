//
//  Main.swift - host tests for v4 provenance/four-state validation (M0).
//
import Foundation

var passed = 0
var failed = 0

func expect(_ condition: Bool, _ name: String) {
    if condition { passed += 1; print("PASS \(name)") }
    else { failed += 1; print("FAIL \(name)") }
}

func expectError(_ expected: SigningError, _ name: String, _ body: () throws -> Void) {
    do { try body(); failed += 1; print("FAIL \(name) (no error)") }
    catch let error as SigningError {
        if error == expected { passed += 1; print("PASS \(name)") }
        else { failed += 1; print("FAIL \(name) (got \(error.token), want \(expected.token))") }
    } catch { failed += 1; print("FAIL \(name) (unknown error)") }
}

let title = "0004000000ABCDEF"
let draftSHA = String(repeating: "a", count: 64)
let signedSHA = String(repeating: "b", count: 64)
let jobId = String(repeating: "c", count: 32)
let romSHA = String(repeating: "d", count: 64)

func makeBuild(opt: ProvenanceOptLevel = .O2, threads: Int = 1) -> ProvenanceBuild {
    ProvenanceBuild(optLevel: opt, lto: false, fastMath: false, threads: threads, chunked: false, resumed: false, linkMode: .archive, workerStackMB: nil)
}

func makeDeviceProvenance(draftId: String = draftSHA, job: String? = jobId, rom: ProvenanceSourceRom? = nil, name: String = "s2a-test-job-hook") -> PortableProvenance {
    PortableProvenance(schemaVersion: 1, origin: .device, jobId: job, draftId: draftId,
        builtBy: ProvenanceBuiltBy(name: name, version: "1.0", revision: nil),
        toolchain: ProvenanceToolchain(recomp3ds: nil, llvm: "22.1.8", linker: "ld64.lld", wrapper: "ioscc", abiVersion: 1),
        build: makeBuild(), sourceRom: rom ?? ProvenanceSourceRom(titleID: title, bytes: 16896, sha256: romSHA),
        deviceClass: "iPhone10,3/iOS16.7.16", gameInfoSource: .fixture, durationMs: 123)
}

func makePCProvenance() -> PortableProvenance {
    PortableProvenance(schemaVersion: 1, origin: .pc, jobId: nil, draftId: nil,
        builtBy: ProvenanceBuiltBy(name: "3ds2apple-launcher", version: "0.7.0", revision: "abc"),
        toolchain: ProvenanceToolchain(recomp3ds: "4b6de5d", llvm: "23.1.7", linker: "ld64.lld", wrapper: "winbuild", abiVersion: 1),
        build: makeBuild(opt: .O2, threads: 4), sourceRom: nil, deviceClass: nil, gameInfoSource: .pc, durationMs: nil)
}

func draftEnvelope(prov: PortableProvenance) -> V4ManifestEnvelope {
    V4ManifestEnvelope(state: .draft, platform: "ios-device", titleID: title, packSHA256: draftSHA, packFile: "GamePack-\(title).dylib", sourceLauncherPresent: false, topLevelToolchainLLVM: "22.1.8", topLevelBuildOptions: V4BuildOptionsView(optLevel: "O2", lto: false, fastMath: false), signature: nil)
}

func signedEnvelope(prov: PortableProvenance, signer: String, unsignedSHA: String, signedAt: String = "2026-12-30T03:00:00Z") -> V4ManifestEnvelope {
    let platform = prov.origin == .device ? "ios-device" : "windows"
    return V4ManifestEnvelope(state: .signed, platform: platform, titleID: title, packSHA256: signedSHA, packFile: "GamePack-\(title).dylib", sourceLauncherPresent: prov.origin == .pc, topLevelToolchainLLVM: prov.toolchain?.llvm, topLevelBuildOptions: V4BuildOptionsView(optLevel: prov.build.optLevel.rawValue, lto: prov.build.lto, fastMath: prov.build.fastMath), signature: V4SignatureView(signer: signer, signedAt: signedAt, unsignedSHA256: unsignedSHA))
}

func expectValid(_ prov: PortableProvenance, _ env: V4ManifestEnvelope, _ name: String) {
    do { try PortableProvenanceValidator.validate(provenance: prov, envelope: env); passed += 1; print("PASS \(name)") }
    catch { failed += 1; print("FAIL \(name) (\(error))") }
}

// valid cases
let dProv = makeDeviceProvenance()
expectValid(dProv, draftEnvelope(prov: dProv), "valid-draft-device")
expectValid(dProv, signedEnvelope(prov: dProv, signer: "device", unsignedSHA: draftSHA), "valid-F4a-signed-device")
expectValid(dProv, signedEnvelope(prov: dProv, signer: "pc", unsignedSHA: draftSHA), "valid-F4b-signed-pc")
let pcProv = makePCProvenance()
expectValid(pcProv, signedEnvelope(prov: pcProv, signer: "pc", unsignedSHA: draftSHA), "valid-PC-built-signed")

// invalid cases
expectError(.invalidBuildManifest, "draft-with-signature") {
    var env = draftEnvelope(prov: dProv)
    env = V4ManifestEnvelope(state: .draft, platform: env.platform, titleID: env.titleID, packSHA256: env.packSHA256, packFile: env.packFile, sourceLauncherPresent: false, topLevelToolchainLLVM: env.topLevelToolchainLLVM, topLevelBuildOptions: env.topLevelBuildOptions, signature: V4SignatureView(signer: "device", signedAt: "2026-12-30T03:00:00Z", unsignedSHA256: draftSHA))
    try PortableProvenanceValidator.validate(provenance: dProv, envelope: env)
}
expectError(.invalidProvenance, "draft-origin-pc") {
    var env = draftEnvelope(prov: dProv)
    env = V4ManifestEnvelope(state: .draft, platform: "windows", titleID: title, packSHA256: draftSHA, packFile: "GamePack-\(title).dylib", sourceLauncherPresent: true, topLevelToolchainLLVM: nil, topLevelBuildOptions: nil, signature: nil)
    try PortableProvenanceValidator.validate(provenance: pcProv, envelope: env)
}
expectError(.invalidProvenance, "device-missing-jobId") {
    let prov = makeDeviceProvenance(job: nil)
    try PortableProvenanceValidator.validate(provenance: prov, envelope: draftEnvelope(prov: prov))
}
expectError(.invalidProvenance, "device-missing-sourceRom") {
    let prov = PortableProvenance(schemaVersion: 1, origin: .device, jobId: jobId, draftId: draftSHA,
        builtBy: ProvenanceBuiltBy(name: "s2a-test-job-hook", version: "1", revision: nil), toolchain: nil, build: makeBuild(), sourceRom: nil, deviceClass: nil, gameInfoSource: .fixture, durationMs: nil)
    try PortableProvenanceValidator.validate(provenance: prov, envelope: draftEnvelope(prov: prov))
}
expectError(.invalidProvenance, "device-bad-jobId-hex") {
    let prov = makeDeviceProvenance(job: String(repeating: "C", count: 32))
    try PortableProvenanceValidator.validate(provenance: prov, envelope: draftEnvelope(prov: prov))
}
expectError(.invalidProvenance, "draftId-mismatch-pack-sha") {
    let prov = makeDeviceProvenance(draftId: String(repeating: "e", count: 64))
    try PortableProvenanceValidator.validate(provenance: prov, envelope: draftEnvelope(prov: prov))
}
expectError(.invalidProvenance, "signed-device-draftId-mismatch-unsigned") {
    let prov = makeDeviceProvenance(draftId: String(repeating: "e", count: 64))
    try PortableProvenanceValidator.validate(provenance: prov, envelope: signedEnvelope(prov: prov, signer: "device", unsignedSHA: draftSHA))
}
expectError(.invalidProvenance, "signed-pc-signer-device") {
    try PortableProvenanceValidator.validate(provenance: pcProv, envelope: signedEnvelope(prov: pcProv, signer: "device", unsignedSHA: draftSHA))
}
expectError(.invalidBuildManifest, "signed-missing-signature") {
    var env = signedEnvelope(prov: dProv, signer: "device", unsignedSHA: draftSHA)
    env = V4ManifestEnvelope(state: .signed, platform: env.platform, titleID: env.titleID, packSHA256: env.packSHA256, packFile: env.packFile, sourceLauncherPresent: false, topLevelToolchainLLVM: env.topLevelToolchainLLVM, topLevelBuildOptions: env.topLevelBuildOptions, signature: nil)
    try PortableProvenanceValidator.validate(provenance: dProv, envelope: env)
}
expectError(.invalidBuildManifest, "signedAt-bad-format") {
    try PortableProvenanceValidator.validate(provenance: dProv, envelope: signedEnvelope(prov: dProv, signer: "device", unsignedSHA: draftSHA, signedAt: "2026-12-30T03:00:00+08:00"))
}
expectError(.invalidProvenance, "toolchain-llvm-conflict") {
    var env = draftEnvelope(prov: dProv)
    env = V4ManifestEnvelope(state: .draft, platform: env.platform, titleID: env.titleID, packSHA256: env.packSHA256, packFile: env.packFile, sourceLauncherPresent: false, topLevelToolchainLLVM: "23.1.7", topLevelBuildOptions: env.topLevelBuildOptions, signature: nil)
    try PortableProvenanceValidator.validate(provenance: dProv, envelope: env)
}
expectError(.invalidProvenance, "buildOptions-conflict") {
    var env = draftEnvelope(prov: dProv)
    env = V4ManifestEnvelope(state: .draft, platform: env.platform, titleID: env.titleID, packSHA256: env.packSHA256, packFile: env.packFile, sourceLauncherPresent: false, topLevelToolchainLLVM: env.topLevelToolchainLLVM, topLevelBuildOptions: V4BuildOptionsView(optLevel: "O3", lto: false, fastMath: false), signature: nil)
    try PortableProvenanceValidator.validate(provenance: dProv, envelope: env)
}
expectError(.invalidProvenance, "pc-with-jobId") {
    let prov = PortableProvenance(schemaVersion: 1, origin: .pc, jobId: jobId, draftId: nil, builtBy: ProvenanceBuiltBy(name: "3ds2apple-launcher", version: "1", revision: nil), toolchain: nil, build: makeBuild(), sourceRom: nil, deviceClass: nil, gameInfoSource: .pc, durationMs: nil)
    try PortableProvenanceValidator.validate(provenance: prov, envelope: signedEnvelope(prov: pcProv, signer: "pc", unsignedSHA: draftSHA))
}
expectError(.invalidProvenance, "device-launcher-name") {
    let prov = makeDeviceProvenance(name: "3ds2apple-launcher")
    try PortableProvenanceValidator.validate(provenance: prov, envelope: draftEnvelope(prov: prov))
}
expectError(.invalidProvenance, "profile-with-backslash") {
    let prov = PortableProvenance(schemaVersion: 1, origin: .device, jobId: jobId, draftId: draftSHA,
        builtBy: ProvenanceBuiltBy(name: "s2a-test-job-hook", version: "1", revision: "x\\y"), toolchain: nil, build: makeBuild(), sourceRom: ProvenanceSourceRom(titleID: title, bytes: 1, sha256: romSHA), deviceClass: nil, gameInfoSource: .fixture, durationMs: nil)
    try PortableProvenanceValidator.validate(provenance: prov, envelope: draftEnvelope(prov: prov))
}
expect(PortableProvenanceValidator.isDeviceClass("iPhone10,3/iOS16.7.16"), "deviceClass-valid")
expect(!PortableProvenanceValidator.isDeviceClass("iPhone10,3/iOS16.7.16/extra"), "deviceClass-two-slashes-rejected")
expect(!PortableProvenanceValidator.isDeviceClass(String(repeating: "x", count: 65)), "deviceClass-too-long")

print("RESULT \(passed)/\(passed + failed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
