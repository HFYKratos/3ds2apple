# Azahar round expect specs（0.6.6 已发布；本地仅保留 0.6.6）

`rounds/<round>.json` 是 `verify_uds_ipa.py` 与 `azahar-round.sh build --expect` 的输入。

## 当前方案（2026-12-28 更新：0.6.6 已发布；0.6.5/0.6.4/0.6.3 本地已清理，历史见 GitHub Releases/tags）

- **`<NNNN>` = 当前 patch group 号（4 位）**：与 `ios/zakuro-ios/patches/<NNNN>-*.patch`、`GROUPS.md` row NNNN、`T1_<NNNN>` 一一对应；round 号 = group 号；变体在 round 上加 `-<variant>` 后缀（完整 label 命名 task/evidence/IPA）。
- **当前 15 个 group**：`0001–0009` 原样 + `0010-uds-protocol` + `0011-uds-auth-identity-services` + `0012-azahar-localplay` + `0013-hybrid-sidebar-swap` + **`0014-motion-3axis`** + **`0015-cheats`**（0.6.6 新增 2 个；0001–0013 不变）。
- **当前/最新 expect：`0015-066b1.json`（0.6.6 build 1；2026-12-23 已发布：tag `v0.6.6` `fb4cfd2a…`→`32b6a51`；Release id `494687146`）**：
  - `base_commit = 04c198a57c3c738a5aba2967fa5be2a8b86aff98`（PRODUCT_BASE/round base，含 motion-pad a11y 修复 `3da1ade`）；`version=0.6.6`；`build=1`；`mode=mhxx`；`after_prefix=none`；`total_groups=15`。注：`cdd9bc7…` 是 0.6.6 版本 bump 提交（旧 diag-oldapp 的 base），不是 round base；冻结值 `ROUND_BASE f3e8217…`/`PIN_BASE 64b4c20…` 见 `verification-0.6.6/release-0.6.6/frozen-inputs.txt`。
  - `0015-cheats.patch` `e11aec4f48df5b967fda67bef03ad9acd269dcbfea18fc926fa0c1db6e66dca2` / 422 行 / 24,515 B；**T1_15 `d7434d5806284cd35d730c7be8fab51b8e8dd3bb`**。
  - `0014-motion-3axis.patch` `2c43ec91bb7c84f9ed65d2829653fd5706b8fcac9e2d09af48c44456bf4de3b4` / 301 行 / 15,437 B；T1_14 `78ab3008…`；0001–0013 不变 → T1_9..T1_13 保持 0.6.5 值（`9124469c…`/`ff1a01d5…`/`6c627e31…`/`bab4434b…`/`1913811c…`）。
  - 0.6.6 signed diag 实核：`b6a091f7…`/190,813,922 B（base `04c198a`）；`verify-uds.txt`：`same_devices_as_ref=True(ref_round=0013)`；markers 32/16/73/1。
  - **`ref_rounds` 历史与现状**：0.6.6 构建/验证当时（2026-12-23）实际使用 `ref_rounds=["0013-065b1"]` + `--ref-root /mnt/data/3ds2apple/verification-0.6.5/local-play/real-game/uds-trace`（0.6.5 signed `331b8b71…`/190,681,900 B）。**0.6.5 本地证据/归档已于 2026-12-23 22:18–22:36 清理（历史见 GitHub Release `v0.6.5`/tag），该路径与 0.6.5 ref IPA 现已不存在**。
    - 复验 0.6.6 现值：`--ref-round 0013-063b1 --ref-root /mnt/data/3ds2apple/verification-0.6.6/ref-0.6.3`（0.6.3 signed ref `da271df7…`/190,513,740 B；已实测 `VERIFY_OK True`；`--ref-ipa <signed>` 亦可）。
    - 默认会报 `no reference signed IPA found ... --allow-no-ref`；只加 `--allow-no-ref` 会 `VERIFY_OK False`（仍 FAIL `GamePack/cover` 与 `MoltenVK` 两项跨轮检查），不要当通过。
    - `0015-066b1.json` 作为已发布 round expect **保留历史值不改**；新 round（0.6.7+）直接写 `"ref_rounds": ["0013-063b1"]` + `--ref-root .../verification-0.6.6/ref-0.6.3`。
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
  "schema": 1, "round": "0015-066b1", "mode": "mhxx", "version": "0.6.6", "build": 1,
  "base_commit": "<合并后 main 完整 40 位 SHA>",
  "patch": { "file": "ios/zakuro-ios/patches/0015-cheats.patch", "sha256": "e11aec4f…", "lines": 422, "bytes": 24515, "total_groups": 15, "t1": "d7434d58…" },
  "after_prefix": "none",
  "ref_rounds": ["0013-065b1"],
  "profile": { "device_count": 2, "require_same_devices_as_ref": true },
  "titles": ["0004000000197100"],
  "markers": { "new": 32, "retained": 16, "gone": 73, "literals": 1, "literal_checks": { "pull reply bind=": 4, "eject spectators network_msg=": ">=1" } }
}
```

- `base_commit` 必须写**完整 40 位 SHA**（短 SHA 在 `plan` 能过，但 VM stage `HEAD != BASE` 失败）；`round` 与文件名一致；`version` 与包/资产版本一致（0.6.6 当前；0.6.5/0.6.4/0.6.3 历史）。
- `catalog_sha256`/`source_5game_catalog_sha256` 由 `azahar-round.sh` 构建时写入并覆盖；手写 expect 可省略；`date_utc`/`qa_focus`/`marker_notes`/`comment` 为溯源/说明字段。
- `ref_rounds`：full verify 从 evidence 根/`--ref-root` 找 `build-{mhxx,5game}-azahar-<rnd>/*-signed.ipa` 作参考（profile 设备集/已签 pack 大小）；0.6.6 历史值 `["0013-065b1"]` + 当时 `--ref-root verification-0.6.5/...`（现已删）；**现复验/新 round 用 `["0013-063b1"]` + `--ref-root /mnt/data/3ds2apple/verification-0.6.6/ref-0.6.3`**。`--ref-ipa` 可显式给文件；无 ref 且 `require_ref` 默认 true → 报错（`--allow-no-ref` 仅跳过报错，跨轮检查仍可能 FAIL）。
- `markers`：整数=精确次数；字符串 `>=N`/`<=N`/`>N`/`<N`/`N`；`new` 默认 `>=1`、`retained` 默认 1、`gone`/`literals` 默认 0。`[uds-trace] pull reply bind=` 有 4 个静态分支 → 显式 4。
- `licenses` 可省略（默认 11 许可文本；与 build base 逐字节校验）；`require_ref` 默认 true（无参考 IPA 报错，除非 `--allow-no-ref`/`--ref-ipa`/`--ref-root`）。
- **evidence-root 默认（版本化）**：0.6.6 → `/mnt/data/3ds2apple/verification-0.6.6/local-play/real-game/uds-trace`；0.6.5/0.6.4/0.6.3 → 历史路径（本地已清理；仅 GitHub Release/tag 历史）。

## 0.6.6 构建/签名注意（已发布；下次 0.6.7+ 参考）

- **离线签名**：`AZAHAR_PLUMESIGN=/mnt/data/3ds2apple/verification-0.6.6/ref-0.6.3/plumesign-offline`（单证书 `674E1187…` + key；profile 2 devices 至 **2026-12-26 08:55:24Z**；WDA 至 **2026-12-26 06:02:50Z**——**均已过期**；0.6.6 已发布，0.6.7+ 需 2FA 新 profile/重签）。旧 `verification-0.6.5/ref-0.6.3/plumesign-offline` 已随 0.6.5 清理删除。
- **VM**：`~/3ds2apple` clean reset；Zakuro `~/vm-build/zakuro-0029` clean reset；`build-zakuro-ios.sh` strict 15 patches（T1_15）；一次一个重 VM；`--keep-vm` 保留；结束后 shutdown。
- **zip shim**：`verification-0.6.6/build-prep/zip-shim.sh` → 临时 bin `zip`（Windows 构建用；host 无 zip）。
- **0.6.6 diag 产物**：`verification-0.6.6/local-play/real-game/uds-trace/build-mhxx-azahar-0015-066b1/`（`3ds2apple-qa-0.6.6-azahar-0015-066b1-mhxx.ipa`/`-signed.ipa`；signed `b6a091f7…`/190,813,922 B）；**已发布，不要 `--force` 重建/覆盖**；0.6.5 参考 IPA 已删（历史）。
- 不 push/tag/Release/公开站；已发布 tag/Release/资产/notes/法律文本不可变。
