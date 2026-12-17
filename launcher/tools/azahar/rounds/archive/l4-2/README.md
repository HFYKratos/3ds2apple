# L4-2 rounds archive (0015–0018-ui)

> 归档时间：2026-12-17（L4-3 联机补丁整合：旧 0010–0018 + L4-3 → 0010-uds-protocol / 0011-uds-auth-identity-services / 0012-azahar-localplay，GROUPS 12、T1_12、`uds-0012-ref`）。
> 这些 expect 对应 **旧 15/18-group 方案**（0015–0018 为 L4-2 阶段及 UI 变体），**只用于复跑既有 evidence**；当前 main 的 patches 目录已无旧 0013–0018 patch（仅 git 历史与各自 `base_commit` 中保留），新构建请用 `rounds/0012.json`。
> 不删除本目录；不再占用 0015–0018 编号（未来新 group 0015+ 可用）。证据目录 `build-mhxx-azahar-0015…0018-ui/` 保留不变。

| expect | 说明 | base commit | T1 | T1 ref | 证据目录 |
|---|---|---|---|---|---|
| `0015.json` | 15-group consolidated 基线（新 UI + L4-1） | `906d211` | T1_15 `11921f37…` | `uds-0015-work`（旧 ref；无 `-ref`） | `build-mhxx-azahar-0015/` |
| `0015-ui2.json` | UI-v2/容量 8 派生（round=0015 + `--expect` + 独立 evidence-dir/改名） | `50b4a17` | T1_15 `11921f37…` | `uds-0015-work` | `build-mhxx-azahar-0015-ui2/` |
| `0016.json` | L4-2a wire 对齐 + golden pcap | `5f55f61` | T1_16 `cf16c743…` | `uds-0016-ref` | `build-mhxx-azahar-0016/` |
| `0017.json` | L4-2b 状态机收敛/scan/0x0010/Destroy node_info | `2e76c72` | T1_17 `8e20c4b3…` | `uds-0017-ref` | `build-mhxx-azahar-0017/` |
| `0018.json` | L4-2c early guest 0x88B6 sync（0017 W1a fix） | `caadc02` | T1_18 `97a99c7d…` | `uds-0018-ref` | `build-mhxx-azahar-0018/` |
| `0018-ui.json` | task-61 Nearby 容量刷新修复变体（round=0018-ui） | `a353dad` | T1_18 `97a99c7d…` | `uds-0018-ref` | `build-mhxx-azahar-0018-ui/` |

## 复跑（显式 `--expect`；零 VM）

```bash
# plan（校验旧 base 的 patches/GROUPS/T1；VM 不启动）
launcher/tools/azahar/azahar-round.sh plan --expect launcher/tools/azahar/rounds/archive/l4-2/0018-ui.json
# 校验既有 evidence
python3 launcher/tools/azahar/verify_uds_ipa.py --round 0018-ui --expect launcher/tools/azahar/rounds/archive/l4-2/0018-ui.json --no-write
python3 launcher/tools/azahar/verify_uds_ipa.py --round 0016 --expect launcher/tools/azahar/rounds/archive/l4-2/0016.json --no-write
```

- `0015-ui2` 的 evidence 目录/文件名是 `0015-ui2` 变体（expect round=0015；用 `--expect archive/l4-2/0015-ui2.json --evidence-dir .../build-mhxx-azahar-0015-ui2` 复跑，或直接看既有 `verify-uds.txt`）。
- 旧 patch 文件（`0015-frd-l4-1.patch`、`0016-azahar-l4-2a-wire.patch`、`0017-azahar-l4-2b-state-lifecycle.patch`、`0018-azahar-l4-2c-early-guest-sync.patch`）只在各自 `base_commit` 与 git 历史中；当前 main 的 `ios/zakuro-ios/patches/` 为 12 个新 patch。
- 回退壳：**0018-ui `aea92092004de0e4523b4a6b91960f8329411824e62674f8dbdb681f98d1917f` / 190,379,406 B**（L4-2 最后可用回退；证据未动）。
