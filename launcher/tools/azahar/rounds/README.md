# Azahar round expect specs

`rounds/<NNNN>.json` 是 `verify_uds_ipa.py` 与 `azahar-round.sh build --expect` 的输入。

## 当前方案（2026-12-17 联机补丁整合之后）

- **`<NNNN>` = 当前 patch group 号（4 位）**：与 `ios/zakuro-ios/patches/<NNNN>-*.patch`、`GROUPS.md` 的 row NNNN、`T1_<NNNN>` 一一对应。
- 共 **12** 个 group：`0001–0009` 原样 + **三个联机补丁**：`0010-uds-protocol`（旧 0010–0017）、`0011-uds-auth-identity-services`（旧 0018–0024）、`0012-azahar-localplay`（旧 0025–0080 + 0016/0017/0018 + L4-3）。旧 `0013–0018` 已删除、不建 0019。
- **`0012.json`**：round 0012 基线（本机联机 L4-3；patch `0012-azahar-localplay.patch` 5783 行；T1_12 `1f0e545d…`；markers 27/17/71/1；IPA `e9abe6dd…`）；**`0012-l4-4.json`**：L4-4 产品修变体（同 group 12；patch 6596 行 `fdbf3a52…`；T1_12 `964dfb1d…`；markers 不变；T1 ref `uds-0012-l4-4-ref`）。 **`0012-062.json`**：0.6.2-beta1 L4-B 变体（base `b33d760…` = GROUPS T1 parser fix commit；同 group 12；patch 7473 行 `9f9e7145…`；T1_12 `4fc4e012…`；markers new 32/retained 17/gone 71/literals 1；T1 ref `uds-0012-062-ref`；回退 `0012-l4-4`/`0012`/`0018-ui`）。 **`0012-062.json`**：0.6.2-beta1 L4-B 变体（同 group 12；patch 7473 行 `9f9e7145…`；T1_12 `4fc4e012…`；markers new 32/retained 17/gone 71/literals 1；T1 ref `uds-0012-062-ref`；base `2e863ab`；回退 `0012-l4-4`/`0012`/`0018-ui`）。
- **`0013+` 留给未来新功能**：新增功能才加 group/patch；round 号与 group 号同步递增。
- 变体 round 标签保留：`round="0012-ui"` 等（见下）；历史变体 `0018-ui` / `0015-ui2` 在 `archive/l4-2/`。
- **历史/归档**（保留只读证据，不用于当前 main build）：
  * `rounds/archive/l4-2/`：`0015.json`、`0015-ui2.json`、`0016.json`、`0017.json`、`0018.json`、`0018-ui.json`（旧 15/18-group 方案 + L4-2/UI-v2/Nearby 修复；旧 base `906d211…a353dad`、旧 patch 0015–0018 仅在 git 历史；evidence `build-*-azahar-0015…0018-ui/` 保留；显式 `--expect` 可复跑）。
  * `rounds/archive/pre-consolidation/`：`0073–0080`（旧 80-group 方案，仅 `c1fbe44` 与既有 5-game/0080 证据）。
- **T1 参考树**：默认优先 `/mnt/data/tmp/uds-<group>-ref`（例：`uds-0012-ref`，T1_12 `1f0e545d…`），再回退 `-work`；也可 `--t1-ref-dir DIR`。旧轮 refs 保留：`uds-0015-work`（0015/0015-ui2）、`uds-0016-ref`、`uds-0017-ref`、`uds-0018-ref`。

## 最小字段（完整示例见 `0012.json`）

```json
{
  "schema": 1,
  "round": "0012",
  "mode": "mhxx",
  "base_commit": "<整合后 main commit sha>",
  "patch": {
    "file": "ios/zakuro-ios/patches/0012-azahar-localplay.patch",
    "sha256": "<patch sha256>",
    "lines": 5783,
    "total_groups": 12,
    "t1": "1f0e545d3b458c846b2c2cdcac307ef6e93b3c94"
  },
  "titles": ["0004000000197100"],
  "markers": {
    "new": { "<new marker>": ">=1" },
    "retained": { "<kept marker>": 1 },
    "gone": { "<removed marker>": 0 },
    "literals": { "connect success node=": 1 }
  },
  "ref_rounds": ["0018-ui", "0018", "0017", "0016", "0015-ui2", "0015", "0080"],
  "profile": { "device_count": 2, "require_same_devices_as_ref": true },
  "qa_focus": ["QA bullet 1", "QA bullet 2"]
}
```

- `catalog_sha256`、`source_5game_catalog_sha256` 由 `azahar-round.sh` 在构建时写入并覆盖；手写 expect 可省略。
- `markers` 的 spec：整数 = 精确次数；字符串 `>=N`/`<=N`/`>N`/`<N`/`N`；`new` 默认 `>=1`、`retained` 默认 1、`gone`/`literals` 默认 0（以显式写出的值为准）。
- `ref_rounds` 留空时验证器自动找 evidence root 下最近的 `build-{-mhxx,-5game}-azahar-*` signed IPA；**0012 固定列 `["0018-ui","0018","0017","0016","0015-ui2","0015","0080"]`**（历史壳保留作为 profile/size 参考；回退 0018-ui）。
- `licenses` 可省略（默认 11 个 GPL/第三方文本）；`require_ref` 默认 true。
- `qa_focus` 会渲染到证据 README §6；`marker_notes` 渲染到 §4 下方。

## 复跑/归档命令

```bash
# 当前 0012
python3 launcher/tools/azahar/verify_uds_ipa.py --round 0012 --expect launcher/tools/azahar/rounds/0012.json --no-write
# L4-2 历史（显式 --expect；旧 base commit/T1 refs/evidence 保留）
python3 launcher/tools/azahar/verify_uds_ipa.py --round 0018-ui --expect launcher/tools/azahar/rounds/archive/l4-2/0018-ui.json --no-write
azahar-round.sh plan --expect launcher/tools/azahar/rounds/archive/l4-2/0016.json
# pre-consolidation 80-group 历史
python3 launcher/tools/azahar/verify_uds_ipa.py --round 0074 --expect launcher/tools/azahar/rounds/archive/pre-consolidation/0074.json --no-write
```

## 新增一轮（0013+）

1. gpu 交付新 group：`ios/zakuro-ios/patches/0013-<name>.patch` + GROUPS row 13 + T1_13 + T1 参考树（`/mnt/data/tmp/uds-0013-ref`）；`0001–0012` 不动。
2. 建 worktree（base=合并后 main）→ 复制 `rounds/0012.json` 为 `rounds/0013.json`：
   - `round`=0013、`base_commit`=合并后 main、`patch.{file,sha256,lines,total_groups,t1}` 换成 0013、`total_groups`=13；
   - `markers` 按 gpu L4-3 后新实际（当前 0012：new 27 / retained 17 / gone 71 / literals 1；新轮按 gpu 增删清单实核，不擅自放宽）；
   - `ref_rounds` = `["0012","0018-ui","0018","0017","0016","0015-ui2","0015","0080",…]`；`qa_focus` 按 gpu README 验收观察点；`marker_notes` 说明变化。
3. 本地 commit → `plan --expect rounds/0013.json`（不启 VM）→ `build --expect`（VM clean reset、strict 13/13、T1_13、verify OK、VM shutdown）→ 证据 `build-mhxx-azahar-0013/`。
4. `rounds/0013.json` 交 Lead 合并。

## 变体 round 标签（0012-ui 等；旧 0018-ui 历史同规则）

- 同一 patch group 的 UI-only/修复壳可在 round 上加 `-<variant>` 后缀：`rounds/0012-ui.json`（`round="0012-ui"`，base=UI 修复合并后 main，patch/GROUPS/T1 仍为 group 12/0012/T1_12）。
- 工具用**前 4 位 group 号**定位 patch/GROUPS/T1，用**完整 label**命名 task/证据/IPA（`task0012-l4-4`、`build-mhxx-azahar-0012-l4-4/`、`...-0012-l4-4-mhxx-signed.ipa`）；`--round 0012-ui` 与 `--expect ...` 均可。T1 ref 默认顺序：`uds-<full label>-ref`（如 `uds-0012-l4-4-ref`）→ `uds-<group>-ref`（`uds-0012-ref`）→ `-work`；也可 `--t1-ref-dir`。
- 旧写法 `0015-ui2.json`（round=0015 + `--expect` + 独立 evidence-dir/复制改名）已归档 `archive/l4-2/`，仍支持。

## 归档 / 历史

- `rounds/archive/l4-2/`：L4-2 阶段（0015–0018-ui；旧 15/18-group 方案）；只读证据；`--expect` 复跑；不再占用 0015–0018 编号（未来新 group 0015+ 可用）。
- `rounds/archive/pre-consolidation/`：pre-consolidation 80 组方案（0073–0080 + 旧 README；commit `c1fbe44`）。
- 旧证据/build（`build-mhxx-azahar-0015…0018-ui`、`build-mhxx-azahar-0080`、`build-5game-azahar-0073/0074` 等）全部保留只读；0018-ui（`aea92092…`）为 L4-2 回退壳。
