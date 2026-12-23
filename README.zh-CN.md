<p align="center"><img src="docs/assets/readme-icon.png" width="128" alt="3ds2apple 图标"></p>

<h1 align="center">3ds2apple</h1>

<p align="center">
  <a href="README.md">EN</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.ja.md">日本語</a> · <a href="README.ko.md">한국어</a>
</p>

<p align="center">
  <a href="#下载"><b>下载</b></a> ·
  <a href="https://hfykratos.github.io/3ds2apple/zh/">官网</a> ·
  <a href="https://hfykratos.github.io/3ds2apple/zh/#localplay">本地联机</a> ·
  <a href="https://hfykratos.github.io/3ds2apple/zh/#faq">常见问题</a> ·
  <a href="https://hfykratos.github.io/3ds2apple/press/">媒体素材</a> ·
  <a href="https://github.com/HFYKratos/3ds2apple/releases">发布页</a> ·
  <a href="https://github.com/HFYKratos/3ds2apple/discussions">Discussions</a> ·
  <a href="CONTRIBUTING.md">参与贡献</a>
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPLv3-blue" alt="许可：GPL-3.0-or-later"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.6"><img src="https://img.shields.io/badge/release-v0.6.6-brightgreen" alt="最新版本：v0.6.6"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases/latest"><img src="https://img.shields.io/badge/platforms-iOS%2016%2B%20%C2%B7%20Windows%2010%2F11%20%C2%B7%20macOS%2013%2B%20%C2%B7%20Linux%20x86__64-blue" alt="平台：iOS 16+、Windows 10/11、macOS 13+、Linux x86_64"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases"><img src="https://img.shields.io/github/downloads/HFYKratos/3ds2apple/total?label=downloads" alt="GitHub 下载量"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/HFYKratos/3ds2apple/ci.yml?branch=main&label=CI" alt="CI 状态"></a>
</p>

**在 iPhone 和 iPad 上原生运行你自有的 Nintendo 3DS 游戏——提前编译为 ARM64，经 MoltenVK 使用 Metal，无 CPU JIT，也没有解释器兜底。**

> [!NOTE]
> 3ds2apple 是免费开源软件（0.6.1 起为 GPL-3.0-or-later；0.6.0 及以前为 Apache-2.0）。启动器与 App 不附带任何游戏、密钥或 BIOS：请用你自行拥有并导出的已解密 ROM 构建游戏库。

## 下载

<p align="center">
  <a href="https://github.com/HFYKratos/3ds2apple/releases/download/v0.6.6/3ds2apple-0.6.6-windows-x64.zip"><img src="https://img.shields.io/badge/Download-Windows%20x64-0078D6?style=for-the-badge&logo=windows&logoColor=white" alt="下载 Windows 启动器"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases/download/v0.6.6/3ds2apple-0.6.6-macos-universal.zip"><img src="https://img.shields.io/badge/Download-macOS%20universal-000000?style=for-the-badge&logo=apple&logoColor=white" alt="下载 macOS 启动器"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases/download/v0.6.6/3ds2apple-0.6.6-linux-x86_64.tar.gz"><img src="https://img.shields.io/badge/Download-Linux%20x64-FCC624?style=for-the-badge&logo=linux&logoColor=black" alt="下载 Linux 启动器"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases"><img src="https://img.shields.io/badge/All%20releases-GitHub-lightgrey?style=for-the-badge&logo=github&logoColor=white" alt="GitHub 全部发布"></a>
</p>

<details>
<summary><b>0.6.6 文件大小与 SHA-256</b></summary>

| 文件 | 大小 | SHA-256 |
|---|---:|---|
| `3ds2apple-0.6.6-windows-x64.zip` | 155,963,683 B (156.0 MB) | `24a993b7698898caa719e9eb40f8d3e86a583a5031dbc41273731c91222be750` |
| `3ds2apple-0.6.6-macos-universal.zip` | 6,742,721 B (6.7 MB) | `ae24a9fbbea40a1ee750a7a9a65abb62aa5b2f5ac20a78683f42177bdebd23ce` |
| `3ds2apple-0.6.6-linux-x86_64.tar.gz` | 206,673,696 B (206.7 MB) | `a84f22d2fc5d522338ace1fe4f852af0861965a105a52d8d018ab496a948e3ff` |

</details>

<p align="center"><sub><b>最新稳定版：v0.6.6</b>（2026-12-23）· Windows 10/11 启动器（已验证路径）· macOS 13+ 启动器（已验证路径；需 Xcode 15+ 与仓库检出）· Linux x86_64 启动器（已验证路径；内置本地 AOT 构建）· iOS App 由启动器使用你自己的 Apple ID 合成、签名并安装，因此没有单独的 iOS 下载。</sub></p>

<p align="center">
  <img src="docs/assets/hero.png" width="880" alt="3ds2apple 0.6.6 主视觉：沿用 0.6.4/0.6.3 iPhone 设置与布局截图，以及空库启动器截图，深色网格背景；不含游戏数据。">
</p>

## 3ds2apple 是什么？

3ds2apple 是面向自有 Nintendo 3DS 游戏的原生移植流水线，而不是模拟器 App。把你自行导出的已解密 ROM 导入 Windows、macOS 或 Linux 启动器：3dsrecomp 把游戏代码翻译成 C，本机 LLVM 或 Apple clang 工具链（Linux 启动器内置 3dsrecomp + LLVM/LLD 23.1.7）编译出 ARM64 `GamePack`，启动器再合成不含 ROM 的基础壳 IPA、用你自己的 Apple ID 签名安装，最后只把游戏数据推送到 App 的 Documents 目录。手机端由 Zakuro HLE 运行时直接执行这些原生代码，PICA200 GPU 路径经 MoltenVK 映射到 Metal——没有 CPU JIT，也没有解释器兜底。

一个 App 装下整个游戏库。**0.6.6** 新增来自 CoreMotion 设备运动的**三轴运动（重力 + 角速度，含 yaw）**——触控倾斜板仍为两轴倾斜——以及带 Add/Edit/Delete/Save 的游戏内金手指编辑器与对齐 Azahar 的金手指引擎，还有诊断导出（分享报告并在 `Documents/Diagnostics/` 保留副本）；**0.6.5** 在你自备 NFC 密钥文件后，为加密零售 amiibo 转储增加了完整读写（amiitool 兼容的 160 字节 `key_retail.bin` 格式文件，放到 `Documents/Amiibo/Keys/` 或从「文件」App 导入；密钥只留本地，绝不内置、不下载、不记录日志、不上传；无密钥时保留只读回退），并新增两轴倾斜（无 yaw）；**0.6.4** 带来了 Amiibo 页重写（写回与备份、恢复/格式化、无密钥只读零售转储）、独立的编辑 Cancel 与 16 个无障碍元素，以及皮肤 Quick 修复；**0.6.3** 带来铺满整窗的皮肤（含旋转自动隐藏/恢复）、对齐 Azahar 的屏幕布局（大屏幕比例滑杆与混合式 + 全局交换三槽几何）、GPU 皮肤屏幕滤镜，以及本地联机的加入方本地写回；**0.6.2** 的 Azahar 对齐默认按键与矢量按键、小屏默认右上、Hybrid 侧栏换位与手柄映射保持不变。启动器还可以导出便携 `.32a` 包或未签名单游戏 IPA、携带你自有的已解密 update/DLC 数据，并安全地自我更新。

**完整功能说明、截图、常见问题与限制都在官网：** [hfykratos.github.io/3ds2apple/zh/](https://hfykratos.github.io/3ds2apple/zh/) · [English](https://hfykratos.github.io/3ds2apple/)

## 核心亮点

- **原生 AOT，不是模拟器**——每款游戏静态重编译为 ARM64，经 Zakuro HLE 运行时直接执行；Metal（MoltenVK）绘制所有屏幕布局，每帧零屏幕回读。[为什么是原生 →](https://hfykratos.github.io/3ds2apple/zh/#why)
- **本地联机（实验性）继续完善**——加入方在握手时先在本机写回房间网络数据（每次加入/重连一次，观战者不变），取代旧的提前同步帧；两台真机验证主机/加入方双向加入与 40 秒以上大厅保持，以及通信切断 → Deauth → 重连。房间最多 8 人、自动开始隐藏失效候选等 0.6.2 改进保留。[本地联机 →](https://hfykratos.github.io/3ds2apple/zh/#localplay)
- **Azahar 对齐的按键与布局**——默认屏幕按键与矢量按键对齐 Azahar；屏幕布局预设现按 Azahar 几何：横屏居中、竖屏顶对齐、大屏幕比例 1–5（默认 2.25）、八个按当前比例计算的小屏幕位置、Single / Side by Side / Original / Portrait Default / Portrait Original 的换屏几何，以及 497.78×240 的混合式 + 全局交换三槽布局（仅左侧大屏可触）；小屏默认右上、Hybrid 侧栏换位与 Quick 安全区边距保留。[按键 →](https://hfykratos.github.io/3ds2apple/zh/#controls) · [布局 →](https://hfykratos.github.io/3ds2apple/zh/#layouts)
- **铺满整窗的皮肤与精确的编辑布局**——选中皮肤后铺满整窗（含刘海/灵动岛），背景、美术、命中区、屏幕、holes、触摸、控件、齿轮与编辑器使用同一整窗坐标；旋转进入皮肤方向自动隐藏 App 按键、转回自动恢复；内置预览与运行时同源；`screens[].filters` 由 GPU 应用（8 个颜色滤镜、每屏最多 12 个；不支持项告警并跳过，回读保留完整 Core Image 链）；编辑布局与运行时一致（Quick 锚点、夹取、D-pad 整组、锁定方向、16 个无障碍元素）；取消丢弃草稿并直接回到游戏，重置先确认，完成保存为自定义；打开暂停菜单时 App 控件与设置齿轮从无障碍树隐藏。皮肤模式下 App 的边距 Quick 存/读绘制在皮肤美术与命中帧之上；只要 App 自己绘制 Quick（锚点位置，或显示控件时的自定义位置），皮肤 SAVE/LOAD 标签即被抑制，Quick 不会重复显示。[功能 →](https://hfykratos.github.io/3ds2apple/zh/#features)
- **完整 New 3DS 按键与手柄映射**——6 种横屏、3 种竖屏预设加自定义矩形，可在游戏内编辑（编辑布局现按运行时位置并进入无障碍树）；自动 / Nintendo / Xbox 面键布局（自 0.6.2 起）、重置手柄映射、0–35% 死区、Cycle Layout、后台/断连释放输入与禁用系统手势；自备 DeltaSkin/ManicSkin 皮肤与 PNG 纹理包。[按键 →](https://hfykratos.github.io/3ds2apple/zh/#controls)
- **一个 App，整个游戏库**——每款选中的游戏都是同一已签名 App 内的 `GamePack`；多 GB ROM 通过窗口缓存流式读取。[功能 →](https://hfykratos.github.io/3ds2apple/zh/#features)
- **Amiibo：自备转储，也可自备密钥**——提供你自己的 NFC 密钥文件（amiitool 兼容的 160 字节 `key_retail.bin` 格式，放到 `Documents/Amiibo/Keys/` 或从「文件」App 导入）后，游戏内 Amiibo 页可读写加密零售转储：写入会在写前备份后以加密形式写回，支持恢复备份与格式化；没有密钥时保留只读回退。密钥只留在本地，绝不内置、不下载、不记录日志、不上传，可随时移除；App 不读取主机的系统 `keys.bin`，也不从硬件派生密钥。[功能 →](https://hfykratos.github.io/3ds2apple/zh/#features)
- **三轴运动（含 yaw）**——运动倾斜（Motion）页（默认关闭）现可为读取主机加速度计与陀螺仪的游戏提供来自 CoreMotion 设备运动的**三轴运动——重力 + 角速度，含 yaw**；**触控倾斜板**仍为两轴倾斜来源，灵敏度、死区、最大倾角与 X/Y 反转仅作用于触控倾斜板；本版本不提供重新校准（触控倾斜板松手自动回中；设备运动为原始三轴输入）。暂停、菜单、软键盘、编辑、切后台或离开游戏时运动输入归零；运动访问受系统“运动与健身”隐私设置约束，若权限被拒绝或无运动数据，输入保持为 0 且来源不会自动切换（请改用触控倾斜板；模拟器上设备运动不可用）。不记录、不上传原始传感器数据；手柄体感不在本版本范围内。[功能 →](https://hfykratos.github.io/3ds2apple/zh/#features)
- **图形、系统与扩展**——内部分辨率最高 8x、GPU 顶点着色、六个实验性渲染器开关、性能覆盖层；区域/语言/时钟/New 3DS 模式、摄像头图片与实时摄像头、端到端管理自备 Amiibo 转储的页面（列表与切换标签、写回前备份与恢复、格式化、已解密转储原子写回、自备密钥下加密零售转储的完整读写，以及无密钥只读回退）与自备金手指文件。[功能 →](https://hfykratos.github.io/3ds2apple/zh/#features)
- **可在设备上编辑的金手指**——游戏内「金手指」页显示当前运行游戏自备的 Citra/Azahar `.txt` 文件（`Documents/Cheats/<TITLEID>.txt`），现可在设备上添加、编辑、删除并保存：名称与代码必填、备注可选；非法代码行会保留并给出警告、但不会执行；删除金手指或离开未保存的编辑会先确认，导入与启用/禁用保留。金手指引擎在 Gateway 处理（条件、循环、偏移、增量、补丁等代码及相关形式）上对齐 Azahar；启动器负责导入、校验、替换与移除你的文件。金手指仍仅在游戏内管理、仅使用用户自备文件：不内置也不下载任何数据库，只保证数据修改类代码。[功能 →](https://hfykratos.github.io/3ds2apple/zh/#features)
- **诊断导出**——设置 → Debug → 诊断 → **导出诊断** 会把包含构建信息、运行时状态、运动状态与派生字段（两轴倾斜与三轴重力/角速度；未采样/暂停时为 0，实时值见日志）与应用日志的报告保存到 `Documents/Diagnostics/`，随后打开分享面板。报告绝不包含原始传感器数据流、NFC 密钥字节、Apple ID、UDID 或设备序列号。[功能 →](https://hfykratos.github.io/3ds2apple/zh/#features)
- **构建、更新与 DLC**——导出便携 `.32a` 或未签名单游戏 IPA（可携带已解密 update/DLC 数据）；导入已解密 CIA/更新/DLC；重复构建复用已编译对象；启动器自更新带大小/SHA-256 校验与回滚。[功能 →](https://hfykratos.github.io/3ds2apple/zh/#features)
- **开源，GPLv3**——源码与构建说明在本仓库；Azahar/Citra 来源的本地无线代码、Azahar 触控默认布局与按键组件、Azahar 屏幕布局规则、Azahar HID/运动与 Azahar/Citra 金手指引擎行为参考及其它第三方组件记录于 `NOTICE` 与 `THIRD_PARTY_LICENSES.md`。[深入一点 →](https://hfykratos.github.io/3ds2apple/zh/#under-the-hood)
## 快速开始

1. **下载并启动对应电脑的启动器**。Windows、macOS 与 Linux 三个桌面启动器均为已验证路径；macOS 启动器需要 macOS 13+、已登录你自己 Apple ID 的 Xcode 15+、Apple clang、`xcodegen`，以及带有已构建辅助工具的仓库检出（发行版 `.app` 不内置本地 AOT 工具链）。各平台细节见[官网](https://hfykratos.github.io/3ds2apple/zh/#start)。
2. **导入你自有的已解密 ROM**（或准备好的 `.32a` 包），选择游戏并按 **Deploy**。启动器编译 GamePack、合成不含 ROM 的 App 并用你的 Apple ID 签名、通过 USB 安装，然后只推送游戏数据。免费 Apple ID 每台设备限 3 个 App、约 7 天签名——再次 Deploy 即可续期。
3. **打开 App 开始游玩**。再次 Deploy 可增删游戏；已推送的数据与存档会保留。签名、更新、存档、性能与排障见[常见问题](https://hfykratos.github.io/3ds2apple/zh/#faq)，仍属实验性的功能见[限制](https://hfykratos.github.io/3ds2apple/zh/#limits)。

## 平台支持

| 平台 | 状态 | 说明 |
|---|---|---|
| iOS 16+（iPhone/iPad） | 运行合成后的 App | 原生 ARM64 AOT，经 MoltenVK 使用 Metal；无 CPU JIT 或解释器；无单独 iOS 下载 |
| Windows 10/11 x64 | 已验证路径 | C#/Avalonia 启动器；内置本地 AOT 工具链与官方 Impactor；感知设备的增量部署 |
| macOS 13+（Intel + Apple 芯片） | 已验证路径 | SwiftUI 启动器；Apple clang、已登录你自己 Apple ID 的 Xcode 15+ 自动签名与 `devicectl`、`xcodegen`；未公证（macOS 13/14：右键 →「打开」；macOS 15+：系统设置 → 隐私与安全性 → 仍要打开）；需要仓库检出与已构建辅助工具——发行版 `.app` 不内置本地 AOT 工具链 |
| Linux x86_64 | 已验证路径 | 共享 Avalonia 启动器；内置 3dsrecomp + LLVM/LLD 23.1.7、plumesign-linux 与 devpush；需 X11 或 Wayland 与 `usbmuxd` |

## 法律与限制

3ds2apple 自 0.6.1 起以 **GPL-3.0-or-later** 许可发布。**0.6.0 及更早版本为 Apache-2.0**；原始许可保留在不可变的 tag 与发布资产中，Apache-2.0 文本保存于 [`licenses/Apache-2.0.txt`](licenses/Apache-2.0.txt)。启动器与 App **不包含任何 Nintendo ROM、解密密钥、BIOS、系统文件、游戏资源或游戏画面截图**，也不提供 ROM 下载或盗版支持。请仅使用你合法拥有并自行导出的游戏。3ds2apple 与 Nintendo 或 Apple 无关联、未获其赞助或背书。

部分游戏可能无法启动或运行缓慢；本地联机为实验性功能，需要设备在同一网络中可互相访问；渲染器开关为实验性。macOS 启动器需要 macOS 13+、已登录你自己 Apple ID 的 Xcode 15+、Apple clang、`xcodegen` 以及带有已构建辅助工具的仓库检出；其发行版 `.app` 未公证（macOS 13/14：首次启动请右键 →「打开」；macOS 15+：系统设置 → 隐私与安全性 → 仍要打开），且不内置本地 AOT 工具链。构建辅助工具（`libzakuro_ios.a`、`3ds2apple-pack`、`devpush`；以 checkout 方式使用 3dsrecomp 时也包括它）需要 Rust/cargo（`libzakuro_ios.a` 还需 `aarch64-apple-ios` target）；若已有预编译二进制，Deploy 本身不需要 cargo（见 [`scripts/README.md`](scripts/README.md) 的 Requirements）。Hybrid 与 Large 布局下，屏幕上的虚拟按键可能覆盖侧栏屏幕——可用 Edit layout 或改用 Single/Side/Original；手柄兼容性可能因控制器而异。选中的皮肤按整窗绘制；皮肤激活时由皮肤布局接管（预设、比例与「交换上下屏」不覆盖它）；不支持的皮肤滤镜在 GPU 路径跳过并告警，回读仍保留完整链。皮肤模式下，App 的边距 Quick 按键绘制在皮肤美术之上，且只要 App 自己绘制 Quick，皮肤 SAVE/LOAD 标签即被抑制；只有无锚点的自定义 Quick 且控件隐藏时才由皮肤标签接管。Amiibo 标签从 Documents/Amiibo 中你自备的 540 字节 .bin 加载。提供你自己的 NFC 密钥文件——amiitool 兼容的 160 字节 `key_retail.bin` 格式，放到 `Documents/Amiibo/Keys/`（或从「文件」App 导入）——后，加密零售转储可在写前备份后以加密形式读写，并支持恢复备份与格式化；没有密钥时保持只读（可看到角色；写入只留本次会话内存、不落盘）。密钥只留本地，绝不内置、不下载、不记录日志、不上传；App 不读取主机的系统 `keys.bin`，也不从硬件派生密钥。错 key 或损坏的转储会直接报错，而不会静默回退为只读。请仅使用你合法拥有的密钥与转储。对已解密转储的游戏写入会在 flush 时写回已加载的 .bin，写回前先备份到 Documents/Amiibo/Backups。运动默认关闭；Device motion 通过 CoreMotion 为读取主机加速度计与陀螺仪的游戏提供原始三轴运动输入（重力 + 角速度，含 yaw），触控倾斜板仍为两轴倾斜，灵敏度、死区、最大倾角与 X/Y 反转仅作用于触控倾斜板；本版本不提供重新校准（触控倾斜板松手自动回中；设备运动为原始输入）。暂停、菜单、软键盘、编辑、切后台或离开游戏时运动输入归零；不记录、不上传原始运动数据；若权限被拒绝或无运动数据，输入保持为 0 且来源不会自动切换（模拟器上设备运动不可用）；手柄体感不在本版本范围内。本版本未验证任何具体游戏的三轴运动行为。金手指为用户自备的 Citra/Azahar `.txt` 文件，仅在游戏内菜单管理（不内置也不下载数据库；只保证数据修改类代码；改写游戏代码的代码可能拖慢 AOT 构建）；诊断导出只在 `Documents/Diagnostics/` 写入本地报告，由你主动选择分享。依赖某项功能前，请阅读完整的[限制](https://hfykratos.github.io/3ds2apple/zh/#limits)与[常见问题](https://hfykratos.github.io/3ds2apple/zh/#faq)。

iOS App 与各启动器的 About 页及版权字段均声明 0.6.1 起为 GPL-3.0-or-later（0.6.0 及以前为 Apache-2.0），并链接合规记录。

**许可与合规：** [LICENSE](LICENSE) · [NOTICE](NOTICE) · [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md)（GPLv3 合规与 Azahar/Citra 署名）· [THIRD_PARTY.md](THIRD_PARTY.md) · [licenses/Apache-2.0.txt](licenses/Apache-2.0.txt)。

## 链接

[官网](https://hfykratos.github.io/3ds2apple/zh/) · [媒体素材](https://hfykratos.github.io/3ds2apple/press/) · [发布页](https://github.com/HFYKratos/3ds2apple/releases) · [v0.6.6 发布说明](https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.6) · [常见问题](https://hfykratos.github.io/3ds2apple/zh/#faq) · [Discussions](https://github.com/HFYKratos/3ds2apple/discussions) · [Issues](https://github.com/HFYKratos/3ds2apple/issues) · [参与贡献](CONTRIBUTING.md) · [发布策略](CONTRIBUTING.md#release-policy) · [源码](https://github.com/HFYKratos/3ds2apple)

<sub>基于开源工作：Zakuro、3dsrecomp、MoltenVK、Impactor、apple-codesign、pocket-native、Azahar Emulator 与 Citra Emulator Project（NWM_UDS 本地无线实现及相关服务 stub 翻译、Android 触控参考数据、屏幕布局规则与按键组件按 GPL-3.0-or-later 实现）、LLVM。感谢所有在真机上测试构建的人。</sub>
