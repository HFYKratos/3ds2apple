# S2Arm upstream NOTICE — provenance

This directory contains the upstream **NOTICE** file of S2Arm, included in full for
Apache License 2.0 section 4(d) attribution compliance:

- Upstream project: **S2Arm** — https://github.com/jhaizhou-ops/S2Arm
- Snapshot: main commit `0beba688c22aca70bd06e118e73daf7bc98affd5` (2026-12-29)
- Fetched: 2026-12-29 (GitHub REST contents API; 11,479 bytes)
- File: `NOTICE` (verbatim upstream copy; SHA-256
  `290894057d5c16200bc73998162b015368b19d003e038d394a45882bc7105e78`)
- Licence: Apache-2.0, Copyright 2026 S2Arm contributors (licence text in this
  repository at `licenses/Apache-2.0.txt`)

Only the S2Arm copyright notice and the `pack/selfsign` algorithm pertain to
3ds2apple's port in `launcher/windows/src/ThreeDsTwoApple.Launcher.Core/BuildPipeline/PcFreeSelfSign.cs`
(see `tools/pcfree-selfsign/README.md`). The other entries in S2Arm's NOTICE
describe S2Arm components that are not used by 3ds2apple; they are retained in
full so the upstream attribution is not altered.

3ds2apple records the port and modifications in `NOTICE`, `THIRD_PARTY_LICENSES.md`
section 2.9 and `THIRD_PARTY.md` (Runtime and tooling). From 0.7.0 the release
packages are to carry `licenses/s2arm/NOTICE` alongside `licenses/Apache-2.0.txt`;
release gate: launcher packaging and `scripts/release/verify-release.sh` must
include and verify this file before the 0.7.0 release.