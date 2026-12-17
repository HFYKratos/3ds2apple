#!/usr/bin/env python3
"""Render evidence manifests + README for an Azahar diag round.

Usage: render_evidence.py <evidence-dir> <task-dir>
Reads expect.json, verify-uds.txt, profile-summary.txt, vm-shutdown.txt,
pack-source-hashes.txt, GameCatalog.json, and kv.txt (KEY=VALUE from VM stage).
Writes game-pack-manifest.txt and README.md into the evidence dir.
"""
import json
import pathlib
import re
import sys
import time

BT = chr(96)


def main():
    evid = pathlib.Path(sys.argv[1])
    task = pathlib.Path(sys.argv[2])
    exp = json.loads((evid / "expect.json").read_text(encoding="utf-8"))
    kv = {}
    kv_path = task / "kv.txt"
    t1ref = ""
    if kv_path.is_file():
        for line in kv_path.read_text(encoding="utf-8").splitlines():
            if "=" in line:
                k, v = line.split("=", 1)
                kv[k] = v
    if not kv.get("T1_REF_STATUS") and (task / "t1-ref.txt").is_file():
        t1ref = (task / "t1-ref.txt").read_text(encoding="utf-8").strip()
    kv.setdefault("T1_REF_STATUS", t1ref or "unavailable")
    verify_txt = (evid / "verify-uds.txt").read_text(encoding="utf-8") if (evid / "verify-uds.txt").is_file() else ""
    profile = (evid / "profile-summary.txt").read_text(encoding="utf-8").strip() if (evid / "profile-summary.txt").is_file() else ""
    shutdown = (evid / "vm-shutdown.txt").read_text(encoding="utf-8").strip() if (evid / "vm-shutdown.txt").is_file() else "VM kept running (--keep-vm)"

    # ---- game-pack-manifest.txt
    hashfile = evid / "pack-source-hashes.txt"
    cat = json.loads((evid / "GameCatalog.json").read_text(encoding="utf-8"))
    hashes = {}
    if hashfile.is_file():
        for line in hashfile.read_text(encoding="utf-8").splitlines():
            parts = line.split(None, 1)
            if len(parts) == 2 and re.fullmatch(r"[0-9a-f]{64}", parts[0].strip()):
                hashes[parts[1].strip()] = parts[0].strip()
    round_id = exp["round"]
    ver = str(exp.get("version", "0.6.1"))
    round_num = round_id.split("-", 1)[0]  # variant labels like 0018-ui use group 18
    mode = exp["mode"]
    label = "mhxx" if mode == "mhxx" else "5game"
    mlines = [
        "name=3ds2apple-qa-%s-azahar-%s-%s" % (ver, round_id, label),
        "version=" + ver,
        "mode=" + mode,
        "packages=%d" % len(cat.get("games", [])),
        "catalog=GameCatalog.json",
        "catalog_sha256=" + hashes.get("GameCatalog.json", ""),
        "source_assets=VM ~/task65-assets (task-65 packs/covers; catalog filtered to selected titles)",
        "pack_build=%s clean-reset VM build; packs are unchanged task-65 assets" % round_id,
    ]
    for g in cat.get("games", []):
        tid = g["titleID"]
        pack = "Frameworks/GamePack-%s.dylib" % tid
        cover = "Covers/%s.png" % tid
        mlines += [
            "package_%s_pack_file=%s" % (tid, pack),
            "package_%s_pack_sha256=%s" % (tid, hashes.get(pack, "")),
            "package_%s_cover_file=%s" % (tid, cover),
            "package_%s_cover_sha256=%s" % (tid, hashes.get(cover, "")),
        ]
    (evid / "game-pack-manifest.txt").write_text(chr(10).join(mlines) + chr(10), encoding="utf-8")

    # ---- README.md
    titles = exp.get("titles", [])
    patch = exp.get("patch", {})
    src_commit = exp.get("base_commit", "")
    total = patch.get("total_groups", "?")
    audit = ""
    start = verify_txt.find("-- marker audit")
    end = verify_txt.find("-- GamePack / cover audit")
    if start >= 0 and end > start:
        audit = verify_txt[start:end].strip()
    qa = exp.get("qa_focus") or []
    notes = exp.get("marker_notes") or []
    mode_note = (
        "本壳为 **MHXX-only**（仅注入 1 个游戏 " + BT + "0004000000197100" + BT + " 的 GamePack/Catalog/Cover，其余 0；用于快速迭代；最终发布门/正式 QA 仍可用 5-game/正式壳）"
        if mode == "mhxx"
        else "本壳为 **5-game** diag 壳（task-65 五游戏资产）"
    )
    L = []
    A = L.append
    A("# %s Azahar L3 + %s %s diag shell（clean strict %s/%s）" % (ver, round_id, "MHXX-only" if mode == "mhxx" else "5-game", total, total))
    A("")
    A("> %s · launcher · base **main " % (exp.get("date_utc") or time.strftime("%Y-%m-%d", time.gmtime())) + BT + "%s" % src_commit[:7] + BT + "**（" + round_id + (" UI 变体 base" if "-" in round_id else " 合并后 main") + "）· signed IPA 交 qa")
    A("")
    A("## 1. 来源与构建输入")
    A("")
    A("- **base**：" + BT + "%s" % src_commit + BT)
    A("- **patch**：" + BT + "%s" % patch.get("file", "?") + BT + "，%s 行，sha256 " % patch.get("lines", "?") + BT + "%s" % patch.get("sha256", "?") + BT + "；GROUPS row %s；T1_%s=%s。" % (total, round_num, patch.get("t1", "?")))
    A("- **mode**：%s" % mode_note)
    A("- **VM build tree**：" + BT + "~/vm-build/zakuro-0029" + BT + " 先 clean reset（" + BT + "git reset --hard -q HEAD && git clean -fdq" + BT + "）；R " + BT + "~/task35/R" + BT + " 切到 base；" + BT + "ZAKURO_STRICT_PATCHES=1" + BT + "。")
    A("")
    A("## 2. 构建与签名结果")
    A("")
    A("| 项 | 结果 |")
    A("|---|---|")
    A("| strict patch apply | **" + BT + "%s" % kv.get("STRICT_LINE", "?") + BT + "** |")
    A("| static lib | " + BT + "build/ios/libzakuro_ios.a" + BT + " **%s B / sha256 " % kv.get("LIB_BYTES", "?") + BT + "%s" % kv.get("LIB_SHA256", "?") + BT + "** |")
    A("| diag app | " + BT + "scripts/build-ios-app.sh --diag-local-play --keep-project" + BT + "（Xcode 26.6）；注入 %d 个游戏（" % len(titles) + BT + "%s" % ", ".join(titles) + BT + "）+ GPL 文件；" + BT + "NSBonjourServices" + BT + " 仅 " + BT + "_3ds2apple-ldn._tcp" + BT + " |")
    A("| package | %d GamePack(s) + catalog + covers + GPL 文件 + MoltenVK 4,822,128 B；ROM-free |" % len(titles))
    A("| sign | host " + BT + "plumesign-linux-x86_64 sign --apple-id --custom-identifier com.kratos.3ds2apple" + BT + "；**SIGN_EXIT=0** |")
    A("| profile | %s |" % profile.replace(chr(10), "<br>"))
    A("| VM | %s |" % shutdown.replace(chr(10), "<br>"))
    A("")
    A("## 3. 产物")
    A("")
    A("| 项 | 文件 | 大小 | sha256 |")
    A("|---|---|---:|---|")
    A("| unsigned | " + BT + "%s" % kv.get("UNSIGNED_IPA", "").split("/")[-1] + BT + " | %s | " % kv.get("UNSIGNED_BYTES", "?") + BT + "%s" % kv.get("UNSIGNED_SHA256", "?") + BT + " |")
    A("| **signed** | **" + BT + "%s" % kv.get("SIGNED_IPA", "").split("/")[-1] + BT + "** | **%s** | **" % kv.get("SIGNED_BYTES", "?") + BT + "%s" % kv.get("SIGNED_SHA256", "?") + BT + "** |")
    A("")
    A("- **未安装设备**；不锁机、不碰手机、不 tag/Release/上传。")
    A("")
    A("## 4. strings 自检（" + BT + "verify-uds.txt" + BT + "，最终 signed IPA 二进制）")
    A("")
    A(BT * 3 + "text")
    A(audit if audit else "(see verify-uds.txt)")
    A(BT * 3)
    A("")
    if notes:
        for n in notes:
            A("- " + n)
        A("")
    A("## 5. 验证口径（" + BT + "verify-uds.txt" + BT + " 末尾 " + BT + "VERIFY_OK True" + BT + "）")
    A("")
    A("1. **源资产一致（unsigned IPA）**：所选 %d 个 GamePack/cover 与 task-65 源资产逐字节一致；" % len(titles) + BT + "GameCatalog.json" + BT + " 只含所选 titleID，条目与参考 5-game catalog 一致，sha256 " + BT + "%s" % exp.get("catalog_sha256", "?") + BT + "。")
    A("2. **嵌套签名结构与内容**：unsigned 无 " + BT + "LC_CODE_SIGNATURE" + BT + "、signed 有；对 main binary、所选 GamePacks、MoltenVK 逐 section 比较，所有有文件内容的 section 逐字节一致（跳过 zerofill）。")
    A("3. **与参考轮交叉核对**：所选 packs 与 MoltenVK 的 signed 大小与参考 signed IPA 同名项一致（" + BT + "ref_rounds=%s" % (exp.get("ref_rounds") or "auto") + BT + "）；重签 sig 字节不同 → sha 变化属正常。")
    A("4. **MoltenVK**：unsigned = 4,822,128 B / sha256 " + BT + "6cd58884…" + BT + " pinned；signed = 4,868,208 B（重签 sha 每次变）；" + BT + "_CodeSignature/CodeResources" + BT + " 存在。")
    A("5. **主二进制**：unsigned→signed 仅增加签名段；存储 section 逐字节一致；" + BT + "LC_CODE_SIGNATURE" + BT + " 有。")
    A("6. **许可文本**：11 个 GPL/第三方文本在 unsigned==signed 且与 build base " + BT + "%s" % src_commit[:7] + BT + " 逐字节一致。")
    A("7. **Info/profile/签名**：bundle id / " + ver + " build 1 / " + BT + "ThreeDS2ApplePackageVersion=" + ver + BT + " / " + BT + "NSBonjourServices" + BT + " 仅 " + BT + "_3ds2apple-ldn._tcp" + BT + "；profile device_count=2 且与参考轮同设备集、" + BT + "get-task-allow=true" + BT + "；" + BT + "CodeResources" + BT + "/" + BT + "embedded.mobileprovision" + BT + " 仅 signed 有。")
    A("8. " + BT + "verify-uds.txt" + BT + " 末尾 **" + BT + "VERIFY_OK True" + BT + "**；" + BT + "verify_uds_ipa.py" + BT + " 可复跑。")
    A("")
    A("### T1 / VM base 说明")
    A("- T1_%s=" % round_num + BT + "%s" % patch.get("t1", "") + BT + "；T1 reference 检查：" + BT + "%s" % kv.get("T1_REF_STATUS", "unavailable") + BT + "。")
    A("- VM build tree base " + BT + "e2bcc32" + BT + " 自带 " + BT + "crates/zakuro-room-host-tests/" + BT + "（3 文件）+ 对应 Cargo.toml/lock 成员，故 VM clean-patch tree 与 gpu T1 tree 仅差该 crate/Cargo 文件（其余 blob 全同）；VM 上另做了 " + BT + "uds.rs" + BT + " blob == patch after-prefix 校验；构建脚本后续还会复制 " + BT + "crates/zakuro-ios" + BT + "、pin Cargo.lock/Cargo.toml。")
    A("")
    A("## 6. 给 qa 的测试要点")
    A("")
    if qa:
        for i, q in enumerate(qa, 1):
            A("%d. %s" % (i, q))
    else:
        A("1. host-alone 不回归；fast-fresh 观察新增 trace 标记与 A/B 行为。")
    A("")
    A("- 回退：此前各轮 signed 壳在同级 " + BT + "build-*-azahar-<older>/" + BT + "；A/B Documents 保留。")
    A("")
    A("## 7. 证据文件")
    A("")
    A("- " + BT + "%s" % kv.get("SIGNED_IPA", "").split("/")[-1] + BT + " / " + BT + "%s" % kv.get("UNSIGNED_IPA", "").split("/")[-1] + BT + " — signed / unsigned 壳。")
    A("- " + BT + "verify-uds.txt" + BT + "、" + BT + "verify-precheck.txt" + BT + "、" + BT + "verify_uds_ipa.py" + BT + "、" + BT + "render_evidence.py" + BT + "、" + BT + "expect.json" + BT + "、" + BT + "profile-summary.txt" + BT + "、" + BT + "sha256.txt" + BT + "、" + BT + "sha256-unsigned.txt" + BT + "、" + BT + "manifest.json" + BT + "、" + BT + "GameCatalog.json" + BT + "、" + BT + "game-pack-manifest.txt" + BT + "、" + BT + "pack-source-hashes.txt" + BT + "。")
    A("- " + BT + "%s-zakuro-build.log" % round_id + BT + "、" + BT + "%s-diag-build.log" % round_id + BT + "、" + BT + "%s-package.log" % round_id + BT + "、" + BT + "sign.log" + BT + "、" + BT + "vm-stage.log" + BT + "、" + BT + "vm-shutdown.txt" + BT + "。")
    A("- " + BT + "README.md" + BT + "、" + BT + "LICENSE" + BT + "、" + BT + "NOTICE" + BT + "、" + BT + "THIRD_PARTY.md" + BT + "、" + BT + "THIRD_PARTY_LICENSES.md" + BT + "、" + BT + "licenses/" + BT + "（与 base %s 一致）。" % src_commit[:7])
    A("")
    A("## 8. 复跑命令")
    A("")
    A(BT * 3 + "bash")
    A("cd /home/kratos/project/3ds2apple")
    A("launcher/tools/azahar/azahar-round.sh verify --round %s" % round_id)
    A(BT * 3)
    A("")
    (evid / "README.md").write_text(chr(10).join(L) + chr(10), encoding="utf-8")
    print("rendered README.md + game-pack-manifest.txt in", evid)


if __name__ == "__main__":
    main()
