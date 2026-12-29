# gpu — 0.7.0 PC-free（builder v3 + 设备导入/签名校验规范 + A dlopen PoC）

> 状态（2026-12-29 17:45 CST）：**builder v3 已合并 main（`6f3774d`）；规范/样本/CMS 解析实测已完成；A 真机 dlopen PoC 待 18:10 解锁后（结果见 `dlopen-poc-a.md`）**。

## 交付物

| 文件 | 说明 |
|---|---|
| `pc-free-spec-v1.md` | 权威规范：`.32a` schema v3 / `signature` / CLI / 设备端导入校验（ZIP、一致性、team、Tier-1 CMS/Mach-O）/ `GamePacks/<TID>/` + `Games/<TID>/` / 库合并 / A PoC 矩阵 |
| `cms-macho-reference.swift` | App team + Mach-O `LC_CODE_SIGNATURE` + CMS DER 证书/OU 参考骨架（与 ios-ui `GamePackInspection.swift` 等价；已按真实样本偏移核对） |
| `dlopen-poc-a.md` | A 真机 PoC 结果/证据索引（**待 A**；不提前写 PASS） |

样本/证据（**不入 git**，只在 `/mnt/data`）：`/mnt/data/3ds2apple/verification-0.7.0/gpu/samples/`（`.32a`、signed/unsigned dylib、`sample.json`）；A 证据将放 `/mnt/data/3ds2apple/verification-0.7.0/gpu/poc/`。

## builder/pack v3（已合并）

- commit：`77cb74e` → main `6f3774d`（`builder/pack/src/{builds.rs,main.rs}`、`builder/README.md`）。
- release binary：`/home/kratos/project/3ds2apple/builder/target/release/3ds2apple-pack`（2,115,832 B / sha256 `c592d9d90cd000af9420a4c18d7ffee962c28c6747935a30f83971d95d5391d9`）。
- CLI：`builds export --title-id <TID> --signed-pack <signed.dylib> --signature-team <TEAM> --signature-cert-sha256 <HEX> [--signature-cert-serial <HEX>] [--signature-kind apple-development]`（恰好 1 个显式 title；`--all` 报错）。
- 测试：`cargo test -p builder-pack` → lib **111** + main **3** + CLI **16** 全 PASS（新增 5 个 v3 测试：signed export/import round-trip；拒 unsigned/wrong-arch/无 codesig；v3 signature rules/JSON；tamper signature 拒；update 绑定 signed）。`git diff --check` OK。
- 行为：源 package 保持 unsigned `GamePack.dylib`；`.32a` 内条目 + `pack` + 包内 `GameInfo.pack` = signed；`update.aotPackSha256` = signed `pack.sha256`；`builds import` 解包 v3 把 signed 字节落到 `packages/<TID>/GamePack.dylib` + 规范化 signed `GameInfo.json`；v1/v2 行为不变。

## 真实样本（MHXX pack-only schema v3；不入 git）

目录 `/mnt/data/3ds2apple/verification-0.7.0/gpu/samples/`：

| 文件 | bytes | sha256 |
|---|---|---|
| `0004000000197100-MONSTER HUNTER XX.32a` | 175,311,472 | `bfc60f4bdf1dabaccb56e426a31a74b4925b2a933c81874abe08c709f1c19e87` |
| `GamePack-signed.dylib` | 527,277,040 | `0fbe45607ee49072fea49e3903f3264a528d84f62e9c082d3e89991c14dd123b` |
| `GamePack-unsigned.dylib` | 523,181,032 | `12b9787f54a3277d59f84181c6543d8a5c5ed4d65e5c7023eb24efc2ea7fae62` |

- 验证：ZIP CRC 全过；`builds import --replace` 到独立 root → `packages/0004000000197100/{GamePack.dylib(527,277,040 B/`0fbe4560…`), GameInfo.json(362 B)}`；`packages verify` ok；`builds list` 无错。
- launcher 另有等价样本 `verification-0.7.0/launcher/sample/`（175,311,528 B/`2beb0adc…`；signed pack `6ecc55b8…`）；差异仅 CMS 时间戳；QA 脚本用 launcher 样本，A PoC 以 QA/launcher 约定为准。
- 样本 entries：`manifest.json`(1221 B) / `GamePack-0004000000197100.dylib`(527,277,040 B) / `GameInfo.json`(362 B)；无 ROM/update/DLC。

## 真实样本 CMS/Mach-O 实测（host；供 ios-ui VM 验证对照）

- Mach-O：`0xfeedfacf` thin arm64、filetype 6、ncmds 15；`LC_CODE_SIGNATURE=(523181040, 4096000)`；无 `LC_LOAD_DYLIB`。
- `CS_SuperBlob`：`0xfade0cc0`、length 4,092,836、count 4；slots `0x0`=44、`0x2`=4087689、`0x5`=4087881、`0x10000`=4088069。
- CMS slot：`0xfade0b01`、length 4767 → **CMS DER 4759 B**；`ContentInfo → [0] SignedData → certificates [0]` 共 3 张：WWDR G3（1109 B/`dcf21878…`）、Apple Root（1215 B/`b0b1730e…`）、**叶（1462 B/`90d9feb6…`；serial `0592F58D…`；OU `Y9G6H5HXCS`）**。**叶在第 3 张，不能假设第一张**。
- CodeDirectory：`0xfade0c02`、version `0x20400`、teamOffset 114 → `Y9G6H5HXCS`、identifier `GamePack-0004000000197100`。
- 隐私：叶证书 subject 含个人邮箱/UID/姓名；日志/证据只记录 DER sha256/serial/OU/team。

## A PoC 矩阵（A-only；B 不测；结果待回填）

| # | 用例 | 期望 | 状态 |
|---|---|---|---|
| 1 | 同 team valid 导入（pack-only MHXX；保留 A 数据） | 校验通过、`GamePacks/TID/{dylib,pack.json}`、源删、库显示、`Games/TID` 不变 | TBD |
| 2 | 同 team dlopen/启动 MHXX | `.documentsPackage` dlopen 成功、标题/ABI/registration、进入游戏（截图/日志） | TBD |
| 3 | 重启 app/重启设备后仍加载 | 路径/持久化正常 | TBD |
| 4 | unsigned dylib（manifest team 合法） | 拒 `untrusted-signature`（`unsigned`）；不落盘；失败包 `failed/`；不崩 | TBD |
| 5 | ad-hoc dylib（若可得） | 拒 `adhoc`；不 dlopen | TBD/夹具待定 |
| 6 | wrong-team（manifest 注入/异 team 字段） | 拒 `other-team` | TBD |
| 7 | cert hash 不符（Tier-1） | 拒 `certificate-mismatch`/`untrusted-signature` | TBD |
| 8 | bad hash | `hash-mismatch` | TBD |
| 9 | zip-slip/未知 entry/symlink/dup | `unsafe-archive`/`invalid-archive` | TBD |
| 10 | 旧 v1/v2 `.32a` | `unsupported-schema` | TBD |
| 11 | 缺文件/坏 manifest/非 arm64/wrong ABI/坏 ZIP | 对应 token | TBD |
| 12 | 替换/移除/运行中守卫 | 幂等、`in-use`、移除只删 GamePacks、保数据/存档/Cheats/Diag | TBD（QA 脚本覆盖） |
| 13 | 新标题入库（不在 catalog） | 库显示/启动新 TID | 见 spec §6.4：A 上 MHXX 已在单游戏 catalog，需另一 TID pack 或模拟器夹具；否则如实 UNTESTED |
| 14 | B 设备（iOS 27.3） | — | UNTESTED（已归还，本轮不测） |
| 15 | 实际异 team 签名 dylib | — | UNTESTED（无第二证书；机制=Tier-1/team+dyld） |

**门**：若 #2 同 team dlopen 失败 → 立即报 Lead，**不写闭环 PASS**，按 design 报告 §8 fallback 由 Lead 定（E4b/仅数据导入/维持现状）。

## 残余风险 / 未测（OBS，待 A 后定稿）

- 异 team 实际签名 dylib 不可得；误导入仅启动失败（`.packageInvalid`），非代码执行；Tier-1 + dyld/amfid 兜底。
- 同 team 换新证书后旧 dylib 可加载性未测；初版要求 `.32a` team == app 当前 team。
- 证书撤销/过期由平台在 dlopen 时强制；app 不内建 OCSP/Trust 评估。
- ZIP32 <4GiB；含 ROM/仅 update-DLC 写入路径初版仅格式/可选；A 样本 pack-only。
- 新标题入库 A 覆盖限制（spec §6.4）。

## 复现命令

```bash
cd /home/kratos/project/3ds2apple/builder && CARGO_TARGET_DIR=/home/kratos/project/3ds2apple/builder/target cargo test -p builder-pack
# 样本往返（独立 root）
BIN=/home/kratos/project/3ds2apple/builder/target/release/3ds2apple-pack
$BIN --out /mnt/data/tmp/pub-import builds import --replace "/mnt/data/3ds2apple/verification-0.7.0/gpu/samples/0004000000197100-MONSTER HUNTER XX.32a" --json
$BIN --out /mnt/data/tmp/pub-import packages verify --json
```
