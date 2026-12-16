# Azahar round expect specs

`rounds/<NNNN>.json` 是 `verify_uds_ipa.py` 与 `azahar-round.sh build --expect` 的输入。

## 编号规则（2026-12-16 patch consolidation 之后）

- **`<NNNN>` = 当前 patch group 号（4 位）**，与 `ios/zakuro-ios/patches/<NNNN>-*.patch`、`GROUPS.md` 的 row NNNN、`T1_<NNNN>` 一一对应。
- 合并后共 **15** 个 group：`0001–0009` 原样 + `0010–0015` 六个功能大类（0010 protocol-foundation、0011 auth-identity-services、0012 azahar-l1-l3、0013 azahar-readiness-route、0014 azahar-clean-route-p1a、0015 frd-l4-1+dead-code cleanup）。
- **`0015.json`**：consolidated 全栈（新 UI + L4-1）基线；**后续 L4-2 从 `0016.json` 开始**（新 patch `0016-*.patch`、GROUPS row 16、T1_16）。
- **历史 0073–0080**（旧的 80 组编号方案）已归档到 `rounds/archive/pre-consolidation/`，不再作为默认可运行 expect；它们只对应 pre-consolidation 的 commit **`c1fbe44`** 与既有 evidence 目录（`build-*-azahar-0073…0080/`）。需要复跑归档样例时显式传 `--expect`（见下）。

## 最小字段（以 `0015.json` 为例）

```json
{
  "schema": 1,
  "round": "0015",
  "mode": "mhxx",
  "base_commit": "<合并 0010–0015 后的 main commit sha>",
  "patch": {
    "file": "ios/zakuro-ios/patches/0015-frd-l4-1.patch",
    "sha256": "<patch sha256>",
    "lines": 2127,
    "total_groups": 15,
    "t1": "<T1_15>"
  },
  "titles": ["0004000000197100"],
  "markers": {
    "new": { "<new marker>": ">=1" },
    "retained": { "<kept marker>": 1 },
    "gone": { "<removed marker>": 0 },
    "literals": { "connect success node=": 1 }
  },
  "ref_rounds": ["0080", "0079", "0078", "0077"],
  "profile": { "device_count": 2, "require_same_devices_as_ref": true },
  "qa_focus": ["QA bullet 1", "QA bullet 2"]
}
```

- `catalog_sha256`、`source_5game_catalog_sha256` 由 `azahar-round.sh` 在构建时写入并覆盖；手写 expect 可省略。
- `markers` 的 spec：整数 = 精确次数；字符串 `>=N`/`<=N`/`>N`/`<N`/`N`；`new` 默认 `>=1`、`retained` 默认 1、`gone`/`literals` 默认 0（以显式写出的值为准）。
- `ref_rounds` 留空时验证器自动找 evidence root 下最近的 `build-{-mhxx,-5game}-azahar-*` signed IPA；**0015+ 建议固定列 `["0080","0079","0078","0077"]`**（旧壳仍保留作为 profile/size 参考）。
- `licenses` 可省略（默认 11 个 GPL/第三方文本）；`require_ref` 默认 true。
- `qa_focus` 会渲染到证据 README §6；`marker_notes` 渲染到 §4 下方。
- 归档 expect 运行示例（仅当对应旧 evidence 存在）：
  `python3 launcher/tools/azahar/verify_uds_ipa.py --round 0074 --expect launcher/tools/azahar/rounds/archive/pre-consolidation/0074.json --no-write`

## 新增一轮（如 L4-2 → 0016）

1. gpu 交付新 group：`ios/zakuro-ios/patches/0016-<name>.patch` + GROUPS row 16 + T1_16 + T1 参考树（`/mnt/data/tmp/uds-0016-work`）。
2. 建 worktree（base=合并后 main）→ 复制 `rounds/0015.json` 为 `rounds/0016.json`：
   - `round`=0016、`base_commit`=合并后 main、`patch.{file,sha256,lines,total_groups,t1}` 换成 0016、`total_groups`=16；
   - `markers.new` = 0016 新增 trace；`gone` 加上 0016 移除的旧串；`retained` = 上一轮 `retained`+`new` 去掉已 `gone`（0015 的 `new` 20 项已有精确计数，可直接转 `retained`）；
   - `ref_rounds` = `["0015","0080",…]`；`qa_focus` 按 gpu README 验收观察点；`marker_notes` 说明变化。
3. 本地 commit → `plan --expect rounds/0016.json`（不启 VM）→ `build --expect`（VM clean reset、strict 16/16、T1_16、verify OK、VM shutdown）→ 证据 `build-mhxx-azahar-0016/`。
4. `rounds/0016.json` 交 Lead 合并。

## UI 变体 expect（不改基线 expect）

- `0015.json`：0015 consolidated 基线（base `906d211…`；保持不动，旧 `build-mhxx-azahar-0015/` 可继续 `verify --round 0015` 复跑）。
- `0015-ui2.json`：**派生** expect（同一 round 0015 / patch / T1_15 / markers），仅 `base_commit` 更新为 UI2 合并后 main（`50b4a17…`）+ `ui2_variant` 元数据；用于构建 `build-mhxx-azahar-0015-ui2/`（新 UI-v2/容量 8；lib 因 `room.rs` 改动变化，记录实际）。
- 复跑 UI2 证据：`python3 launcher/tools/azahar/verify_uds_ipa.py --round 0015 --expect launcher/tools/azahar/rounds/0015-ui2.json --no-write`；基线 0015 仍用 `rounds/0015.json`。

## 归档 / 历史

- `rounds/archive/pre-consolidation/`：`0073.json`–`0080.json` + 旧版 README（pre-consolidation 80 组方案，commit `c1fbe44`）；**不要**在 post-consolidation main 上按这些 expect 直接跑 `build`。
- 旧证据/build（`build-*-azahar-0073…0080/`、0079/0080 壳）保留只读，作为行为/尺寸参考。
