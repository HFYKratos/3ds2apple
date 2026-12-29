# 0.7.0 PC-free 技术方案与导入/签名校验规范（gpu spec v1）

> 版本：v1（2026-12-29 17:48 CST 初稿；18:05 对齐 Lead 裁决/契约 §12、ios-ui 实现与真实样本实测；**A 真机 PoC 结果待 18:10 后回填**）。
> 权威范围：`.32a` schema v3 / `signature` / `--signed-pack` CLI / 设备端导入校验（ZIP、一致性、team、Tier-1 CMS/Mach-O）/ 布局 `GamePacks/<TID>/` + `Games/<TID>/` / 库合并 / A PoC 矩阵。
> 对齐：`.internal/0.7.0-pc-free-contract.md` §12（`b7a78fd8…`）、`.internal/0.7.0-pc-free-design.md` v1.0（`fc0f2b49…`）、Lead 18:25 裁决；实现以本文件 + 契约为准；错误 token/文案以 ios-ui 实现（`verification-0.7.0/ios-ui/`）为准。
> 证据边界：样本、签名件、日志、截图只放 `/mnt/data`（长期证据 `/mnt/data/3ds2apple/verification-0.7.0/gpu/`），**不入 git/公开**；报告/日志不含 UDID、Apple ID、邮箱、证书 subject 全文、私钥、p12。

## 0. 结论摘要（TL;DR）

- **可行性（待 A 实测）**：dev-signed（get-task-allow）app 从自身 `Documents/` dlopen **同一 Apple 开发团队签名**的 GamePack 预期可行；iBuilder v0.2.6 已有先例（dev-signed app 从 `Documents/DmGameProbe.framework` dlopen 同身份签的 framework；ad-hoc 构建明确标 export-only/never booted）。iOS 没有 `disable-library-validation` entitlement；预期门是：dylib 为有效 Apple 开发证书 CMS 签名（证书链到 Apple WWDR/Root）、team 与主 app 相同、thin arm64 MH_DYLIB、有 `LC_CODE_SIGNATURE`；**不需要** dylib 内嵌 profile/entitlements（空 `<dict/>`）；主 app 的 profile/get-task-allow 保留即可。unsigned/ad-hoc/异 team 预期 dlopen 失败。
- **模型**：PC 侧（launcher）用与已装 app 相同的签名身份/team 离线签 GamePack dylib → builder 打 `.32a` schema v3 → 设备 `Documents/Import Here/` 或 Files 打开 → app 校验并落 `Documents/GamePacks/<TID>/` → `AOTPackageLoader` 从 Documents dlopen/注册。**设备不存 p12、不登录 Apple ID、不 zsign、不设备内重签/编译。**
- **builder/pack v3 已实现并合并**：commit `77cb74e`（main 上 `6f3774d`）；`cargo test -p builder-pack` 全 PASS（lib 111 + main 3 + CLI 16）；release binary `builder/target/release/3ds2apple-pack`（2,115,832 B / `c592d9d9…`）；真实 MHXX pack-only v3 样本已生成并完成 import/verify 往返（§2.6）。
- **Tier-1 CMS 校验已可实现且已用真实样本验证**：ios-ui 在 `ios/app/Sources/GamePackInspection.swift` 用纯 Swift Mach-O + DER 解析（不依赖 macOS 专有 API）读取 `LC_CODE_SIGNATURE → CS_SuperBlob → CMS SignedData → certificates [0]`，对每张证书完整 DER 算 SHA-256 并与 manifest `certificateSha256` 匹配，再校验其 subject OU 与 app team、CodeDirectory teamID 与 app team 一致；**实测样本叶证书在证书集第 3 张（非第一张）**；详见 §5。
- **A PoC 矩阵**（§6）：A（iPhone10,3 / iOS 16.7.16）必测；B 已归还、本轮**不测**（标 UNTESTED）；异 team 实际证书不可得 → 以 manifest 注入/异 team 字段拒收 + 机制说明，实际异 team 签名 dylib 记 UNTESTED。**① 同 team dlopen 若失败：立即报 Lead，不写闭环 PASS，按报告 §8 fallback 由 Lead 定。**
- **样本两份等价**：gpu 样本（`0fbe4560…`，取自 0.6.7 diag#2 signed IPA）与本文件 §2.6；launcher 样本（`verification-0.7.0/launcher/sample/...`，175,311,528 B/`2beb0adc…`，signed pack `6ecc55b8…`）因重签 CMS 时间戳不同而 hash 不同，结构/规则一致；**A PoC 以 QA/launcher 约定样本为准，gpu 样本用于交叉验证/负向夹具**。

## 1. 技术判定与实测依据

### 1.1 平台机制（参考先例，不复制代码）

- **iBuilder v0.2.6**（MIT；证据 `/mnt/data/3ds2apple/verification-0.6.6/pc-free-survey/refs/ibuilder-*.md`）：SideStore/AltStore 安装的 dev-signed app；有 `.p12` 时 Keychain 身份 → zsign 签 framework → app 内 dlopen；无 `.p12` 时 zsign ad-hoc 导出，标 `signature=adhoc-export` 且 **never booted**。说明 dev-signed app + 同 identity 签名 framework 从 Documents dlopen 是既有可行路径。
- **S2Arm**（Apache-2.0）：设备端导入用户 `.p12` → self-sign 游戏 dylib（selfsign.c/s2a-selfsign）再从 `放这里导入`/`Import Here` 加载；app 本身仍由 AltStore/SideStore/PC 安装+续期。3ds2apple 因**设备不存 p12/不重签**选择更轻模型：PC 用当前签名身份签，设备只校验+dlopen。
- **iOS 约束**：无 `disable-library-validation`；dev-signed app（get-task-allow）不会禁用 library validation，但允许加载**同一 team 且有效 Apple 签名**的 dylib；ad-hoc/unsigned/异 team 由 amfid/dyld 拒绝（预期 `dlopen` 返回 NULL + dlerror）。主 app 仅需保持现有签名/profile，不因导入 dylib 改动。

### 1.2 签名方式与实测事实（launcher + gpu host 实测，2026-12-29 17:20–17:35）

- **stock plumesign 离线签 GamePack**：最小 `.framework` 包装 `GP.framework/{Info.plist, GP}`（`GP` = unsigned `GamePack-0004000000197100.dylib` 523,181,032 B）→ `plumesign sign --package GP.framework --pem identity-0592.pem [--provision profile-0.6.3-067.mobileprovision]`（**无 `--apple-id`**；Linux host 可跑）→ RC=0，约 9 s；取回 `GP` = **527,277,040 B**。
- **输出特征**：`LC_CODE_SIGNATURE=(dataoff 523181040, datasize 4096000)`；CMS 证书链 = 叶 `0592`、WWDR G3、Apple Root（**顺序实测为 WWDR、Root、叶**）；entitlements 空 `<dict/>`；无 `LC_LOAD_DYLIB`；9 个 stored sections 与 unsigned 逐字节一致（仅追加签名块）。与 diag#2 signed IPA 内嵌 GamePack 同尺寸；**CMS 含签名时间戳 → 每次重签 sha256 变**（包必须按 signed 字节记录 hash，重签后需重新导出 `.32a`）。
- **profile 不嵌入 dylib**：证书有效期（0592 至 2027-12-29）与 app profile 到期（2027-01-05）独立；profile 过期需刷新 app，但旧 dylib 不必重签；证书被撤销则旧签 dylib 失效；**同 team 换新证书后旧 dylib 是否仍可加载未测**（0.7.0 初版要求 `.32a` team == app 当前 team；建议用当前 identity 重签）。
- **真实样本**（MHXX 0.6.7 diag#2 signed IPA 内嵌）：signed `527,277,040 B` / sha256 `0fbe45607ee49072fea49e3903f3264a528d84f62e9c082d3e89991c14dd123b`；对应 unsigned `523,181,032 B` / `12b9787f54a3277d59f84181c6543d8a5c5ed4d65e5c7023eb24efc2ea7fae62`（9 sections 相同，仅签名块差异）。

### 1.3 真实样本结构实测（用于 Tier-1 校验与 ios-ui VM 验证）

| 项 | 实测值（`GamePack-signed.dylib`） |
|---|---|
| Mach-O header | magic `0xfeedfacf`（thin 64 LE）、cputype `0x0100000c`（ARM64）、filetype `6`（MH_DYLIB）、ncmds 15 |
| `LC_CODE_SIGNATURE`(0x1d) | dataoff `523181040`、datasize `4096000`；文件总长 `527277040`，范围合法 |
| `CS_SuperBlob` @dataoff | magic `0xfade0cc0`、length `4092836`、count `4`（big-endian） |
| slots | `0x0`=44（CodeDirectory）、`0x2`=4087689、`0x5`=4087881、`0x10000`=4088069（CMS）；偏移相对 superblob 起点 |
| signature slot | blob magic `0xfade0b01`、length `4767`；**CMS DER = blob[8..<4767]，共 4759 B**（不是整个 4096000 B） |
| CodeDirectory | magic `0xfade0c02`、length `4087645`、version `0x20400`、teamOffset 114 → team `Y9G6H5HXCS`、identifier `GamePack-0004000000197100` |
| CMS 外层 | `ContentInfo SEQUENCE { OID 1.2.840.113549.1.7.2, [0] EXPLICIT SignedData SEQUENCE }`；SignedData: version INTEGER、digestAlgorithms SET、encapContentInfo SEQUENCE（detached，无 eContent）、**certificates [0] IMPLICIT (0xA0)**、signerInfos SET |
| 证书集（3 张） | `[0]` WWDR G3（DER 1109 B / sha256 `dcf21878…`）、`[1]` Apple Root CA（1215 B / `b0b1730e…`）、`[2]` **叶证书**（DER 1462 B / sha256 `90d9feb66bd3017a97fef28469bf23e62c636856f21803375d18c9aa83adc634`；serial `0592F58DF52EC6ABA953E280FDA9DFEE`；subject OU `Y9G6H5HXCS`） |
| 叶证书 hash 对照 | `90d9feb6…` == `.32a` manifest `signature.certificateSha256`（DER 为完整 TLV，含 `30 82 05 b2` 头） |

> **隐私/日志**：叶证书 subject 含个人邮箱/UID/姓名；日志/错误/证据只记录 DER sha256、serial、OU/team，**不得打印 subject 全文**。证书顺序不可假设：必须遍历 `[0]` 中所有证书按 DER sha256 匹配 manifest，不能取第一张。

## 2. `.32a` schema v3（PC-free 签名便携包）—— 权威定义

### 2.1 顶层与示例

`.32a` 仍是 ZIP32（`<out>/builds/<TITLEID>-<name>.32a`，首 entry `manifest.json`，沿用扩展名/UTI）。schema v3 仅在 `builds export` 传入 `--signed-pack` 时写出；无新参数仍写 v1/v2（字节语义不变）。**v3 必须带 top-level `signature` 对象**。

```json
{
  "format": "3ds2apple-build",
  "schemaVersion": 3,
  "titleID": "0004000000197100",
  "displayName": "MONSTER HUNTER XX",
  "productCode": "CTR-P-MHXX",
  "aotVersion": 1,
  "appVersion": "0.7.0",
  "builtAt": "2026-12-29T09:29:04Z",
  "platform": "linux",
  "toolchain": { "clang": "", "llvm": "" },
  "buildOptions": { "optLevel": "O2", "lto": false, "fastMath": false },
  "pack": {
    "file": "GamePack-0004000000197100.dylib",
    "bytes": 527277040,
    "sha256": "0fbe45607ee49072fea49e3903f3264a528d84f62e9c082d3e89991c14dd123b",
    "format": "gamepack-macho",
    "abiVersion": 1
  },
  "signature": {
    "format": "apple-codesign-cms",
    "kind": "apple-development",
    "teamId": "Y9G6H5HXCS",
    "certificateSha256": "90d9feb66bd3017a97fef28469bf23e62c636856f21803375d18c9aa83adc634",
    "certificateSerial": "0592F58DF52EC6ABA953E280FDA9DFEE",
    "unsignedBytes": 523181032,
    "unsignedSha256": "12b9787f54a3277d59f84181c6543d8a5c5ed4d65e5c7023eb24efc2ea7fae62"
  },
  "gameInfoSha256": "1993a6359fe9b23cc6e0a21b34dd5be584fa69d89aa2ac14de481038a12724e4",
  "rom": { "included": false },
  "update": null,
  "dlc": [],
  "sourceLauncher": { "os": "linux", "version": "0.7.0-gpu-poc" }
}
```

### 2.2 字段语义（权威；全部 camelCase）

| 字段 | 规则 |
|---|---|
| `schemaVersion` | 固定 `3`；v1/v2 规则保持不变。无 `signature` 的 v3 拒绝；v1/v2 带 `signature` 拒绝。 |
| `signature.format` | 仅 `apple-codesign-cms`。 |
| `signature.kind` | 仅 `apple-development`；ad-hoc/其他值拒绝（`distribution` 也不收）。 |
| `signature.teamId` | Apple Team ID，`[A-Z0-9]{10}`。 |
| `signature.certificateSha256` | 叶代码签名证书 DER 的 SHA-256，64 位小写 hex（builder 导出时归一化为小写；import 校验格式）。 |
| `signature.certificateSerial` | 可选，1–64 位 hex（`[0-9A-Fa-f]`）。 |
| `signature.unsignedBytes` / `unsignedSha256` | 签名前 GamePack 的字节数/小写 hex sha256；>0；由 builder 从源 package 的 unsigned `GamePack.dylib` 计算。 |
| `pack.*` | `file` 固定 `GamePack-<TITLEID>.dylib`；`bytes`/`sha256` = **signed** dylib；`format="gamepack-macho"`；`abiVersion=1`。 |
| `gameInfoSha256` | `.32a` 内 `GameInfo.json` 字节的 SHA-256（v3 导出时 builder 将包内 `GameInfo.pack` 规范化为 signed 后重算）。 |
| `update`（可选） | v2 结构不变；**`aotPackSha256` 必须等于 signed `pack.sha256`**。 |
| `dlc`（可选） | v2 结构不变（data-only，1..64、唯一、按 titleID 排序）。 |
| `rom` | 含 ROM 时 `{included:true,file,bytes,sha256}`；不含时 `{included:false}`（pack-only，A 样本）。 |
| `appVersion` | 仅信息；**不设 `minAppVersion`/`runtimeABI`**（`schemaVersion=3`+`pack.abiVersion=1`+`aotVersion` 足够；未来不兼容再 bump schema）。 |
| `sourceLauncher` | `{os, version}` 信息；launcher 可写自身版本。 |

### 2.3 关系与不变式

- `.32a` 内 `GameInfo.json` 为 **builder 包格式**（`packFile: "GamePack.dylib"`、`pack{sha256,bytes,format}`；可有 `romFile/romSha256/romBytes/coverPath` 等）；**v3 导出时其 `pack.bytes/sha256` 必须等于 signed pack**，`gameInfoSha256` 指向该规范化字节。app 校验后另生成 pushed 格式 `GameInfo.json` 落 `Games/<TID>/`（不原样拷贝包内 GameInfo；见 §3）。
- `pack.file` 必须与 `GamePack-<TITLEID>.dylib` 一致；`pack.format` 在 `.32a` 中为 `gamepack-macho`。
- `update.aotPackSha256 == pack.sha256`；update/DLC 的 title 族/版本/哈希校验沿用 v2 规则。
- 源 package（`<out>/packages/<TID>/`）**保持 unsigned** `GamePack.dylib` 作为 provenance；builder 只把 `--signed-pack` 写入 `.32a` 并写 signed `pack`/`GameInfo`。`builds import` 解包 v3 后则把 **signed** 字节落到 `packages/<TID>/GamePack.dylib` 并写入规范化（signed）`GameInfo.json`（`packages verify` 通过；重导出需再次提供 `--signed-pack`）。
- **与 launcher 分工**：签名与身份/profile 管理、CMS 证书 DER hash/team 提取由 **launcher** 做；builder 不签名、不见私钥、不做 CMS 密码学校验（只校验形状 + thin arm64 `MH_DYLIB` + `LC_CODE_SIGNATURE` 范围）；设备端做 Tier-1 校验（§5）。

### 2.4 兼容策略

- builder 读 1/2/3；v1/v2 导出/导入/`builds list` 行为与 0.6.7 相同（无新参数仍写 v1/v2）。
- 旧 reader（0.6.x launcher）遇 v3：报既有 clear error `unsupported build manifest schemaVersion 3 ... update 3ds2apple`（拒绝，不忽略 signature）。
- **设备端只收 v3**；v1/v2 `.32a` → 明确拒绝（`unsupported-schema`，提示需 0.7.0 签名包），不放行。
- `.32a` 仍 ZIP32 < 4 GiB；单包上限（契约 §12.3）：pack ≤600MB、ROM ≤4GB、cover ≤8MB、manifest ≤1MB、总 ≤ ZIP32/可用空间；超限明确报错（初版不做 ZIP64/`.img` 拆分）。

### 2.5 builder/pack CLI 与输出（已实现）

```text
3ds2apple-pack --out <OUT> builds export --title-id <TID> \
    --signed-pack <signed-GamePack.dylib> \
    --signature-team <TEAM> --signature-cert-sha256 <HEX> \
    [--signature-cert-serial <HEX>] [--signature-kind apple-development] \
    [--app-version 0.7.0] [--launcher-version <VER>] [--json]
```

- `--signed-pack`/签名参数要求**恰好一个显式 `--title-id`**（`--all`/多 title 报错）；`--signed-pack` 必须是存在、thin arm64 `MH_DYLIB`、有合法 `LC_CODE_SIGNATURE` 范围；unsigned 源 package 必须已通过 `packages verify`。
- `builds export --json` / `builds list --json` additive 字段：`schemaVersion`、`signed`、`signature`、`unsignedPackBytes`、`unsignedPackSha256`（list summary 另有 `teamId`、`certificateSha256`）；`builds import --json` 的 `imported` 增 `schemaVersion/signed/signature`。旧字段不删。
- 错误：缺签名参数/非单 title/非 arm64/无 `LC_CODE_SIGNATURE`/哈希不符/签名元数据非法（team、cert sha、serial、kind）均清晰报错；`import` 拒 v3 篡改 signature/GameInfo/update 绑定、拒 v4+。
- 构建/测试：`cd builder && CARGO_TARGET_DIR=<shared> cargo test -p builder-pack`（111+3+16 PASS）；release 二进制 `builder/target/release/3ds2apple-pack`（2,115,832 B / `c592d9d9…`）。

### 2.6 真实样本（pack-only MHXX；A PoC 用；不入 git）

| 文件（`/mnt/data/3ds2apple/verification-0.7.0/gpu/samples/`） | bytes | sha256 |
|---|---|---|
| `0004000000197100-MONSTER HUNTER XX.32a` | 175,311,472 | `bfc60f4bdf1dabaccb56e426a31a74b4925b2a933c81874abe08c709f1c19e87` |
| `GamePack-signed.dylib`（`.32a` 内条目同名） | 527,277,040 | `0fbe45607ee49072fea49e3903f3264a528d84f62e9c082d3e89991c14dd123b` |
| `GamePack-unsigned.dylib`（provenance） | 523,181,032 | `12b9787f54a3277d59f84181c6543d8a5c5ed4d65e5c7023eb24efc2ea7fae62` |

- `.32a` entries：`manifest.json`(1221 B)、`GamePack-0004000000197100.dylib`(527,277,040 B)、`GameInfo.json`(362 B)；无 ROM/update/DLC（`rom.included=false`，pack-only）。
- `GameInfo.json` 规范化后 `pack={sha256:0fbe4560…, bytes:527277040, format:"macho"}`；sha256 `1993a6359fe9b23cc6e0a21b34dd5be584fa69d89aa2ac14de481038a12724e4` == manifest `gameInfoSha256`。
- **已验证**：Python `zipfile.testzip()` 全过；`builds import --replace` 到独立 root → `packages/0004000000197100/{GamePack.dylib(527,277,040 B/0fbe4560…), GameInfo.json(362 B)}`；`packages verify` ok；`builds list` 无错。
- **launcher 样本**：`/mnt/data/3ds2apple/verification-0.7.0/launcher/sample/`（175,311,528 B / `2beb0adc…`；signed pack `6ecc55b8…` / 527,277,040 B；team `Y9G6H5HXCS` / cert `90d9feb6…`），为重新签名时间戳不同的等价包；QA 脚本使用该样本，A PoC 以其为准。
- 样本仅 `/mnt/data`；A 测试用 pack-only（保留 A 上已有 MHXX ROM/extdata/存档）；含 ROM 变体仅格式/警告/可选演示。

<!-- APPEND -->
## 3. 设备端导入、落盘与加载（ios-ui 实现；权威规则）

> ios-ui 已按本规范 + 契约实现：`GameImportService.swift`、`ImportInbox.swift`、`PortablePackage.swift`、`PortablePackageArchive.swift`、`GamePackInspection.swift`；`AOTPackageLoader` 新增 `.documentsPackage`；`GameLibrary` 合并 catalog + imported packs。本节给出验收所需的权威语义与边界；实现细节以 ios-ui commit/`verification-0.7.0/ios-ui/` 为准。

### 3.1 目录与数据归属

| 路径 | 内容 |
|---|---|
| `Documents/Import Here/` | 用户/PC 放入 `.32a` 的收件箱；启动/前台扫描（不后台）；`failed/` 存失败包与 `.error.txt`；`.staging-<uuid>/` 为导入暂存（失败即清） |
| `Documents/GamePacks/<TID>/` | 导入的签名 pack：`GamePack-<TID>.dylib`（signed）+ `pack.json`（app 规范化元数据）；**只放 pack/元数据** |
| `Documents/Games/<TID>/` | 游戏数据：`GameInfo.json`（pushed 格式）、`cover.png`、`GameRom.<ext>`、`update.cia`、`dlc/<DLC_TID>.cia`；**pack-only 导入不改此目录** |
| `Documents/data/`、`Documents/states/`、`Documents/Cheats/`、`Documents/Diagnostics/`、`Documents/Library/` | 存档/extdata、即时存档、金手指、诊断、库状态；**任何导入/移除/删除路径都不默认删除** |

- 同 TID 时 **Documents pack 覆盖 bundle pack**（`GamePacks/<TID>/` 优先于 `Frameworks/GamePack-<TID>.dylib`）；移除导入 pack 后，若 bundle catalog 有该 TID 则自然回落内置 pack（由移除动作触发，非静默失败回退）。
- 不存 p12/私钥/Apple ID/profile/绝对路径；`pack.json.origin` 只记录相对文件名（原 `.32a` 文件名）与 importedAt。

### 3.2 `pack.json`（app 规范化；最小必需 + 可选 additive）

字段（camelCase）：`schemaVersion`(=1)、`titleID`、`displayName?`、`aotVersion?`、`pack{file, bytes, sha256, abiVersion}`、`signature`（原样复制 manifest `signature`）、`gameInfoSha256`、`rom?`（含 ROM 时 `{file,bytes,sha256}`）、`update?`（manifest.update 对象）、`dlc?`（manifest.dlc 数组）、`origin{fileName, importedAt}`。

- 最小必需：`schemaVersion(=1)`、`titleID`、`pack{file,bytes,sha256,abiVersion}`、`signature`、`gameInfoSha256`、`origin{fileName,importedAt}`；可选字段为 additive。
- `pack.file` 为 pack 目录内文件名（`GamePack-<TID>.dylib`）；`pack.bytes/sha256` = signed dylib；`gameInfoSha256` = `.32a` 内 builder 格式 GameInfo 字节 sha256（原始包内字节，不是 app 重写后的 pushed GameInfo）。
- `pack.json` 不含绝对路径、Apple ID、p12/私钥、profile；`origin.fileName` 仅为文件名（可由 UI 展示）。
- `schemaVersion=1` 为 pack.json 自身格式版本（与 `.32a` manifest `schemaVersion=3` 不同）。

### 3.3 入口与状态机

- 入口：`Documents/Import Here/*.32a`（启动/前台扫描；一次一个，按名称排序，队列提示）与 Files “用 3ds2apple 打开”（`Inbox/*.32a` 先拷入 `Import Here/` 再走同一流程）。
- 状态：`idle → discovered → validating(staging: 解包+全部校验) → confirm(如需要：同 TID 替换/仅 pack 更新/含 ROM 替换确认/新标题) → installing(原子) → imported | failed(错误 + 清理 staging；旧库/旧数据不变；源包移 failed/) | cancelled(零改动)`；运行中替换/删除另受 `in-use` 守卫。
- 成功：删除源 `.32a`（避免重复导入；原件由 PC/用户保留）；失败：移到 `Documents/Import Here/failed/<name>` 并写 `<name>.error.txt`（错误 token + 简短原因；不循环重试）。
- 幂等：同包（signed sha256+size）已导入 → 不重复确认/写入，显示已导入并清源；`failed/` 不再扫描。
- 确认前零写入：staging 在 `Import Here/.staging-<uuid>/`，失败/取消即删；不产生 `GamePacks/`/`Games/` 新目录、不删旧包。

### 3.4 ZIP 安全（设备端；契约 §12.3）

- 仅 ZIP32（拒 ZIP64/加密 entry）；只允许 stored/deflate；CRC 校验；拒 `..`、绝对路径、反斜杠、空组件、重复/大小写冲突名、符号链接、`__MACOSX`、未知 entry、目录 entry 异常、压缩比/解压上限异常。
- 允许 entry 白名单：`manifest.json`（必须第一个）、`GamePack-<TID>.dylib`、`GameInfo.json`、`cover.png`、`GameRom.<ext>`、`update.cia`、`dlc/<DLC_TID>.cia`。
- 大小上限：pack ≤600MB、ROM ≤4GB、cover ≤8MB、manifest ≤1MB、总 ≤ ZIP32/可用空间；解压先检查再写；目标路径必须在 staging 根内（`standardizedFileURL` + 前缀校验）。

### 3.5 校验顺序与规则

建议/实现等价顺序（全部必须覆盖；任一失败即拒收，不静默降级）：

1. 解包安全与 entry 白名单（§3.4）；manifest 必须首 entry 且 ≤1MB。
2. manifest：`format=3ds2apple-build`、`schemaVersion==3`、`signature` 存在且形状合法（format/kind/teamId/cert sha256/serial/unsignedBytes>0/unsignedSha256）；titleID 16 hex 规范化；`pack.file==GamePack-<TID>.dylib`、`pack.bytes/sha256` 格式；`gameInfoSha256` 格式；`rom/update/dlc` 形状；`pack.format==gamepack-macho`。
3. 旧格式：`schemaVersion` 1/2 → `unsupported-schema`（提示 0.7.0 签名包）；>3 → 同样拒绝；设备端不接受 v1/v2。
4. **app team 获取**（§4）；取不到 → `untrusted-signature`（`app-team-unavailable`），fail-closed。
5. 快速门：`signature.teamId == appTeam`（否则 `other-team`）；`signature.kind == apple-development`（否则 `adhoc`/拒绝）；`format` 固定（否则 `bad-manifest`/`untrusted-signature`）。
6. 解出 pack 字节：size/bytes 与 `pack.bytes` 一致、sha256 与 `pack.sha256` 一致（`hash-mismatch`）；`pack.format` 与 Mach-O 检查一致。
7. **Mach-O**：thin 64-bit LE、`CPU_TYPE_ARM64`、`filetype==MH_DYLIB(6)`、必须有 `LC_CODE_SIGNATURE` 且在文件范围内；拒 fat/32-bit/EXECUTE/其他 arch；`LC_LOAD_DYLIB` 只允许空或系统库（`/usr/lib/`、`/System/Library/`；如存在且非系统 → `unsupported-binary`）；`LC_ID_DYLIB` 不强制。
8. **Tier-1 CMS/证书/team**（§5）：解析 `LC_CODE_SIGNATURE → CS_SuperBlob`（`0xfade0cc0`）；slot `0` CodeDirectory（`0xfade0c02`）与 slot `0x10000` CMS（`0xfade0b01`）；无 CMS：只有 CodeDirectory → `adhoc`，两者皆无 → `unsigned`；解析 CMS SignedData `certificates [0]`，遍历所有证书完整 DER sha256，匹配 `signature.certificateSha256`；匹配证书 subject OU 必须含 appTeam；CodeDirectory teamID（version ≥0x20200 存在时）必须等于 appTeam 与 manifest team。
   - 分类：(a) CMS 可解析但证书 hash 不匹配 / OU 不符 / CodeDirectory team 不符 → **拒收**（`certificate-mismatch` / `other-team`）；(b) 解析器无法解析合法样本 → 不得因解析器局限放行；若 Tier-1 不可用则按 Lead 裁决退 Tier-2 并记录残余风险 OBS（本样本 Tier-1 可解析；ios-ui 纯 DER 解析已在真实样本结构上验证）。
9. 一致性：`GameInfo.json` 字节 sha256 == `gameInfoSha256`；GameInfo schema 1、titleID 一致、`pack.bytes/sha256` == manifest.pack（signed）；GameInfo 字段合法性；`rom`（若 included）：entry `GameRom.<ext>` 存在、bytes/sha256 匹配、文件名合法；`update`：`update.cia` 存在、bytes/sha256 匹配、`aotPackSha256==pack.sha256`、titleID=`0004000E`+base low32、版本/内容检查；`dlc[]`：排序/唯一/1..64、entry 存在、bytes/sha256、`0004008C`+base low32；`cover.png`（若有）：`coverSha256` 匹配（若有）/大小限制；未知/多余 entry 拒收。
10. 额外数据规则见 §3.6–3.7；全部通过后才写盘。

### 3.6 库合并、loader 与运行期失效

- **库合并（Lead ③）**：`GameLibrary`/`InstalledGame`/`AOTPackageLoader` 合并 **bundle catalog + `Documents/GamePacks/<TID>/pack.json`（+ `Documents/Games/<TID>/GameInfo.json`/cover）**；新 TID（不在 catalog）也必须出现在库中并可显示/启动；显示名/封面/大小取 GameInfo/cover（无 cover 用默认图）；同 TID 时 Documents pack 覆盖 bundle pack。
- **loader**：`AOTPackageLoader` 新增 `.documentsPackage(titleID)`：读 `GamePacks/<TID>/{pack.json, GamePack-<TID>.dylib}`；`availability` 检查文件存在、大小/hash、ABI/签名元数据；`resolve` 用绝对路径 `dlopen(path, RTLD_NOW|RTLD_LOCAL)`（**不要**用 bundle 相对路径）；校验 `zk_gamepack_title_id==TID`、`zk_gamepack_abi_version==1`、registration hook；失败映射 `.packageInvalid`（不缓存、`dlclose`）；成功后缓存句柄。
- **不静默回退（Lead ②）**：导入校验失败 → 拒收、staging 清理、旧库/旧数据不变；已导入 pack 运行期失效（dylib 被移走/损坏、team 变化、证书撤销导致 dlopen 失败）→ 该标题显示显式错误状态（`packageInvalid`，提示重新导出/移除），**不自动回退 bundle pack**；提供“移除导入的 GamePack”：**只删 `Documents/GamePacks/<TID>/`**，保留 `Games/<TID>/` 数据/存档/Cheats/Diag；移除后若 catalog/bundle 有同 TID，自然回落内置 pack（由用户动作触发）。imported-only 标题移除后库条目不再显示（`Games/<TID>` 数据保留，重导入可恢复）。
- **运行中守卫**：游戏运行/该 pack 已加载时禁止替换/删除（`in-use`，提示先退出游戏/重启 app）；不得卸载运行中 dylib 或改其数据。
- 日志：`pcfree:` 前缀记录 titleID、signed sha256 前 12 位、team、结果/token；**不打印证书 subject/邮箱/UID、Apple ID、绝对路径、私钥**。

### 3.7 替换、含 ROM、仅 update-DLC

- 已有同 TID：
  - **pack-only（`rom.included=false`）**：只更新 `GamePacks/<TID>/`；**永不改 `Documents/Games/<TID>/`**（即使包含 update/DLC；初版 pack-only 的 update/DLC 不安装，日志注明）；A 样本为 pack-only MHXX，保留 A 既有 ROM/extdata/存档。
  - **含 ROM**：导入前必须显式确认「替换游戏数据（保留存档/Cheats/Diag）」；拒绝确认 → 整单取消、零写入；确认后先备份旧数据→写新→成功清理，失败回滚；`data/states/Cheats/Diagnostics/Library` 不动。
  - **仅 update/DLC（无 ROM）**：初版可选/后续；若实现，缺失则写、已有按同一确认规则；未实现记 UNTESTED 并文档注明。
- 新标题（无现有 `Games/<TID>/`）：pack-only → 导入 pack 成功但启动需已有游戏数据；库/启动按 `missing-rom` 提示（或允许导入 pack 但启动报缺数据，按 ios-ui 实现）；含 ROM → 写 `Games/<TID>/`。
- 删除：`移除导入的 GamePack` 只删 `GamePacks/<TID>/`；`删除游戏数据` 需确认，仅删 `Games/<TID>/` + 库条目；**任何路径不默认删 `data/states/Cheats/Diagnostics/Library`**。

### 3.8 错误 token / 文案（以 ios-ui 实现为准）

`pcfree:` 日志/QA 匹配 token（`GameImportError.token`）：`invalid-archive`、`unsafe-archive`、`bad-manifest`、`unsupported-schema`、`missing-entry`、`hash-mismatch`、`title-mismatch`、`abi-mismatch`、`unsupported-binary`、`untrusted-signature`（细分 `unsigned`/`adhoc`/`other-team`/`certificate-mismatch`/`certificate-missing`/`invalid-cms`/`app-team-unavailable`；token 映射：`other-team`→`other-team`，`adHoc`→`adhoc`，其余→`untrusted-signature`）、`missing-rom`、`no-space`、`io-error`、`in-use`、`cancelled`。UI 显示 `.32a` 相对文件名，不显示绝对路径/凭据。

<!-- APPEND -->
## 4. App Team 身份来源（禁止硬编码）

- **禁止**在 app 产品代码/配置中硬编码 `Y9G6H5HXCS`（只允许出现在测试夹具/证据/报告中）。
- 运行时按以下顺序获取 app 自身 team（每步校验 `[A-Z0-9]{10}`）：
  1. `SecTaskCreateFromSelf(nil)` → `SecTaskCopyValueForEntitlement(task, "application-identifier" as CFString, nil)` 得到 `<TEAM>.<bundle id>`，取第一个 `.` 前前缀。若 iOS 公开 SDK 不允许编译/链接该符号（VM 验证；`SecTask*` 在 iOS 上可能不可用/私有），则跳过此路径（不要为它引入私有 API 风险或硬编码 fallback）。
  2. 解析 `Bundle.main/embedded.mobileprovision`：读取 ≤4MB，定位 `<?xml` 到 `</plist>` 之间 XML plist（CMS 包裹的 plist），`PropertyListSerialization` 读 `TeamIdentifier[0]`；若 plist 解析失败可退回 ASCII 扫描 `TeamIdentifier` 后第一个 `<string>TEAM</string>`。
  3. 两者皆取不到 → **fail-closed**：`GameImportError.untrustedSignature(.appTeamUnavailable)`（token `untrusted-signature`），拒绝导入/pack 加载；不得继续用 manifest team 当 app team。
- 可选加强（不替代上面）：读自身主可执行文件 `LC_CODE_SIGNATURE` → CodeDirectory（version ≥0x20200）`teamOffset` 得自身 team ID 并与上面结果交叉校验；实测样本 CodeDirectory team=`Y9G6H5HXCS`。
- 缓存：可在 app 启动时解析一次存内存；不写 prefs/Documents（避免 team 变化后陈旧）。刷新 app profile 后若 team 改变，旧 `.32a` 应显式拒收（`other-team`），提示重新导出。
- 参考实现见 `cms-macho-reference.swift`（`AppTeamIdentity`；与 ios-ui `GamePackInspection.swift` 等价）。

## 5. Tier-1 签名校验参考（Mach-O → LC_CODE_SIGNATURE → CMS → 叶证书/OU/team）

### 5.1 判定与分级（Lead 18:00 裁决）

- **Tier-1（已实现，默认启用）**：app 解析 dylib 实际 `LC_CODE_SIGNATURE` 的 CMS，提取证书集合；a) 某张证书**完整 DER** sha256 == manifest `signature.certificateSha256`；b) 该证书 subject OU 含 app team（并与 manifest `teamId` 一致）；c) CodeDirectory teamID（存在时）== app team；d) manifest `teamId`/`kind` 合法且 == app team。全部满足才进入安装/`dlopen`。
- **Tier-1 失败分类**：
  - CMS/证书可解析但 hash/OU/CodeDirectory team 不匹配 → **拒收**（`certificate-mismatch` / `other-team` / `untrusted-signature`），不降级。
  - 解析器/API 不可用或合法样本无法解析 → 不能静默放行；按 Lead 裁决退 **Tier-2**（manifest team==app team + pack hash/bytes + Mach-O/LC_CODE_SIGNATURE 存在/结构 + 依赖 amfid/dyld 平台门），并在 README/契约写清残余风险 OBS。**本样本 Tier-1 解析已验证可行，ios-ui 已实现纯 Swift DER 解析，无需降级。**
- **Tier-2 残余风险（若启用时的标准措辞）**：导入校验不认证证书；manifest 的 `teamId`/`certificateSha256` 是未认证字段，可被伪造。真正的执行门是 iOS 平台（amfid/dyld）在 `dlopen` 时强制：unsigned/ad-hoc/异 team 签名 dylib 无法加载；误导入伪造 manifest 的包只会导致启动失败（`.packageInvalid`），**不会执行未签名/异 team 代码**。QA 需用“manifest team 合法但 dylib 未签/ad-hoc”负向用例证明平台门生效。
- **平台门不替代 Tier-1**：两者叠加——Tier-1 尽早清晰拒收，`dlopen` 由系统兜底；Tier-1 失败不得放行。

### 5.2 已验证的解析路径（不依赖 Security/CMSDecoder 等平台 API）

1. **Mach-O**（只读 header + load commands，不映射整个 527MB）：
   - magic（LE u32）`0xFEEDFACF`；`0xCAFEBABE`/`0xBEBAFECA` fat 拒绝；`0xFEEDFACE`/`0xCEFAEDFE` 32-bit 拒绝。
   - `cputype`(offset 4)==`0x0100000C`；`filetype`(offset 12)==`6`；`ncmds`(16) 1..4096；`sizeofcmds`(20) ≤4MB 且 32+sizeofcmds ≤ filesize。
   - load commands 从 offset 32 顺序扫描 `ncmds` 个；每个 `cmd`(LE u32)、`cmdsize`(LE u32) 校验 `cmdsize>=8`、`position+cmdsize<=sizeofcmds`。
   - `LC_CODE_SIGNATURE`=0x1D：`dataoff`(8)、`datasize`(12)；校验 `dataoff>=32`、`datasize>=16`、`datasize<=32MB`、`dataoff+datasize<=filesize`；仅允许一个。
   - `LC_LOAD_DYLIB`(0xC)、`LC_LOAD_WEAK_DYLIB`(0x80000018)、`LC_REEXPORT_DYLIB`(0x8000001F)、`LC_LOAD_UPWARD_DYLIB`(0x80000023)、`LC_LAZY_LOAD_DYLIB`(0x20)：取 name offset(8)，校验在 command 内、非空、以 `/usr/lib/` 或 `/System/Library/` 开头（MHXX signed 样本无此类 command）。
2. **CS_SuperBlob**（读 `dataoff` 起 `datasize`，最大 32MB；本样本 4,096,000 B）：
   - 头部 big-endian：`magic`(0)==`0xFADE0CC0`、`length`(4) ≤ datasize、`count`(8) ≤64、`12+count*8 <= length`。
   - index：`type`(BE u32)、`offset`(BE u32)，相对 superblob 起点；`offset>=12`、`offset+8<=length`；blob 头 `magic`(BE)、`length`(BE)，`length>=8`、`offset+length<=length`。
   - slot 0（CodeDirectory）：`magic==0xFADE0C02`、`length>=44`；`version`(BE u32 @+8)；version ≥ `0x20200` 且 `length>=52` 时 `teamOffset`(BE u32 @+48)，若 >0 则从 +teamOffset 读 NUL 结尾字符串（本样本 `Y9G6H5HXCS`）；identifier @+20 类似。
   - slot `0x10000`（CMS）：`magic==0xFADE0B01`；CMS = `blob[8..<blobLength]`（本样本 `4767` B blob → `4759` B CMS；**不是**整个 datasize）。
   - 无 `0x10000`：有 CodeDirectory → ad-hoc；都没有 → unsigned。
3. **CMS SignedData**（DER，仅 definite length、单字节 tag；本样本 4759 B）：
   - `ContentInfo ::= SEQUENCE { OID id-signedData(1.2.840.113549.1.7.2), [0] EXPLICIT SignedData }`；OID 内容字节 `2A 86 48 86 F7 0D 01 07 02`。
   - `[0]` 内是 `SignedData SEQUENCE`；子项：version INTEGER、digestAlgorithms SET、encapContentInfo SEQUENCE、可选 `[0]` certificates（tag `0xA0`）、可选 `[1]` crls（`0xA1`）、signerInfos SET。
   - `certificates [0]` 的每个子项是完整 X.509 Certificate TLV（tag `0x30`）；**DER 必须包含 tag+length+content 全部字节**（本样本叶 `30 82 05 b2 …` 共 1462 B）。遍历所有证书，对完整 DER 算 SHA-256，与 manifest `certificateSha256` 比较；**不能假设第一张是叶**（本样本顺序：WWDR、Root、叶）。
   - 若命中的证书 subject 解析失败/无 OU：按 ios-ui 当前实现容忍（hash 已匹配）；更严格可选：要求 OU 必须含 team。Apple 开发证书均带 OU=team（样本 `Y9G6H5HXCS`）。
   - 证书 subject OU 提取：`Certificate → tbsCertificate(SEQUENCE) → 跳过可选 [0] version；子项第 5 个（index+4：serial、signature、issuer、validity、subject）为 subject Name(SEQUENCE)`；遍历 RDN SET(`0x31`) → AttributeTypeAndValue SEQUENCE → OID `55 04 0B`（2.5.4.11）→ 值字符串（UTF8String `0x0C`/PrintableString `0x13`/IA5String `0x16`/TeletexString `0x14`/BMPString `0x1E`）。
   - 可选：用 `SecCertificateCreateWithData` + `SecCertificateCopyValues(cert, [kSecOIDOrganizationalUnitName], nil)` 取 OU（Security 公开 API；若 VM 编译可用则更省事）；`SecCertificateCopyData` 可回读 DER 校验 hash。但纯 DER 解析已被本样本验证，无平台 API 依赖。
4. 参考 Swift 骨架见同目录 `cms-macho-reference.swift`（`AppTeamIdentity`、`codeSignatureRange`、`extractCMS`、`cmsCertificates`、`subjectOUs`；与 ios-ui `GamePackInspection.swift` 等价，已按样本偏移核对）。

### 5.3 测试/验收建议（ios-ui/QA）

- 单元测试（VM/模拟器或 host Swift，若可用）：对 `GamePack-signed.dylib` 跑 `inspect`，断言 `fileSize=527277040`、`codeSignatureOffset=523181040`、`codeSignatureSize=4096000`、`cmsPresent=true`、`certificateSHA256s` 含 `90d9feb6…`、匹配证书 OU 含 `Y9G6H5HXCS`、`codeDirectoryTeamID=Y9G6H5HXCS`、`loadDylibs=[]`。
- 负向夹具：unsigned（无 `LC_CODE_SIGNATURE`）、ad-hoc（有 CodeDirectory 无 CMS slot）、cert hash 篡改（manifest 改 1 位）、manifest team 改异 team、CodeDirectory team 改异 team（若可合成）、非 arm64/fat、`LC_LOAD_DYLIB=/tmp/evil.dylib`；断言对应错误 token 且不进入安装。
- VM 验证（ios-ui）：在 macOS VM/Xcode 编译 Swift 解析器并对样本跑测试；如 app 侧 `SecTask*` 编译失败，改用 embedded.mobileprovision 路径并在 README 说明。

## 6. A PoC 矩阵与执行步骤（A-only；B 不测）

### 6.1 前置条件/顺序

1. 18:10 CST 用户解锁 A；**QA 先补 0.6.7 剩余项**（Reset→edit-reg→diag→final），不打断。
2. 0.7.0 round（launcher/ios-ui 构建、签名、安装；含 PC-free 代码）装 A；确认已解锁、DVT/WDA 恢复（否则 QA/launcher 协助用可用通道；gpu 不擅自重启设备）。
3. 记录安装时间/commit/signed sha；确认 A 上已有 MHXX 数据（`Documents/Games/0004000000197100` 4 文件 2.39GB、extdata `da9b84c1…` 等）与 prefs 基线（QA 负责快照）。
4. gpu 用 QA/launcher 约定样本（launcher 样本 `2beb0adc…` 或 gpu 样本 `bfc60f4b…`；两者均 pack-only schema v3；**同一轮只用一份，记录实际使用 sha**）。

### 6.2 矩阵（结果位：待 18:10 后回填；当前均 TBD）

| # | 用例 | 输入/操作 | 期望 | 实际（TBD） |
|---|---|---|---|---|
| 1 | 同 team valid 导入 | `Documents/Import Here/<sample>.32a` → 启动/前台扫描 → 确认导入 | 校验通过；`GamePacks/0004000000197100/{GamePack-…dylib,pack.json}` 落盘；源 `.32a` 删除；`pcfree: imported`；库显示 MHXX（Documents 覆盖 bundle）；`Games/0004000000197100` 4 文件未变 | TBD |
| 2 | 同 team valid dlopen/启动 | 启动 MHXX（导入 pack） | `AOTPackageLoader` `.documentsPackage` dlopen 成功；标题/ABI/registration 通过；进入游戏（标题/菜单/画面；截图/日志）；无 crash | TBD |
| 3 | 换路径/重启 app 后加载 | 杀 app 重开 → 启动 MHXX（及/或重启 A 后） | 仍从 Documents pack 加载成功；不依赖首次导入会话 | TBD |
| 4 | unsigned dylib（manifest team 合法） | QA `unsigned_dylib` 夹具（manifest 一致：pack/gameInfo 哈希匹配 unsigned `12b9787f…`；team/cert 字段合法） | 拒绝 `untrusted-signature`（`unsigned`）；错误卡/文案；无 `GamePacks/` 新目录、旧 MHXX 未变；源包移 `failed/` + `.error.txt`；不执行/不崩 | TBD |
| 5 | ad-hoc dylib（manifest team 合法） | ad-hoc 夹具（若可得；`Codesign -s -`/ldid/合成 CodeDirectory 无 CMS） | 拒绝 `adhoc`/`untrusted-signature`；不 dlopen/不崩；数据不变；失败包入 `failed/` | TBD（夹具可得性待定） |
| 6 | wrong-team（manifest 注入） | 改 manifest `signature.teamId` 为 `ZZZZZZZZZZ` 后重算/保持结构（或 `wrong_team_manifest` 夹具） | 拒绝 `other-team`；不落盘；数据不变；失败包 `failed/` | TBD |
| 7 | 证书 hash 不符（Tier-1） | manifest `certificateSha256` 改 1 位（`wrong_cert`） | 若 manifest/包哈希链一致则 Tier-1 拒 `untrusted-signature`/`certificate-mismatch`；不导入 | TBD |
| 8 | bad hash | `bad_hash` 夹具（pack 或 GameInfo 或 update 哈希/字节不符） | `hash-mismatch`；数据不变；失败包 `failed/` | TBD |
| 9 | zip-slip/未知 entry/符号链接/重复名 | `zip_slip`/`unknown_entry`/`symlink_entry` 等夹具 | `unsafe-archive`/`invalid-archive`；无越界文件；数据不变 | TBD |
| 10 | 旧 v1/v2 `.32a` | `legacy_v2` 夹具（builder 无签名导出） | `unsupported-schema`；提示需 0.7.0 签名包；不导入 | TBD |
| 11 | 缺文件/坏 manifest/非 arm64/坏 ZIP/wrong ABI | 对应夹具 | 对应 token；不导入；不崩 | TBD |
| 12 | 替换/移除/运行中守卫 | 重导同包/同 TID；运行中尝试替换/删除；`移除导入的 GamePack` | 同包幂等；运行中 `in-use` 拒绝；移除只删 `GamePacks/TID`、保 `Games/TID` 数据/存档/Cheats/Diag；bundle 回落 | QA 脚本覆盖 |
| 13 | 新标题入库（不在 catalog） | 需另一 TID 的合法 pack（见 §6.4 说明）或模拟器夹具 | 库显示/启动新标题；Documents 覆盖 bundle | TBD（A 上 MHXX 已在 catalog；见 §6.4） |
| 14 | B 设备 | — | 不测（已归还）；报告标 UNTESTED；引用 iBuilder 先例 | 不测 |
| 15 | 实际异 team 签名 dylib | 需第二 Apple 证书/team（不可得） | — | UNTESTED（机制：manifest team 校验 + Tier-1 OU + dyld/amfid；误导入仅启动失败非代码执行） |

### 6.3 证据与命令（gpu 执行时补充具体时间/命令/输出）

- 证据目录：`/mnt/data/3ds2apple/verification-0.7.0/gpu/poc/`（AFC 文件清单/大小/sha、`pcfree:` 日志摘录、截图（含游戏画面仅 `/mnt/data`）、失败包 `failed/` 列表、`GamePacks/`/`Games/` 前后清单、prefs/extdata 哈希前后）；报告 `verification-0.7.0/gpu/dlopen-poc-a.md`。
- AFC 推包示例（pymobiledevice3 环境 `PYMOBILEDEVICE3="/home/kratos/pmd3/bin/python -m pymobiledevice3"`）：`$PYMOBILEDEVICE3 afc push <sample>.32a "/Documents/Import Here/<sample>.32a"`（具体设备/UDID 从环境读取，**不写入证据/报告**）；读取用 `afc pull`/`ls`。
- 日志：QA WDA/脚本或 `idevicesyslog`/`pymobiledevice3 syslog` 过滤 `3ds2apple.*pcfree`；关键 token：`pcfree: imported`、`pcfree: pack signature verified`、`pcfree: dlopen ok`/`packageInvalid`、`pcfree: failed ... token=...`。
- 负向夹具由 QA 生成（`verification-0.7.0/qa/fixtures/`）；gpu 可补 unsigned/ad-hoc/wrong-team manifest 夹具与说明；实际异 team/ad-hoc 签名依赖第二证书，若不可得如实 UNTESTED。
- 导入前/后断言：`GamePacks/<TID>` 不存在→存在；`Games/<TID>` MHXX 4 文件 sizes/sha 不变；staging 无残留；失败源在 `Import Here/failed/` + `.error.txt`；原 app/其它游戏可启动。

### 6.4 新标题入库的 A 覆盖说明（重要）

- A 上 0.6.7 diag#2 是 **MHXX 单游戏壳**，`GameCatalog.json` 已含 `0004000000197100`；因此用 MHXX `.32a` 在 A 上验证的是「**同 TID Documents pack 覆盖 bundle pack**」+ dlopen，**不能覆盖“新 TID 不在 catalog”路径**。
- 新标题路径需：另一真实 TID 的合法 arm64 GamePack（当前产物仅 MHXX，未发现其它 GamePack）+ signed `.32a`，或 iOS Simulator/单元测试用合成 `GamePacks/<TID>/pack.json`+fixture 验证 `GameLibrary` 合并/显示/启动选择（不要求 dlopen 真游戏）；由 ios-ui/QA 评估可行方式；A 上若不可得，报告如实写 **new-title on-device = UNTESTED / simulator fixture = PASS**，不写全矩阵 PASS。
- 若 0.7.0 round 使用多游戏 catalog 壳（builder `catalog` 生成）则可把 MHXX 从 catalog 移出后测新 TID 发现；由 launcher/QA 决定；gpu 不单方面改 round。

## 7. 边界、未测项与残余风险（OBS）

- **A-only**：B（iOS 27.3）已归还、本轮不测；A 通过视为回归；B 结论引用 iBuilder 先例标 UNTESTED。
- **未测/残余风险清单**（报告/契约同步；ios-controls 复核）：
  1. 实际异 team 签名 dylib 无法构造（无第二证书）→ UNTESTED；机制=Tier-1 OU/team + manifest team + dyld/amfid 平台门；误导入仅启动失败、非代码执行。
  2. ad-hoc dylib 夹具：若能合成 CodeDirectory-only 签名则测；否则用 unsigned + manifest team 合法证明平台/结构门并标 ad-hoc UNTESTED。
  3. 同 team 换新证书后旧签 dylib 是否仍可加载：未测；0.7.0 初版要求 `.32a` team == app 当前 team，证书撤销/team 变更 → 运行期 `packageInvalid` + 移除导入 pack，不静默回退。
  4. 证书有效期 vs profile：dylib 不嵌 profile；7092 证书 2027-12-29、profile 2027-01-05；profile 过期刷新 app；证书撤销旧 dylib 失效。
  5. ZIP32 <4GiB：大 ROM（>4GiB/近 4GiB）初版不支持；超限明确报错；`.img`/ZIP64 后续。
  6. 含 ROM 变体/仅 update-DLC 写入：格式支持、UX/确认/回滚按契约；A 样本 pack-only；含 ROM 实际替换路径 QA 可选/未做记 UNTESTED。
  7. Tier-1 证书链信任（WWDR/Root/吊销/过期）不在 app 内做 OCSP/Trust 评估；由 amfid/dyld 在 dlopen 时强制（Tier-1 做 DER hash + OU + CodeDirectory team + manifest team；平台门兜底）。
  8. 重导出/重签：CMS 时间戳使 signed sha 每次不同；同包重签后需重新导出 manifest；desktop `builds import` 后重导出 source package 为 signed 字节（unsigned provenance 仅保留在原始导出 package）——见 §2.3；ios-controls 已复核 CLEAR。
  9. `packages/<TID>/GamePack.dylib` 语义：**导出源 package 保持 unsigned**；**`builds import` 解包 v3 落 signed 字节**（`GameInfo.json` 规范化 signed）——README/spec 已统一（ios-controls 17:47 询问）。
  10. 新标题入库 A 覆盖限制（§6.4）；模拟器 fixture 由 ios-ui/QA 提供证据。

## 8. 交付物/证据清单与变更记录

- **代码**：`builder/pack` v3：main `6f3774d`（原 commit `77cb74e`）；`builder/README.md` 已含 v3 说明。
- **本目录（`verification-0.7.0/gpu/`，git 跟踪）**：`pc-free-spec-v1.md`（本文件）、`cms-macho-reference.swift`（参考骨架）、`README.md`（结果/证据索引/A PoC 结果，待 A 后补）、`dlopen-poc-a.md`（A 结果，待补）。
- **样本/证据（不入 git）**：`/mnt/data/3ds2apple/verification-0.7.0/gpu/samples/`（3 文件 + `sample.json`）；`/mnt/data/3ds2apple/verification-0.7.0/gpu/poc/`（A 证据，待补）；host 临时 `/mnt/data/tmp/gpu-070-pcfree/`（完成后清理）。
- **复现命令**：
  - builder 测试：`cd builder && CARGO_TARGET_DIR=/home/kratos/project/3ds2apple/builder/target cargo test -p builder-pack`（或 worktree）。
  - 样本导出：`3ds2apple-pack --out <out> builds export --title-id 0004000000197100 --signed-pack GamePack-signed.dylib --signature-team Y9G6H5HXCS --signature-cert-sha256 90d9feb6… --signature-cert-serial 0592F58D… --app-version 0.7.0 --launcher-version 0.7.0-gpu-poc --json`（源 package 先 `packages record --pack GamePack-unsigned.dylib --display-name ...`）。
  - 样本 import/verify：`3ds2apple-pack --out <fresh> builds import --replace <sample>.32a --json`；`packages verify --json`。
- **变更记录**：2026-12-29 17:48 v1 初稿；17:35 真实样本/结构实测回填；17:40 对齐 ios-ui 实现（Tier-1 纯 DER、错误 token、pack.json 字段、`GamePacks/` 布局）与 ios-controls 复核；A PoC 结果将在 18:10+ 后以新增小节/`dlopen-poc-a.md` 回填，不改已批准字段口径。
