# 0.7.0 v2 — App 侧实现（task-54；worktree `ios-ui-v2`）

> 设计依据（冻结）：`.internal/0.7.0-app-v2-design.md` = 130,732 B / 505 行（wc -l；含末行 506）/ `2ddc4f5a7e8f741a74a1b72e567e3686da94634d08d7c3c9360f4e2f0edfaa54`；契约 v2.0 final `57d9afce…`；gpu `4c8f1d29…`。
> 实现差异只写本文件与交付 handoff/README；不再改设计。

## 文件落点（计划）
- `Sources/Signing/`：`OnDeviceSelfSign.swift`（M1 迁入，已完成）、`SigningError.swift`（token 映射，已完成）、`PortableProvenance.swift`（v4 provenance/四态校验，已完成）；待：`PackSigner.swift`（公开 `signFile(jobID:)` + internal `signStream` 流式 4 MiB/16 KiB 页/原子输出/X25519? 无）、`BuildJobCoordinator.swift`（registry/job 记录/单次 token/上下文）、`SigningIdentityStore.swift`（Keychain A：SecIdentity 或 SecKey+cert+meta）、`SigningImportService.swift`（p12/密码/多 identity/校验/token）、`SigningInbox.swift`（`Library/Caches/Signing Inbox/` 协议）、`DraftSealer.swift`（signed v4 store-only ZIP）、`ExportHereService.swift`、`SigningService.swift`、`TestJobHook.swift`（`#if V2_TEST_JOB_HOOK`）、`SigningIdentityPage.swift`/`SigningPasswordSheet.swift`/`SigningInboxBanner.swift`。
- `Sources/PackV4/` 或并入 `PortablePackage.swift`/`GamePackInspection.swift`/`GameImportService.swift`：v4 manifest 解码/校验、`pack.json` 可选字段、Tier-1 `CD identifier==Bundle.main.bundleIdentifier`→`wrong-app`、draft 拒 `draft-not-signed`、`maxPackBytes` 600 MiB、共用条目 `GamePack-<TID>.dylib`。
- `Tests/SigningTests/`（新 host 测试：`run.sh` + `Main.swift`；M0 provenance 25 项）；`Tests/PortablePackageTests/` 增 v4 用例；`Resources/{en,zh-Hans}.lproj/Localizable.strings` +45–50 键；`project.yml` 增 `V2_TEST_JOB_HOOK` QA-only 配置（默认构建不含）。
- 证据：`/mnt/data/3ds2apple/verification-0.7.0/ios-ui/ondevice-poc/v2/`（`implementation-plan.md`、`host-streaming/`、`build/`、`tests/`、README/SHA256SUMS 更新）。

## 里程碑
- **M0（本次）**：M1 signer 迁入 + `SigningError` token 集合（final+gpu）+ `PortableProvenance` 模型/四态校验器 + host 测试（provenance）+ 实现计划/落点；VM 编译测试。
- **M1**：`PackSigner.signFile(jobID:)` + `signStream` 流式签名器（tiny/M1 向量 CD 一致；524 MB RSS≤500 MB；UTCTime/DER slot7/MH_DYLIB/草稿槽/无 CMS 门）+ `SigningIdentityStore` Keychain A + `SigningImportService` + `SigningInbox`。
- **M2**：v4 importer/Tier-1/`pack.json`/draft 拒/F4a（`BuildJobCoordinator`/`DraftSealer`/`TestJobHook`/`SigningService`）+ `ExportHereService` + loader/库。
- **M3**：UI（Settings→其他→Signing 页；banner；密码 sheet；build-result-card/确认/错误）；L10n 中英对称；`project.yml` hook 配置。
- **M4**：QA-only v2 构建（与 launcher 协调 0592/round，默认 0.7.0/b1 槽；报 IPA/hash）；host/模拟/负向/零泄漏测试；证据/README/handoff。

## M1a（2026-12-30 11:14；已提交）
- `PackStream.swift`: internal `PackStreamSigner.signStream` (4 MiB chunks / 16 KiB page hashes / precomputed estimate / header patch / atomic output / verifyAfterSign / cancel-space-IO errors / draft no-CMS gate / profile-aware validation).
- tiny M1 draft `adhoc-draft.dylib` (33,360 B, WDA bundle `com.kratos.wda.xctrunner`): output 39,728 B, CD `97bc3bbe14f93cd8a82f3eef1d9b245bc04825911e91136ae03468704afb77c7` == M1/host reference; `unsignedBytes=32928`, `signatureBytes=6800`; 11/11 streaming tests PASS; host `verify_poc_dylib.py --ref` ok=True (ref_bytes 39728).
- Pending M1b: `PackSigner.signFile(jobID:)` public entry + `BuildJobCoordinator` + `SigningIdentityStore` (Keychain A) + `SigningImportService` + `SigningInbox`; 524 MB host RSS evidence pending large fixture.

## M1b part1 (2026-12-30 11:22)
- `SigningIdentityStore.swift`: Keychain A store (SecIdentity preferred, Key+Cert fallback; meta generic password; WhenUnlockedThisDeviceOnly / not synchronizable; atomic replace keeps old on failure; remove; status/loadActive; injected profile reader/clock).
- `SigningImportService.swift`: one-shot SecPKCS12Import (+ -25293 wrongPassword / invalidP12), multi-identity filter by profile DeveloperCertificates, team/profile/appid validation via M1, RSA key probe, cert/profile expiry (minimal DER validity reader).
- `SigningInbox.swift`: Library/Caches/Signing Inbox protocol (import.json/import-result.json canonical fields, aliases read by launcher; ad-hoc single p12; success deletes p12+manifest; cancel keeps; failed keeps + optional failed/; 3 attempts constant; cleanup).
- Token mapping aligned to Lead 11:22 ruling: draft+signature -> invalid-build-manifest; origin=pc+signer=device -> invalid-provenance; draft dylib with CMS -> draft-invalid.
- Host tests: M0 re-run 22/22 PASS; inbox 14/14 PASS (scan/read/success/cancel/failure/tamper/traversal/expired/ad-hoc).
