# Azahar round expect specs

`rounds/<round>.json` 是 `verify_uds_ipa.py` 与 `azahar-round.sh build --expect` 的输入。

## 当前方案（2026-12-22 · 0.6.5 开发中；0.6.4 已发布；0.6.3 本地已清；13 groups）

- **`<NNNN>` = 当前 patch group 号（4 位）**：与 `ios/zakuro-ios/patches/<NNNN>-*.patch`、`GROUPS.md` 的 row NNNN、`T1_<NNNN>` 一一对应；round 号 = group 号；变体在 round 上加 `-<variant>` 后缀（完整 label 命名 task/evidence/IPA）。
- 共 **13** 个 group：`0001–0009` 原样 + **0010-uds-protocol** + **0011-uds-auth-identity-services** + **0012-azahar-localplay** + **0013-hybrid-sidebar-swap**。
- **当前 expect：`0013-065b1.json`**（**0.6.5 build 1，开发中**；base **`a429125770c8f141570788f2ed0f7002c6e58ce7`**；`0007-amiibo-nfc.patch` **`ba1f471980409afc7ebe9f770adfc1028b9f428bd123f851811f89e4f4db00fe`/4,179 行/190,290 B**（task-32：amiibo 用户自备 NFC keys 完整读写 + 2 轴 tilt overlay/FFI；旧 0.6.4 为 `64123b75…`/3,144 行/143,218 B）；`0012` `20f8a3f2…`/7,627 行、`0013` `3d24e4c6…`/2,664 行/138,196 B 均不变；**T1_13 `1913811c355d78379c84c03132b834756f2fd17e`**（T1_9 `9124469ca6cf2bcfc75787ac9e459423abcf46ab`、T1_10 `ff1a01d5fb9dac0154ec78d3d8594b8bbcdb7db2`、T1_11 `6c627e317a2fb5008a2c4c7dfdfa14f4fe6c37f3`、T1_12 `bab4434b85555288f22826e1ce4cb7b4e1a91835`；因 0007 重算）；`total_groups=13`；markers 预期 **32/16/73/1**（以 signed IPA 实核为准）；`ref_rounds=["0013-063b1"]`；`profile={device_count:2, require_same_devices_as_ref:true}`；`titles=["0004000000197100"]`）。
- **0.6.4 定稿（只读历史）：`0013-064b1.json`**（build 1；base `b3410935e45fad2958fc8f543aec20702d8422f1`；`0007` `64123b75…`/3,144 行/143,218 B；T1_13 `3cee12af…`；`0012` `20f8a3f2…`/7,627 行；`0013` `3d24e4c6…`/2,664 行；markers 32/16/73/1；signed `af1ba2db…`/190,567,120 B）。
- **0.6.3 定稿（只读历史/参考 IPA 来源）：`0013-063b1.json`**（build 2；base `e863beaec70033def817dddca9ff5556668d26f6`；`0013` `3d24e4c6…`/2,664 行；T1_13 `1b8c8718…`；`0012` `20f8a3f2…`/7,627 行；T1_12 `2d659b8c…`；markers 32/16/73/1）。
- **0012（0.6.3 C1；0.6.4/0.6.5 不变）**：`0012-azahar-localplay.patch` **7,627 行 `20f8a3f2…`**；0.6.3 T1_12 `2d659b8c…`；0.6.4 T1_12 `c57947d3…`；0.6.5 T1_12 `bab4434b85555288f22826e1ce4cb7b4e1a91835`（因 0007 重算；0012 本身未改）。
- **0013（0.6.3 最终；0.6.4/0.6.5 不变）**：`0013-hybrid-sidebar-swap.patch` **2,664 行 `3d24e4c6…`**/138,196 B；0.6.3 T1_13 `1b8c8718…`、0.6.4 T1_13 `3cee12af…`、0.6.5 T1_13 `1913811c355d78379c84c03132b834756f2fd17e`（因 0007 重算；0013 本身未改）。
- **0007（0.6.5 task-32 更新）**：`0007-amiibo-nfc.patch` **`ba1f471980409afc7ebe9f770adfc1028b9f428bd123f851811f89e4f4db00fe`/4,179 行/190,290 B**（0.6.4 为 `64123b75…`/3,144/143,218；0.6.3 为 883 行 `d4694f31…`）；T1_7..T1_13 随之重算；0007 与 0.6.3 的 122 个 marker 字符串无交集（0.6.5 新 crypto 字符串以实核为准）。
- **0001–0006、0008–0011**：与 0.6.4 相同（预期未改；以 GROUPS 实核为准）。
- **下一轮新功能：`0014+`**（新 group 依次递增；同 group 变体用新 `-<variant>` label）。
- **其它 rounds 文件（只读历史/回退；不用于当前 build）**：`0012.json`、`0012-l4-4.json`、`0012-062*.json`、`0013-062b3.json`；归档在 `archive/{l4-2,pre-consolidation}/`。
- **T1 参考树（durable，当前）** 在 `/mnt/data/3ds2apple/toolchain/mac/t1-refs/`：
  * `clean-base-14e5786`（clean base；tree `5ed9e349…`；pinned tarball `toolchain/mac/zakuro-14e5786…tar.gz`）。
  * `uds-0013-065-ref`：clean-base + 13 patches（0007 新，task-32）；**T1_13 `1913811c355d78379c84c03132b834756f2fd17e`**（0.6.5 当前 build 用）。
  * `uds-0013-064-ref`：clean-base + 13 patches（0007，task-19）；T1_13 `3cee12af…`（0.6.4；保留只读）。
  * `uds-0013-063-ref`：clean-base + 13 patches；T1_13 `1b8c8718…`（0.6.3 定稿/参考 IPA 来源；保留只读）。
  * `uds-0012-063-ref`：clean-base + 13 patches；T1_12 `2d659b8c…`（0.6.3）。
  * `uds-0013-063-c1-ref`、`uds-0012-ref`、`uds-0013-062b3-ref`：旧回退 refs（只读）。
  * **默认搜索（durable）**：`T1_REFS_ROOT` 默认 `/mnt/data/3ds2apple/toolchain/mac/t1-refs`（`AZAHAR_T1_REFS_ROOT` 覆盖）；先匹配 `uds-<round>-ref`/`uds-<group>-ref`，再在 `uds-<group>-*-ref` 中按期望 T1 自动匹配（当前 0.6.5 `0013-065b1` → `uds-0013-065-ref`；0.6.4/0.6.3 refs 因 T1 不同不会被误选；旧轮需显式 `--t1-ref-dir`）。

## 最小字段（完整示例见 `0013-065b1.json` / 历史 `0013-064b1.json`）

```json
{
  "schema": 1,
  "round": "0013-065b1",
  "mode": "mhxx",
  "version": "0.6.5",
  "build": 1,
  "base_commit": "<合并后 main 完整 40 位 SHA>",
  "patch": { "file": "ios/zakuro-ios/patches/0013-hybrid-sidebar-swap.patch", "sha256": "3d24e4c6…", "lines": 2664, "bytes": 138196, "total_groups": 13, "t1": "<T1_13>" },
  "ref_rounds": ["0013-063b1"],
  "profile": { "device_count": 2, "require_same_devices_as_ref": true },
  "titles": ["0004000000197100"],
  "markers": { "new": 32, "retained": 16, "gone": 73, "literals": 1, "literal_checks": { "pull reply bind=": 4, "eject spectators network_msg=": ">=1" } }
}
```

- `base_commit` 必须写**完整 40 位 SHA**（短 SHA 在 `plan` 能过，但 `vm-round-stage.sh` 会 `HEAD != BASE` 失败）；`round` 与文件名一致；`version` 与包/资产版本一致（0.6.5 当前；0.6.4/0.6.3 历史）；`round` 的 group 号与 `GROUPS.md` row/patch 文件名一致。
- `catalog_sha256`、`source_5game_catalog_sha256` 由 `azahar-round.sh` 构建时写入并覆盖；手写 expect 可省略。`date_utc`/`qa_focus`/`marker_notes`/`comment` 为溯源/说明字段，不参与校验；0.6.5 expect 不复制 0.6.4 的历史 `c1`/`gpu_final`/`rollback` 块（旧 expects 保留只读）。
- `ref_rounds`：full verify 从 evidence 根/`--ref-root` 找 `build-{mhxx,5game}-azahar-<rnd>/*-signed.ipa` 作参考（profile 设备集/已签 pack 大小）；自动兜底只匹配 4 位 round 目录名，变体/完整 label 参考轮须显式列入 `ref_rounds` 或用 `--ref-ipa`。**0.6.5 参考 IPA**：`/mnt/data/3ds2apple/verification-0.6.4/ref-0.6.3/build-mhxx-azahar-0013-063b1/`（0.6.3 build2 unsigned 离线重签 `da271df7…`/190,513,740 B；profile 至 2026-12-26 08:55:24Z；self-verify `VERIFY_OK True`）；`0013-065b1` 用 `ref_rounds=["0013-063b1"]` + `--ref-root /mnt/data/3ds2apple/verification-0.6.4/ref-0.6.3`。0.6.4 参考（`verification-0.6.4/ref-0.6.3/`，旧 `7607354c…` 已由单证书重签 `da271df7…` 取代）。
- `markers` spec：整数 = 精确次数；字符串 `>=N`/`<=N`/`>N`/`<N`/`N`；`new` 默认 `>=1`、`retained` 默认 1、`gone`/`literals` 默认 0（以显式写出的值为准）。0.6.5 预期：new 32 / retained 16 / gone 73 / literals 1（0007 与 122 个 marker 字符串无交集；最终以 signed IPA 实核为准，差异先报 gpu+Lead，不擅自放宽）；`[uds-trace] pull reply bind=` **精确 4**；`[uds-trace] eject spectators network_msg=` 实际出现 3 次（expect `>=1`）。
- `licenses` 可省略（默认 11 个许可/第三方文本；与 build base 逐字节校验）；`require_ref` 默认 true（full verify 无参考 IPA 直接 error，除非 `--allow-no-ref` 或给 `--ref-ipa`/`--ref-root`）。
- `qa_focus` 渲染到证据 README §6；`marker_notes` 渲染到 §4 下方；`profile.require_same_devices_as_ref` 默认 true（`device_count=2`；只写指纹前 12 位，不写 UDID）。
- **evidence-root 默认（版本化；可覆盖）**：默认按 `version` 解析——0.6.5 → `/mnt/data/3ds2apple/verification-0.6.5/local-play/real-game/uds-trace`；0.6.4 → `/mnt/data/3ds2apple/verification-0.6.4/local-play/real-game/uds-trace`；0.6.3 → `/mnt/data/3ds2apple/verification-0.6.3-beta1/local-play/real-game/uds-trace`（保留映射）；其它 → `/mnt/data/3ds2apple/verification-<version>/local-play/real-game/uds-trace`。覆盖优先级：`--evidence-root` > `AZAHAR_EVIDENCE_ROOT` > 默认；`verify_uds_ipa.py` 同样按版本解析。`azahar-round.sh`/`selftest.sh` 默认指向当前 0.6.5 trace；0.6.4/0.6.3 用 `--evidence-root`/env 切换。

## 0.6.5 构建/签名注意（task-35）

- **离线签名（0.6.5 窗口；profile 至 2026-12-26 08:55:24Z）**：`plumesign-offline` 在 `verification-0.6.4/ref-0.6.3/`（2026-12-22 复测：重签 ref-0.6.3 → CMS `Verification successful`、leaf `674E1187…`）；`AZAHAR_PLUMESIGN=…/verification-0.6.4/ref-0.6.3/plumesign-offline azahar-round.sh build ...`。**必须用单证书 `identity-674E.pem`**（多证书 PEM 会被 plumesign 选错 leaf 导致设备 `0xe8008001`；旧多证书件在 `verification-0.6.4/build-prep/failed-sign-4BE9/`，勿用）。**到期后**：需 `plumesign account login`（Apple ID+密码+2FA）在线签/新 profile；WDA profile 单独到期 2026-12-26 06:02:50Z（见 `verification-0.6.5/build-prep/signing-window-065.md`）。
- **WDA**：`export PYMOBILEDEVICE3=/home/kratos/pmd3/bin/python -m pymobiledevice3`（否则 start/status exit 2）；`scripts/device/start-wda.sh` → `wda-status.sh` → `stop-wda.sh`。
- **T1_9..T1_13 因 0007 重算**：复算用 `verification-0.6.5/build-prep/compute-t1-boundaries.sh <merged-main-patches>`；durable ref `uds-0013-065-ref` 用 `rebuild-t1-ref.sh 0013-065 <T1_13> <patches>` 安装；旧 refs 保留。
- **build-zakuro-ios 前必须 clean reset Zakuro**（`~/vm-build/zakuro-0029`：`git reset --hard -q HEAD && git clean -fdq`）；否则 strict apply 因旧补丁残留报 `0 applied, 6 already, 7 failed`（非代码问题）。
- **zip shim**：host 无 `zip` 命令；0.6.5 用 `verification-0.6.5/build-prep/zip-shim.sh`（`-j -q`/`-q` 语义；放 `/mnt/data/tmp/launcher-065-bin/zip` + PATH）供 Windows `prepare-dist-singlefile.sh`；macOS VM 用系统 zip；assemble/verify 用 `unzip`/`tar`。
- 0.6.5 diag 产物：`verification-0.6.5/local-play/real-game/uds-trace/build-mhxx-azahar-0013-065b1/`；参考 IPA 在 `verification-0.6.4/ref-0.6.3/`（不复制、不删）；`/mnt/data/tmp` 用后清。
- 不 push/不 tag/不 Release/不公开站；不清理 0.6.4 发布物/证据（Lead/用户决定）；0.6.5 未获发版授权。
