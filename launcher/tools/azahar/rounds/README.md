# Azahar round expect specs

`rounds/<NNNN>.json` 是 `verify_uds_ipa.py` 与 `azahar-round.sh build --expect` 的输入。`0073.json` / `0074.json` 是既有壳的回归样例（可 `--no-write` 复跑）。

## 最小字段

```json
{
  "schema": 1,
  "round": "0075",
  "mode": "mhxx",
  "base_commit": "<merged 0075 commit sha>",
  "patch": {
    "file": "ios/zakuro-ios/patches/0075-<name>.patch",
    "sha256": "<patch sha256>",
    "lines": 123,
    "total_groups": 75,
    "t1": "<T1_75>"
  },
  "titles": ["0004000000197100"],
  "markers": {
    "new": { "<new marker>": ">=1" },
    "retained": { "<kept marker>": 1 },
    "gone": { "<removed marker>": 0 },
    "literals": { "connect success node=": ">=1" }
  },
  "ref_rounds": ["0074", "0073", "0072"],
  "profile": { "device_count": 2, "require_same_devices_as_ref": true },
  "qa_focus": ["QA bullet 1", "QA bullet 2"]
}
```

- `catalog_sha256`、`source_5game_catalog_sha256` 由 `azahar-round.sh` 在构建时写入并覆盖；手写 expect 可省略。
- `markers` 的 spec：整数 = 精确次数；字符串 `>=N`/`<=N`/`>N`/`<N`/`N`；`new` 默认 `>=1`、`retained` 默认 1、`gone`/`literals` 默认 0（以显式写出的值为准）。
- `ref_rounds` 留空时验证器自动找 evidence root 下最近的 `build-{-mhxx,-5game}-azahar-*` signed IPA；`0075+` 建议列 `["0074","0073","0072"]` 以固定参考。先用 `--expect` 跑 `plan` 查看自动发现/报错。
- `licenses` 可省略（默认 11 个 GPL/第三方文本）；`require_ref` 默认 true。
- `qa_focus` 会渲染到证据 README §6；`marker_notes` 渲染到 §4 下方。

## 新增一轮

最快方式：用 CLI 生成/构建（构建时会把解析后的 expect 保存到 evidence/`expect.json`），随后把它复制为 `rounds/<round>.json` 固化：

```bash
cp /mnt/data/3ds2apple/verification-0.6.1/local-play/real-game/uds-trace/build-mhxx-azahar-0075/expect.json \
   launcher/tools/azahar/rounds/0075.json
```

或直接复制上轮 JSON 修改：
1. `round`/`base_commit`/`patch.{file,sha256,lines,total_groups,t1}` 换成本轮；
2. `markers.new` 换成本轮 gpu README 的新增 trace 标记；`markers.gone` 加上本轮移除的旧标记；`markers.retained` 保留仍应存在的标记（可直接从上一轮 `retained`+`new` 复制，排除已 `gone`）；
3. `titles`：mhxx 保持 `["0004000000197100"]`；5game 用 5 个 titleID；
4. `qa_focus` 按 gpu README 的验收观察点逐条写；
5. 先 `plan --expect rounds/0075.json`（不启 VM），再 `build --expect ...`。

## 已有样例

- `0073.json`：5-game，`markers.new`=7 个 0073 标记；`literals`：`connect success node=`=2、`network-176`=2、`network-176-already-seen`=1；参考 0072。
- `0074.json`：5-game，`markers.new`=6 个 0074 标记；`gone` 含 0073 deferred/withheld/fallback/extra/network-176 与 0072 deprecated；`literals`：`connect success node=`>=1；`marker_notes` 记录 0074 的 connect-success 字面量合并（1 次）原因。
