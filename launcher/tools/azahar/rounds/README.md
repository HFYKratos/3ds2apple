# Azahar round expect specs（0.6.7 只修不发布 + 0.6.6 已发布）

`rounds/<round>.json` 是 `verify_uds_ipa.py` 与 `azahar-round.sh build --expect` 的输入。

## 当前方案（2026-12-28 更新：0.6.7 只修不发布 + 0.6.6 已发布；0.6.5/0.6.4/0.6.3 本地已清理，历史见 GitHub Releases/tags）

- **`<NNNN>` = 当前 patch group 号（4 位）**：与 `ios/zakuro-ios/patches/<NNNN>-*.patch`、`GROUPS.md` row NNNN、`T1_<NNNN>` 一一对应；round 号 = group 号；变体在 round 上加 `-<variant>` 后缀（完整 label 命名 task/evidence/IPA）。
- **当前 15 个 group**：`0001–0009` 原样 + `0010-uds-protocol` + `0011-uds-auth-identity-services` + `0012-azahar-localplay` + `0013-hybrid-sidebar-swap` + **`0014-motion-3axis`** + **`0015-cheats`**（0.6.6 新增 2 个；0001–0013 不变）。
- **当前/最新 expect：`0015-067b1.json`（0.6.7 build 1；只修不发布，2026-12-28）**：
  - `base_commit = b571f0aad3aa23dcc1037a80819f6da79d4ba71b`（PRODUCT_BASE = merge `ios-ui-067` + 0.6.7 版本 bump `bb2d166`；仅 4 项 Swift app 修复 + 版本 bump；无 patch/overlay/Cargo/legal 改动）；`version=0.6.7`；`build=1`；`mode=mhxx`；`after_prefix=none`；`total_groups=15`；`require_ref=true`。
  - `patch`/T1/markers 与 `0015-066b1` **相同**：0015-cheats `e11aec4f…` 422 行/24,515 B；0014 `2c43ec91…` 301 行；**T1_15 `d7434d5806284cd35d730c7be8fab51b8e8dd3bb`**（复用 `uds-0015-066-ref`；无新 T1 ref）；markers 32/16/73/1（`pull reply bind=` 4；`eject spectators network_msg=` `>=1`；其余同 0015-066b1）。
  - `ref_rounds = ["0013-063b1"]`；**新 ref（A+B=2 同 profile；suffix 轮）** 位于 `verification-0.6.7/ref-0.6.3-067/`（`build-mhxx-azahar-0013-063b1/*-signed.ipa` = 0.6.3 unsigned 用 **suffix A+B profile `dee544d6…`/UUID `e4a6a3e6…`/exp 2027-01-05 04:13:05Z** + 新证书 `0592`/`identity-0592.pem` 离线重签 → `35da57c5…`/190,513,181 B（首签 `ec572030…` 经 gpu 复核后于回归操作误删并同源重签；CMS 时间非确定；`verify-ref.log` `VERIFY_OK True`）；派生 expect `device_count=2` + `require_*` + `bundle_id`/`application_identifier` suffix + profile 元数据（`a65af613…`/22,221 B；uuid 已恢复为非敏感 UUID 值）；旧 ref expect/旧 `verification-0.6.6/ref-0.6.3/` 只读不动）。`--ref-root /mnt/data/3ds2apple/verification-0.6.7/ref-0.6.3-067`；`azahar-round.sh` 0.6.7 默认即此路径（`--ref-root` > `AZAHAR_REF_ROOT` > 新 ref）；**不用 `--allow-no-ref`、不用旧 A+B ref**。
  - `profile: {"device_count":2,"require_same_devices_as_ref":true,"require_unexpired":true,"require_profile_match":true}`：**`device_count`=实际设备数 N**（2026-12-28 T0 账号 A+B=**2**：**A=`d018f984c9ed`**、**B=`b124230fa827`**；A 12-28 重新注册 exp 2027-01-04；B exp 2026-12-30 06:40:21Z——B 到期掉出则恢复时先 `account devices` 核实际 N 并改 round/ref expect，**不得写死 1/2**）；**A=`d018f984c9ed` 必须在设备集内**（B 允许；第三台需 Lead+gpu 确认）；evidence profile `ExpirationDate > now(UTC)` 否则 FAIL；evidence 与 ref profile 的设备集/到期/`embedded.mobileprovision` 字节需相同（`same_devices_as_ref=True(ref_round=0013)`、`same_profile_bytes=True`）。旧 round 无 `require_unexpired`/`require_profile_match` → 行为不变（仅打印 ref 到期/profile 字节）。
  - 证据（suffix 轮 2026-12-29）：`verification-0.6.7/suffix-067/build-mhxx-azahar-0015-067b1/`（unsigned `8b1fbdab…`/181,558,008 B；signed `0409d4f0…`/190,833,102 B；`VERIFY_OK True`；`manifest.json` bundleId=`com.kratos.3ds2apple.Y9G6H5HXCS`）；安装 `verification-0.6.7/suffix-067/install/`；旧 id 默认目录 `verification-0.6.7/local-play/real-game/uds-trace/build-mhxx-azahar-0015-067b1/` 未生成（T0 旧 id 阻断）。**只修不发布**：不做 shell r3/三资产/WinVM/verify-release/Release/公开物/法律；`0015-066b1.json` 与 `verification-0.6.6/**` 只读。
- **上一轮/已发布 expect：`0015-066b1.json`（0.6.6 build 1；2026-12-23 已发布：tag `v0.6.6` `fb4cfd2a…`→`32b6a51`；Release id `494687146`；只读历史）**：
  - `base_commit = 04c198a57c3c738a5aba2967fa5be2a8b86aff98`（PRODUCT_BASE/round base，含 motion-pad a11y 修复 `3da1ade`）；`version=0.6.6`；`build=1`；`mode=mhxx`；`after_prefix=none`；`total_groups=15`。注：`cdd9bc7…` 是 0.6.6 版本 bump 提交（旧 diag-oldapp 的 base），不是 round base；冻结值 `ROUND_BASE f3e8217…`/`PIN_BASE 64b4c20…` 见 `verification-0.6.6/release-0.6.6/frozen-inputs.txt`。
  - `0015-cheats.patch` `e11aec4f48df5b967fda67bef03ad9acd269dcbfea18fc926fa0c1db6e66dca2` / 422 行 / 24,515 B；**T1_15 `d7434d5806284cd35d730c7be8fab51b8e8dd3bb`**。
  - `0014-motion-3axis.patch` `2c43ec91bb7c84f9ed65d2829653fd5706b8fcac9e2d09af48c44456bf4de3b4` / 301 行 / 15,437 B；T1_14 `78ab3008…`；0001–0013 不变 → T1_9..T1_13 保持 0.6.5 值（`9124469c…`/`ff1a01d5…`/`6c627e31…`/`bab4434b…`/`1913811c…`）。
  - 0.6.6 signed diag 实核：`b6a091f7…`/190,813,922 B（base `04c198a`）；`verify-uds.txt`：`same_devices_as_ref=True(ref_round=0013)`；markers 32/16/73/1。
  - **`ref_rounds` 历史与现状**：0.6.6 构建/验证当时（2026-12-23）实际使用 `ref_rounds=["0013-065b1"]` + `--ref-root /mnt/data/3ds2apple/verification-0.6.5/local-play/real-game/uds-trace`（0.6.5 signed `331b8b71…`/190,681,900 B）。**0.6.5 本地证据/归档已于 2026-12-23 22:18–22:36 清理（历史见 GitHub Release `v0.6.5`/tag），该路径与 0.6.5 ref IPA 现已不存在**。
    - 复验 0.6.6 现值：`--ref-round 0013-063b1 --ref-root /mnt/data/3ds2apple/verification-0.6.6/ref-0.6.3`（0.6.3 signed ref `da271df7…`/190,513,740 B；已实测 `VERIFY_OK True`；`--ref-ipa <signed>` 亦可）。
    - 默认会报 `no reference signed IPA found ... --allow-no-ref`；只加 `--allow-no-ref` 会 `VERIFY_OK False`（仍 FAIL `GamePack/cover` 与 `MoltenVK` 两项跨轮检查），不要当通过。
    - `0015-066b1.json` 作为已发布 round expect **保留历史值不改**；新 round `0015-067b1` 写 `"ref_rounds": ["0013-063b1"]` + `--ref-root /mnt/data/3ds2apple/verification-0.6.7/ref-0.6.3-067`（新 ref 同 profile；当前 T0 阻断未重签 signed；旧 `verification-0.6.6/ref-0.6.3` 仅作 0.6.6 历史复验/基线）。
  - `markers`：new 32 / retained 16 / gone 73 / literals 1（`[uds-trace] pull reply bind=` = 4；0014/0015 无 UDS marker 变化；最终以 signed IPA 实核；差异先报 gpu+Lead）。
- **0.6.5（历史；本地已清理，历史见 GitHub `v0.6.5` id 492325084 / tag `v0.6.5` `a1834847…`→`ac79946`）：`0013-065b1.json`**：base `94a19a03901265a7ca3d8da9986a8229101449d2`；`0007` `ba1f4719…`/4,179 行/190,290 B；T1_13 `1913811c…`；total 13；markers 32/16/73/1；当时 signed diag `331b8b71…`/190,681,900 B（随 0.6.5 清理已删）。expect 只读保留作 provenance；本地已无 0.6.5 证据可复验，T1 durable ref `uds-0013-065-ref` 仍保留。**不覆盖/不改写**。
- **0.6.4（历史；本地 2026-12-22 已清理，GitHub Release `490945164`/tag `v0.6.4` 保留）：`0013-064b1.json`**（只读 expect）：base `b3410935…`；T1_13 `3cee12af…`；当时 signed `af1ba2db…`/190,567,120 B（本地已删）。
- **0.6.3（历史/参考回退）：`0013-063b1.json`**：base `e863beaec70033def817dddca9ff5556668d26f6`；T1_13 `1b8c8718…`；ref IPA `da271df7…`/190,513,740 B 现位于 `verification-0.6.6/ref-0.6.3/`（离线链同目录）。
- **其它 rounds 文件（只读历史/回退）**：`0012.json`、`0012-l4-4.json`、`0013-062b3.json`；`archive/{l4-2,pre-consolidation}/`。旧 0.6.0–0.6.2 本地归档/证据不保留，历史见 GitHub Releases/tags。

## T1 参考树（durable）

- 根：`/mnt/data/3ds2apple/toolchain/mac/t1-refs`（`AZAHAR_T1_REFS_ROOT` 覆盖；`/mnt/data/tmp` 会被清）。
- **`uds-0015-066-ref`**：clean-base + 15 patches → **T1_15 `d7434d5806284cd35d730c7be8fab51b8e8dd3bb`**（0.6.6 当前；2026-12-23 复算 = gpu 一致）。
- 旧 durable T1 refs 保留只读：`uds-0013-065-ref`（T1_13 `1913811c…`）、`uds-0013-064-ref`、`uds-0013-063-ref`、`uds-0012-065-ref`、`uds-0013-063-c1-ref`、`uds-0012-ref`、`uds-0013-062b3-ref` 等（仅 T1 树；旧版本证据/归档已清）。
- 自动匹配：先 `uds-<round>-ref`/`uds-<group>-ref`，再 `uds-<group>-*-ref` 中按期望 T1；`--t1-ref-dir` 显式指定时严格校验。复算/安装见 `verification-0.6.6/build-prep/{compute-t1-boundaries.sh,README.md}` 与 `verification-maintenance/t1-ref/rebuild-t1-ref.sh`。

## 最小字段与说明

```json
{
  "schema": 1, "round": "0015-067b1", "mode": "mhxx", "version": "0.6.7", "build": 1,
  "base_commit": "<PRODUCT_BASE 完整 40 位 SHA>",
  "patch": { "file": "ios/zakuro-ios/patches/0015-cheats.patch", "sha256": "e11aec4f…", "lines": 422, "bytes": 24515, "total_groups": 15, "t1": "d7434d58…" },
  "after_prefix": "none",
  "ref_rounds": ["0013-063b1"],
  "require_ref": true,
  "profile": { "device_count": 1, "require_same_devices_as_ref": true, "require_unexpired": true, "require_profile_match": true },
  "titles": ["0004000000197100"],
  "markers": { "new": 32, "retained": 16, "gone": 73, "literals": 1, "literal_checks": { "pull reply bind=": 4, "eject spectators network_msg=": ">=1" } }
}
```

- `base_commit` 必须写**完整 40 位 SHA**（短 SHA 在 `plan` 能过，但 VM stage `HEAD != BASE` 失败）；`round` 与文件名一致；`version` 与包/资产版本一致（0.6.6 当前；0.6.5/0.6.4/0.6.3 历史）。
- `catalog_sha256`/`source_5game_catalog_sha256` 由 `azahar-round.sh` 构建时写入并覆盖；手写 expect 可省略；`date_utc`/`qa_focus`/`marker_notes`/`comment` 为溯源/说明字段。
- `ref_rounds`：full verify 从 evidence 根/`--ref-root` 找 `build-{mhxx,5game}-azahar-<rnd>/*-signed.ipa` 作参考（profile 设备集/已签 pack 大小）；0.6.6 历史值 `["0013-065b1"]` + 当时 `--ref-root verification-0.6.5/...`（现已删）；**0.6.7 用 `["0013-063b1"]` + `--ref-root /mnt/data/3ds2apple/verification-0.6.7/ref-0.6.3-067`（新 ref 同 profile，A+B、N=实际；当前 T0 阻断未生成 signed）**；0.6.6 复验用旧 `verification-0.6.6/ref-0.6.3`。`--ref-ipa` 可显式给文件；无 ref 且 `require_ref` 默认 true → 报错（`--allow-no-ref` 仅跳过报错，跨轮检查仍可能 FAIL；0.6.7 禁止用它交付）。`profile.require_unexpired/require_profile_match` 仅 0.6.7 expect 启用（旧 round 行为不变）。
- `markers`：整数=精确次数；字符串 `>=N`/`<=N`/`>N`/`<N`/`N`；`new` 默认 `>=1`、`retained` 默认 1、`gone`/`literals` 默认 0。`[uds-trace] pull reply bind=` 有 4 个静态分支 → 显式 4。
- `licenses` 可省略（默认 11 许可文本；与 build base 逐字节校验）；`require_ref` 默认 true（无参考 IPA 报错，除非 `--allow-no-ref`/`--ref-ipa`/`--ref-root`）。
- **evidence-root 默认（版本化）**：0.6.7 → `/mnt/data/3ds2apple/verification-0.6.7/local-play/real-game/uds-trace`；0.6.6 → `/mnt/data/3ds2apple/verification-0.6.6/local-play/real-game/uds-trace`；0.6.5/0.6.4/0.6.3 → 历史路径（本地已清理；仅 GitHub Release/tag 历史）。新 ref root：`/mnt/data/3ds2apple/verification-0.6.7/ref-0.6.3-067`（0.6.7 默认）。

## 0.6.7 构建/签名注意（只修不发布）

- **新 profile/ref（T0；2026-12-28 实测阻断）**：正常 stock 路径（`--apple-id --custom-identifier com.kratos.3ds2apple`）因 `com.kratos.3ds2apple` 不在账号 app-ids 报 **9401**；免费账号 portal 无入口；wildcard `com.kratos.*` 报 **1200** → 未生成 app profile/ref signed。若用户/Apple 提供 explicit `Y9G6H5HXCS.com.kratos.3ds2apple` Development profile（含 cert 674E + A=`d018f984c9ed`(+B=`b124230fa827`) + exp>now + get-task-allow）→ 放 `ref-0.6.3-067/profile-0.6.3-067.mobileprovision`，用 `plumesign-offline-067` 离线签 0.6.3 unsigned（`--provision --pem identity-674E`；无需 addAppId/API）→ 派生 expect `device_count=N`（当前 A+B=2；若 B 掉出先 `account devices` 核实际 N）→ `verify-ref.log` 自验 `VERIFY_OK True`（`main_head_match=False` 正常）。
- **diag 签名**：`AZAHAR_PLUMESIGN=/mnt/data/3ds2apple/verification-0.6.7/ref-0.6.3-067/plumesign-offline-067`（`--provision <新 profile> --pem /mnt/data/3ds2apple/verification-0.6.6/ref-0.6.3/identity-674E.pem`；不复制私钥）；**保证 diag 与 ref embedded.mobileprovision 字节相同**（`same_profile_bytes=True`）。若改用 stock `--apple-id` 两次签名，须先核两次 embedded profile 字节相同。
- **WDA（已完成续签，22:54 收口已停）**：新 profile `f1079bb9-32f1-4f60-b465-b3a36573a1fc`（A+B，exp 2027-01-04 13:54:18Z）；IPA `a623a1b5…`/1,205,002 B；22:29:45 ready 16.15.2；旧 12-19 profile `57b60a9d…` 2026-12-26 过期已归档 `verification-0.6.7/wda/previous/`；`tools/wda/README.md` 已更新。
- **不做**：shell r3/三资产/WinVM/verify-release/Release/Pages/公开物/法律；新证据 `verification-0.6.7/`，旧 0.6.6 证据只读。

## 0.6.6 构建/签名注意（已发布；历史）

- **离线签名（历史，已过期）**：`AZAHAR_PLUMESIGN=/mnt/data/3ds2apple/verification-0.6.6/ref-0.6.3/plumesign-offline`（单证书 `674E1187…` + key；profile 2 devices 至 **2026-12-26 08:55:24Z**；WDA 至 **2026-12-26 06:02:50Z**——**均已过期**；旧 A+B profile 只读保留作历史/0.6.6 复验，不得用于 0.6.7）。旧 `verification-0.6.5/ref-0.6.3/plumesign-offline` 已随 0.6.5 清理删除。
- **VM**：`~/3ds2apple` clean reset；Zakuro `~/vm-build/zakuro-0029` clean reset；`build-zakuro-ios.sh` strict 15 patches（T1_15）；一次一个重 VM；`--keep-vm` 保留；结束后 shutdown。
- **zip shim**：`verification-0.6.6/build-prep/zip-shim.sh` → 临时 bin `zip`（Windows 构建用；host 无 zip）。
- **0.6.6 diag 产物**：`verification-0.6.6/local-play/real-game/uds-trace/build-mhxx-azahar-0015-066b1/`（`3ds2apple-qa-0.6.6-azahar-0015-066b1-mhxx.ipa`/`-signed.ipa`；signed `b6a091f7…`/190,813,922 B）；**已发布，不要 `--force` 重建/覆盖**；0.6.5 参考 IPA 已删（历史）。
- 不 push/tag/Release/公开站；已发布 tag/Release/资产/notes/法律文本不可变。


## 2026-12-29 suffix bundle-id 轮（T0 恢复；当前）
- **round 文件不变**：仍为 `rounds/0015-067b1.json`（base `b571f0a…`；patch/T1_15/markers 32/16/73/1 不变；`profile.device_count=2`；默认 bundle id 仍是旧 `com.kratos.3ds2apple`）。suffix 轮通过 **`AZAHAR_BUNDLE_ID=com.kratos.3ds2apple.Y9G6H5HXCS`**（+ `--bundle-id`/`--application-identifier` 或 expect 字段）覆盖；`azahar-round.sh` 在 override 生效时向 evidence `expect.json` 注入 `bundle_id`/`application_identifier`（suffix），默认跑法不注入、旧轮行为不变。
- **identity/profile**：bundle `com.kratos.3ds2apple.Y9G6H5HXCS` / appid `Y9G6H5HXCS.com.kratos.3ds2apple.Y9G6H5HXCS`（精确）；新证书 **0592**（`0592F58D…`；DER `90d9feb6…`；公钥=账号 key.pem；674E/4BE9/2168 已撤销）；profile `dee544d68f6465455319c502cc5ca045a27f7b19a78ede9e35ab99cd11bc60b4`（12,609 B/UUID `e4a6a3e6-3c1e-4087-a805-7738ec77e27a`/exp 2027-01-05 04:13:05Z/A+B）；identity `ref-0.6.3-067/identity-0592.pem`（600/`96b39315…`）。旧 2168/674E 尝试作废（`ref-0.6.3-067/build-mhxx-azahar-0013-063b1/superseded/`）。
- **ref 派生 expect**（`ref-0.6.3-067/build-mhxx-azahar-0013-063b1/expect.json`，22,221 B，sha256 `a65af6132d689cb0c615c785aa6e5d8f94c13993dac8784dd05e1d3851940e07`）：`profile={device_count:2, require_same_devices_as_ref:true, require_unexpired:true, require_profile_match:true, uuid, sha256, bytes, expiration_utc, device_fingerprints}` + 顶层 `bundle_id`/`application_identifier` suffix；其余 0.6.3 字段不变；无 `manifest.json`（`manifest absent (skipped)`）。
- **verify 新断言**：full 阶段要求 signed 主二进制 CMS 证书 DER 与 embedded profile `DeveloperCertificates` DER 有交集（emit `profile_cert_sha256`/`signed_cert_sha256`/`signing_cert_matches_profile`/counts；不匹配 FAIL；旧 0.6.6 证据自然 PASS；2168-vs-674E 作废 ref FAIL）；ref 的 `info_plist_bundle_rewrite=True` 仅限 override+历史 unsigned 旧 id→signed suffix 且其余 Info 键全等；diag 要求 `info_plist_identical_unsigned_vs_signed=True`。
- **安装**：先 `devpush uninstall --bundle-id com.kratos.3ds2apple.Y9G6H5HXCS`（旧 0.6.0 残留；原 app/基线不动）→ 装 0.6.7 diag（`0409d4f0…`/190,833,102 B）→ suffix 0.6.7/build 1；原 app 0.6.6/b1、prefs `2adf8013…`/8,820/86、extdata `da9b84c1…` 未动；未启动 suffix app（QA seed）。
- 详见 `launcher/tools/azahar/README.md` §7 与 `verification-0.6.7/{ref-0.6.3-067,suffix-067}/README.md`。


## 2026-12-28 T0 阻断（历史；旧 id 路径）
- 0.6.7 只修不发布；T0 diag **未构建/未签名/未安装/未跑 QA**：免费 Apple 账号无法为 `com.kratos.3ds2apple` 生成新 app profile（不在账号 app-ids → stock 9401；免费账号 portal 无入口；wildcard `com.kratos.*` addAppId 1200；旧 app profile 12-26 过期）。
- `0015-067b1.json` 的 `profile.device_count` 已改为 **2**（当前账号实际 A+B；A=`d018f984c9ed`/B=`b124230fa827`）；若恢复时 `account devices` 实测 N≠2（如 B 于 2026-12-30 06:40:21Z 后掉出→N=1）需同步改 round/ref 派生 expect 的 `device_count=N` 并记录 diff。
- WDA 续签：profile `f1079bb9…`（A+B，exp 2027-01-04 13:54:18Z）、IPA `a623a1b5…`/1,205,002 B；22:29:45 ready 16.15.2；22:54 收口已停。恢复需先得 explicit profile → 离线签 ref/diag（`plumesign-offline-067`，无需 addAppId；仅 `device_count=N`）→ boot VM → diag/verify/install。详见 `verification-0.6.7/build-prep/README.md` §13 与 `t0-*.md`。


## diag#2（2026-12-29 晚；M-3A-STATE 修复重建；round `0015-067b1r2`）
- `0015-067b1r2.json` = `0015-067b1.json` 的 round/base 变体：`round=0015-067b1r2`、`version=0.6.7`、**`build=1`**、`base_commit=4ec4e3ea8e0fb9912cbdc6804d9a24025d39fbce`（main = 20a9956 + ios-ui M-3A-STATE 修复 `4ec4e3e`）；patch 0015 `e11aec4f…`/T1_15 `d7434d58…`/15 groups、markers 32/16/73/1、literals、ref_rounds `["0013-063b1"]`、profile `{device_count:2, require_* true}`、titles 均同 067b1；不改 build 号/tooling（`build 1`）。
- 证据：`verification-0.6.7/suffix-067/build-mhxx-azahar-0015-067b1r2/`；安装覆盖现有 suffix（不卸载、保留 MHXX/data、不启动）→ `suffix-067/install-067b1r2/`；QA 首次启动前恢复 prefs `2adf8013…`/8,820/86 + 清 logs + 重跑 gate。`0015-067b1.json`/diag#1 evidence 只读。signed **`8e2a8bcf70da4a2ec8c0af1105016887a461757542519d90ae4df073c976b218` / 190,834,456 B**（unsigned `dd94b40c…`/181,559,851 B）；verify `VERIFY_OK True`；安装 2026-12-29T05:31:45Z 覆盖现有 suffix（不卸载/未启动；数据保留；原 app 未动）；日志 `suffix-067/install-067b1r2/`；详见 `verification-0.6.7/suffix-067/README.md §6`。
