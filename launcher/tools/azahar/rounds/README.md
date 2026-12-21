# Azahar round expect specs

`rounds/<round>.json` 是 `verify_uds_ipa.py` 与 `azahar-round.sh build --expect` 的输入。

## 当前方案（2026-12-21 · 0.6.4 开发中；0.6.3 已发布；13 groups）

- **`<NNNN>` = 当前 patch group 号（4 位）**：与 `ios/zakuro-ios/patches/<NNNN>-*.patch`、`GROUPS.md` 的 row NNNN、`T1_<NNNN>` 一一对应；round 号 = group 号；变体在 round 上加 `-<variant>` 后缀（完整 label 命名 task/evidence/IPA）。
- 共 **13** 个 group：`0001–0009` 原样 + **0010-uds-protocol**（旧 0010–0017）+ **0011-uds-auth-identity-services**（旧 0018–0024）+ **0012-azahar-localplay**（旧 0025–0080 + 0016/0017/0018 + L4-3）+ **0013-hybrid-sidebar-swap**。旧 0013–0018 在 12-group 整合时删除、不建 0019；0.6.2 起 `0013` 作为新 group（Hybrid 侧栏换位），0.6.3 扩为 GPU 皮肤滤镜 + Azahar Hybrid/全局 Swap + 屏幕布局对齐。
- **当前 expect：`0013-064b1.json`**（**0.6.4 build 1，开发中**；base **`b3410935e45fad2958fc8f543aec20702d8422f1`**；`0007-amiibo-nfc.patch` **`64123b753f5756cb6001f3123b8e94d4e252582fb075d20a43342eb9daadaffc`/3,144 行/143,218 B**（task-19 更新）；`0012` `20f8a3f2…`/7,627 行、`0013` `3d24e4c6…`/2,664 行/138,196 B 均不变；**T1_13 `3cee12afac6ef4a7edbf6cec8afda1f5f3431dbe`**（新）；T1_9 `d35863aa9e0563a0f9f638dcc62ea87ab61f0617`、T1_10 `7ecbbc7b436d98828cf30d631f2d21c91d4d5f47`、T1_11 `dcfebff936e27c0cbb43f018f88a03fca64d9c59`、T1_12 `c57947d3272a26c9794c5251c91d6bc0530d35d5`；`total_groups=13`；markers 预期 **32/16/73/1**（0007 未删改已列 marker；以 signed IPA 实核为准）；`ref_rounds=["0013-063b1"]`；`profile={device_count:2, require_same_devices_as_ref:true}`；`titles=["0004000000197100"]`）。证据将落 `verification-0.6.4/local-play/real-game/uds-trace/build-mhxx-azahar-0013-064b1/`；参考 IPA 在 `verification-0.6.4/ref-0.6.3/`（见下）。
- **0.6.3 定稿（只读历史/参考 IPA 来源）：`0013-063b1.json`**（build 2；base `e863beaec70033def817dddca9ff5556668d26f6`；`0013` `3d24e4c6…`/2,664 行/138,196 B；T1_13 `1b8c8718…`；`0012` `20f8a3f2…`/7,627 行；T1_12 `2d659b8c…`；markers 32/16/73/1；`ref_rounds=["0013-062b3","0012","0018-ui","0018","0017","0016","0015-ui2","0015","0080"]`）。0.6.3 三资产复用该 build 2 产品树 `e863bea` + shell `04f621b3…`；证据在 `verification-0.6.3-beta1/.../build-mhxx-azahar-0013-063b1{,-build2}/`（IPA 已清；日志/verify/profile/SHA 保留）。
- **0012（0.6.3 C1；0.6.4 不变）**：`0012-azahar-localplay.patch` **7,627 行 `20f8a3f2…`**；0.6.3 T1_12 `2d659b8c…`，0.6.4 T1_12 **`c57947d3272a26c9794c5251c91d6bc0530d35d5`**（因 0007 重算；0012 本身未改）。
- **0013（0.6.3 最终；0.6.4 不变）**：`0013-hybrid-sidebar-swap.patch` **2,664 行 `3d24e4c6…`**/138,196 B；0.6.3 T1_13 `1b8c8718…`，0.6.4 T1_13 **`3cee12afac6ef4a7edbf6cec8afda1f5f3431dbe`**（因 0007 重算；0013 本身未改）。
- **0007（0.6.4 task-19 更新）**：`0007-amiibo-nfc.patch` **`64123b753f5756cb6001f3123b8e94d4e252582fb075d20a43342eb9daadaffc`/3,144 行/143,218 B**（旧 883 行 `d4694f31…`）；T1_9..T1_13 随之全部重算；0007 与 0013-063b1 的 122 个 marker 字符串无交集 → markers 预期 32/16/73/1 不变（以 IPA 实核为准）。
- **0001–0006、0008–0011**：与 0.6.3 相同（未改）。
- **下一轮新功能：`0014+`**（新 group 依次递增；同 group 变体用新 `-<variant>` label）。
- **其它 rounds 文件（只读历史/回退；不用于当前 build）**：
  * `0012.json`：L4-3 基线（12-group；0012 5,783 行 `fe2d6709…`、T1_12 `1f0e545d…`；markers 27/17/71/1）。
  * `0012-l4-4.json`：L4-4 产品修变体（0012 6,596 行 `fdbf3a52…`、T1_12 `964dfb1d…`；markers 不变）。
  * `0012-062.json`、`0012-062b2.json`：0.6.2 beta 构建（0012 7,473 行 `9f9e7145…`、T1_12 `4fc4e012…`；markers 32/17/71/1；base `1f34ae0…`/`0482d82…`）。
  * `0013-062b3.json`：0.6.2 build 4 回退（0013 212 行 `6393364e…`、T1_13 `3249d99b…`；markers 32/17/71/1）。
- **T1 参考树（durable，当前）** 在 `/mnt/data/3ds2apple/toolchain/mac/t1-refs/`：
  * `clean-base-14e5786`（clean base；tree `5ed9e349…`；pinned tarball `toolchain/mac/zakuro-14e5786904727f8438600741e6b74b65be5e9f42.tar.gz`）。
  * `uds-0013-064-ref`：clean-base + 13 patches（0007 新，task-19）；**T1_13 `3cee12afac6ef4a7edbf6cec8afda1f5f3431dbe`**（0.6.4 当前 build 用）。
  * `uds-0013-063-ref`：clean-base + 13 patches；**T1_13 `1b8c8718…`**（0.6.3 定稿/参考 IPA 来源；保留只读）。
  * `uds-0012-063-ref`：clean-base + 13 patches；**T1_12 `2d659b8c…`**（0.6.3）。
  * `uds-0013-063-c1-ref`：C1-only 回退树（旧 0013 212 行 `6393364e…`；旧 T1_13 `2d0de70c…`）。
  * `uds-0012-ref`、`uds-0013-062b3-ref`：0.6.2 时代旧 refs（T1_12 `4fc4e012…` / T1_13 `3249d99b…`）；只读。
  * **默认搜索（durable）**：`T1_REFS_ROOT` 默认 `/mnt/data/3ds2apple/toolchain/mac/t1-refs`（`AZAHAR_T1_REFS_ROOT` 覆盖），不再搜索已清空的 `/mnt/data/tmp/uds-*`；先匹配 `uds-<round>-ref`/`uds-<group>-ref`，再在 `uds-<group>-*-ref` 中按期望 T1 自动匹配（当前 0.6.4 `0013-064b1` → `uds-0013-064-ref`；`uds-0013-063-ref`/`uds-0013-063-c1-ref` 因 T1 不同不会被误选；0.6.3 轮需显式 `--t1-ref-dir .../uds-0013-063-ref`）；`--t1-ref-dir` 显式覆盖并严格校验（显式失配直接失败）；无匹配时只 warn、不独立物化 T1。重建：`verification-maintenance/t1-ref/rebuild-t1-ref.sh LABEL EXPECTED_T1 [PATCH_DIR]`。
- **归档**：`rounds/archive/l4-2/`（`0015`、`0015-ui2`、`0016`、`0017`、`0018`、`0018-ui`；旧 15/18-group 方案；旧 base `906d211…a353dad`；旧 patch 仅在 git 历史）；`rounds/archive/pre-consolidation/`（`0073–0080`；旧 80-group 方案；`c1fbe44`）。归档 expect 只读保留供字段参考/显式 `--expect`；旧证据/旧构建（0.6.1/0.6.2，含 0015–0018-ui、0074、0080 等）已随“只保留 0.6.3”清理删除，历史只在 GitHub Releases/tags 与 git 历史；复跑需相应 evidence/IPA 存在。

## 最小字段（完整示例见 `0013-063b1.json`）

```json
{
  "schema": 1,
  "round": "0013-063b1",
  "mode": "mhxx",
  "version": "0.6.3",
  "build": 2,
  "base_commit": "<合并后 main 完整 40 位 SHA>",
  "patch": {
    "file": "ios/zakuro-ios/patches/0013-hybrid-sidebar-swap.patch",
    "sha256": "<patch sha256>",
    "lines": 2664,
    "bytes": 138196,
    "total_groups": 13,
    "t1": "1b8c8718965ede617534e6876d7e86a3252f9155"
  },
  "titles": ["0004000000197100"],
  "markers": {
    "new": { "<new marker>": ">=1" },
    "retained": { "<kept marker>": 1, "[uds-trace] pull reply bind=": 4 },
    "gone": { "<removed marker>": 0 },
    "literals": { "connect success node=": 1 }
  },
  "ref_rounds": ["0013-062b3", "0012", "0018-ui", "0018", "0017", "0016", "0015-ui2", "0015", "0080"],
  "profile": { "device_count": 2, "require_same_devices_as_ref": true },
  "qa_focus": ["QA bullet 1", "QA bullet 2"]
}
```

- `base_commit` 必须写**完整 40 位 SHA**（短 SHA 在 `plan` 能过，但 `vm-round-stage.sh` 会 `HEAD != BASE` 失败）；`round` 与文件名一致；`version` 与包/资产版本一致（0.6.4 当前；0.6.3 历史）；`round` 的 group 号与 `GROUPS.md` row/patch 文件名一致。
- `catalog_sha256`、`source_5game_catalog_sha256` 由 `azahar-round.sh` 构建时写入并覆盖；手写 expect 可省略。`date_utc`/`qa_focus`/`marker_notes`/`comment` 等为溯源/说明字段，不参与校验；0.6.4 新 expect 不再复制 0.6.3 的 `c1`/`gpu_final`/`rollback` 历史块（旧 `0013-063b1.json` 保留这些块只读）。
- `ref_rounds`：full verify 从 evidence 根/`--ref-root` 找 `build-{mhxx,5game}-azahar-<rnd>/*-signed.ipa` 作参考（profile 设备集/已签 pack 大小）；留空或列出的目录都找不到时，自动找 evidence 根下最近至多 4 个参考轮（仅 4 位 round 目录名；变体/完整 label 参考轮须显式列入 `ref_rounds` 或用 `--ref-ipa`）。**0.6.4 参考 IPA 已备好**：`/mnt/data/3ds2apple/verification-0.6.4/ref-0.6.3/build-mhxx-azahar-0013-063b1/`（0.6.3 build2 signed 离线重签 `7607354c…`/190,513,731 B，self-verify `VERIFY_OK True`；profile 至 2026-12-26 08:55:24Z）；`0013-064b1` 用 `ref_rounds=["0013-063b1"]` + `--ref-root /mnt/data/3ds2apple/verification-0.6.4/ref-0.6.3`（或把该目录放到 0.6.4 trace 根下同名目录）。**0.6.3 保留证据无 IPA**，无法直接重跑旧 full verify；仅离线跳过跨轮/设备集比较时可用 `--allow-no-ref`（不用于交付门）。
- `markers` spec：整数 = 精确次数；字符串 `>=N`/`<=N`/`>N`/`<N`/`N`；`new` 默认 `>=1`、`retained` 默认 1、`gone`/`literals` 默认 0（以显式写出的值为准）。0.6.4 预期：new 32 / retained 16 / gone 73 / literals 1（0007 与 122 个 marker 字符串无交集；最终以 signed IPA 实核为准，差异先报 gpu+Lead，不擅自放宽）；`[uds-trace] pull reply bind=` **精确 4**（4 个静态分支）；`[uds-trace] eject spectators network_msg=` 实际出现 3 次（expect `>=1`）；其余 new 默认 `>=1`、retained 精确 1（0.6.3 实测同值）。
- `licenses` 可省略（默认 11 个许可/第三方文本；与 build base 逐字节校验）；`require_ref` 默认 true（full verify 无参考 IPA 会直接 error，除非 `--allow-no-ref` 或给 `--ref-ipa`/`--ref-root`）。
- `qa_focus` 渲染到证据 README §6；`marker_notes` 渲染到 §4 下方；`profile.require_same_devices_as_ref` 默认 true（`device_count=2`；只写指纹前 12 位，不写 UDID）。
- **evidence-root 默认（版本化；可覆盖）**：默认按 `version` 解析——0.6.4 → `/mnt/data/3ds2apple/verification-0.6.4/local-play/real-game/uds-trace`；0.6.3 → `/mnt/data/3ds2apple/verification-0.6.3-beta1/local-play/real-game/uds-trace`（保留映射）；其它版本 → `/mnt/data/3ds2apple/verification-<version>/local-play/real-game/uds-trace`。覆盖优先级：`--evidence-root` > `AZAHAR_EVIDENCE_ROOT` > 默认；`verify_uds_ipa.py` 同样按版本解析并支持 `AZAHAR_EVIDENCE_ROOT`/`--evidence-root`。`azahar-round.sh`/`selftest.sh` 默认已指向当前 0.6.4 trace，0.6.3 用 env/`--evidence-root` 切换。

## 复跑/校验命令

```bash
# 当前 0013-064b1：只预检（零 VM；默认自动用 0.6.4 trace + durable T1 ref；已有 evidence 目录时 dry-run warn 后继续）
launcher/tools/azahar/azahar-round.sh plan --expect launcher/tools/azahar/rounds/0013-064b1.json
# 显式覆盖示例（等价；--evidence-root / --t1-ref-dir / --ref-root 仍保留）
launcher/tools/azahar/azahar-round.sh plan --expect launcher/tools/azahar/rounds/0013-064b1.json \
  --t1-ref-dir /mnt/data/3ds2apple/toolchain/mac/t1-refs/uds-0013-064-ref \
  --evidence-root /mnt/data/3ds2apple/verification-0.6.4/local-play/real-game/uds-trace
# 模板：0.6.4 新构建 evidence 复验（需 unsigned/signed IPA + 参考 IPA；从仓库根运行，勿用 evidence 内脚本副本）
python3 launcher/tools/azahar/verify_uds_ipa.py --round 0013-064b1 --expect launcher/tools/azahar/rounds/0013-064b1.json --evidence-dir /mnt/data/3ds2apple/verification-0.6.4/local-play/real-game/uds-trace/build-mhxx-azahar-0013-064b1 --ref-root /mnt/data/3ds2apple/verification-0.6.4/ref-0.6.3 --no-write
```

- 复验现有 evidence 需目录内仍有 unsigned/signed IPA 与参考 IPA；0.6.3-beta1 证据 IPA 已清（保留在 VM 的 unsigned 已取回并离线重签为 0.6.4 参考 IPA，见上），0.6.4 为全新构建 evidence；旧 0.6.1/0.6.2 证据已删，归档 expect 复跑同样需 evidence 存在。
- 离线复验（仅当 IPA 存在）可加 `--allow-no-ref` 跳过跨轮/设备集比较（不用于交付门）；`--no-write` 不写 evidence。
- 手动 `verify_uds_ipa.py` 用仓库内脚本或 `--repo-root <repo>`（evidence 里的脚本副本会按 evidence 路径算 repo 根，曾致 licence `base_match=False`）。

## 0.6.4 构建/签名注意（task-23/26）

- **离线签名（0.6.4 窗口；profile 至 2026-12-26 08:55:24Z）**：`plumesign --apple-id` 的 Apple ID 会话于 2026-12-21 报 `1100 Your session has expired`；0.6.4 diag 在 profile 有效期内用离线 wrapper：`AZAHAR_PLUMESIGN=/mnt/data/3ds2apple/verification-0.6.4/ref-0.6.3/plumesign-offline azahar-round.sh build ...`（wrapper 去掉 `--apple-id`，追加 `--provision profile-0.6.3-build2.mobileprovision --pem identity-0.6.3-build2.pem`；key/profile 仅在私有证据目录，权限 600）。过期后/需新 profile 时须 `plumesign account login`（Apple ID+密码+2FA）。
- **T1_9..T1_13 因 0007 全部重算**：T1_9 `d35863aa…`、T1_10 `7ecbbc7b…`、T1_11 `dcfebff9…`、T1_12 `c57947d3…`、T1_13 `3cee12af…`（GROUPS `9d80922` 与 launcher 独立复算一致）；durable ref `uds-0013-064-ref` 由 `rebuild-t1-ref.sh 0013-064 3cee12af…` 安装；T1_7 `48c7d7a4…`、T1_8 `aeb0c568…` 亦变；T1_1..T1_6/clean base 不变。
- **build-zakuro-ios 前必须 clean reset Zakuro**（`~/vm-build/zakuro-0029`：`git reset --hard -q HEAD && git clean -fdq`）；否则 strict apply 因旧补丁残留报 `0 applied, 6 already, 7 failed`（非代码问题）。
- 0.6.4 diag 产物：`verification-0.6.4/local-play/real-game/uds-trace/build-mhxx-azahar-0013-064b1/`；参考 IPA 不复制进 git；`/mnt/data/tmp` 用后清。

## 新增一轮（0014+）

1. gpu 交付新 group：`ios/zakuro-ios/patches/0014-<name>.patch` + GROUPS row 14 + `T1_14`；重建 T1 参考树 `verification-maintenance/t1-ref/rebuild-t1-ref.sh 0014-<variant> <T1_14>` → `toolchain/mac/t1-refs/uds-0014-<variant>-ref`；`0001–0013` 不动。
2. 建 worktree（base=合并后 main）→ 复制 `rounds/0013-064b1.json` 为 `rounds/0014-<variant>.json`：
   - `round`=`0014-<variant>`、`base_commit`=合并后 main **完整 40 位 SHA**、`version`/`build`/`date_utc` 按本轮、`patch.{file,sha256,lines,bytes,total_groups,t1}` 换成 0014、`total_groups=14`；
   - `markers` 按 gpu 增删清单实核（0.6.4 预期 32/16/73/1；差异先报不改）；
   - `ref_rounds` 列参考轮（如 `0013-064b1`、`0013-063b1`、…；对应 signed 参考 IPA 需可用——0.6.4 参考在 `verification-0.6.4/ref-0.6.3/`）、`qa_focus` 按 gpu 验收观察点、`marker_notes` 说明变化；清掉旧 `c1`/`gpu_final` 等历史块或改写。
3. 本地 commit → `plan --expect rounds/0014-<variant>.json --t1-ref-dir <t1-ref>`（不启 VM；显式 T1 ref 更稳，也可由 durable 自动匹配）→ `build --expect ... --t1-ref-dir <t1-ref> --evidence-root <evidence-root>`（VM clean reset、strict 14/14、T1_14、full verify、VM shutdown）→ 证据 `build-mhxx-azahar-0014-<variant>/`；构建后删 `ldn0014-<variant>-sync` 临时分支、清 `/mnt/data/tmp`。
4. `rounds/0014-<variant>.json` 交付 Lead 合并；证据/IPA 不入 git（`/mnt/data` 私有）；不 tag/Release/上传/改版本。
5. 变体：同 group 加 `-<variant>`（如 `0013-064b1-<variant>`）；工具用**前 4 位 group 号**定位 patch/GROUPS/T1，用**完整 label**命名 task/证据/IPA；当前 `0013-064b1` 默认自动匹配 durable `uds-0013-064-ref`，新 round/变体建议显式 `--t1-ref-dir` 给 durable 路径（或提供 T1 匹配的 `uds-<group>-<variant>-ref`）。

## 归档 / 历史

- `rounds/archive/l4-2/`：L4-2 阶段（`0015`、`0015-ui2`、`0016`、`0017`、`0018`、`0018-ui`；旧 15/18-group 方案）；只读 expect 保留；不再占用 0015–0018 编号（未来新 group 0015+ 可用）。
- `rounds/archive/pre-consolidation/`：pre-consolidation 80 组方案（`0073–0080` + 旧 README；commit `c1fbe44`）。
- 旧证据/旧构建（0.6.1/0.6.2：`build-*-azahar-0015…0018-ui`、`0074`、`0080` 等）已随“只保留 0.6.3”清理删除；历史只在 GitHub Releases/tags 与 git 历史。旧 L4-2 回退壳（如 0018-ui）本地不再保留。
