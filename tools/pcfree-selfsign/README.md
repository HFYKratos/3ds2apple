# pcfree-selfsign — attribution

The PC-free GamePack signing shape in the launcher is a C# port of the S2Arm
`pack/selfsign` algorithm:

- Upstream: **S2Arm** — https://github.com/jhaizhou-ops/S2Arm (main snapshot
  `0beba688c22aca70bd06e118e73daf7bc98affd5`, 2026-12-29; refs mirrored in
  `verification-0.7.0/docs/refs/S2Arm/`), license **Apache-2.0**, Copyright 2026
  S2Arm contributors.
- Ported file: `launcher/windows/src/ThreeDsTwoApple.Launcher.Core/BuildPipeline/PcFreeSelfSign.cs`
  (offline re-signing of a draft-signed arm64 dylib: CodeDirectory v0x20400 /
  SHA-256 / 16 KiB pages / 7 special slots, identifier = target app bundle id,
  XML + DER entitlements = `application-identifier` + `com.apple.developer.team-identifier`,
  detached CMS with contentType/signingTime/messageDigest/Apple cdhashes2/cdhashes,
  chain leaf + WWDR G3 + Apple Root, rewritten `LC_CODE_SIGNATURE` / `__LINKEDIT`).
- Apple public certificates embedded for the CMS chain: WWDR G3 (`dcf21878…`, 1109 B)
  and Apple Root CA (`b0b1730e…`, 1215 B) under
  `launcher/windows/src/ThreeDsTwoApple.Launcher.Core/Resources/`.
- The tiny arm64 dummy executable (`Resources/PcFreeDummyExecutable`, 32,936 B,
  SHA-256 `ee976ae33781f3f8e0013a0102b5389b4c3290ccb88cc8421433cd6753e318ff`) is
  built from `int main(void){return 0;}` with clang/ld64.lld (minimal Mach-O with
  only `__mh_execute_header`/`_main`) and only exists so plumesign can produce the
  draft signature that the selfsign step replaces.
- This port was developed in parallel with gpu's PoC (outside the repository); the
  CodeDirectory produced by the launcher matches the device-verified A-variant
  fixture (`CDHash 8bdfee8c3560dd28a0d759293ce882eb6d9d579f73b7e6c93e39890ae4a8b9d0`).

**NOTICE / THIRD_PARTY_LICENSES / THIRD_PARTY.md attribution** for this S2Arm
Apache-2.0 port is recorded in `NOTICE` (S2Arm section), `THIRD_PARTY_LICENSES.md`
section 2.9 and `THIRD_PARTY.md` (Runtime and tooling); this file records the exact
source, files and modifications for that entry. The full upstream S2Arm NOTICE is
kept in `licenses/s2arm/NOTICE` (provenance in `licenses/s2arm/README.md`); it is
carried in the 0.7.0 release packages (launcher packaging/verification must include
it before release).
