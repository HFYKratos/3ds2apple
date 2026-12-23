<p align="center"><img src="docs/assets/readme-icon.png" width="128" alt="3ds2apple 아이콘"></p>

<h1 align="center">3ds2apple</h1>

<p align="center">
  <a href="README.md">EN</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.ja.md">日本語</a> · <a href="README.ko.md">한국어</a>
</p>

<p align="center">
  <a href="#다운로드"><b>다운로드</b></a> ·
  <a href="https://hfykratos.github.io/3ds2apple/">공식 사이트</a> ·
  <a href="https://hfykratos.github.io/3ds2apple/#localplay">로컬 플레이</a> ·
  <a href="https://hfykratos.github.io/3ds2apple/#faq">FAQ</a> ·
  <a href="https://hfykratos.github.io/3ds2apple/press/">프레스 키트</a> ·
  <a href="https://github.com/HFYKratos/3ds2apple/releases">릴리스</a> ·
  <a href="https://github.com/HFYKratos/3ds2apple/discussions">Discussions</a> ·
  <a href="CONTRIBUTING.md">기여하기</a>
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPLv3-blue" alt="라이선스: GPL-3.0-or-later"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.6"><img src="https://img.shields.io/badge/release-v0.6.6-brightgreen" alt="최신 릴리스: v0.6.6"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases/latest"><img src="https://img.shields.io/badge/platforms-iOS%2016%2B%20%C2%B7%20Windows%2010%2F11%20%C2%B7%20macOS%2013%2B%20%C2%B7%20Linux%20x86__64-blue" alt="Platforms: iOS 16+, Windows 10/11, macOS 13+, Linux x86_64"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases"><img src="https://img.shields.io/github/downloads/HFYKratos/3ds2apple/total?label=downloads" alt="GitHub 다운로드"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/HFYKratos/3ds2apple/ci.yml?branch=main&label=CI" alt="CI 상태"></a>
</p>

> [!NOTE]
> 이 문서는 커뮤니티 번역입니다. 기준은 영어판 [README.md](README.md)이며, 내용이 다를 경우 영어판이 우선합니다.

**직접 소유한 Nintendo 3DS 게임을 iPhone과 iPad에서 네이티브로 실행 — AOT 컴파일된 ARM64, MoltenVK를 통한 Metal, CPU JIT 없음, 인터프리터 폴백 없음.**

> [!NOTE]
> 3ds2apple은 무료 오픈 소스 소프트웨어입니다(0.6.1부터 GPL-3.0-or-later, 0.6.0 이전은 Apache-2.0). 런처와 앱에는 게임, 키, BIOS가 전혀 포함되지 않습니다. 직접 소유하고 직접 덤프한 복호화 ROM으로 게임 라이브러리를 구성하세요.

## 다운로드

<p align="center">
  <a href="https://github.com/HFYKratos/3ds2apple/releases/download/v0.6.6/3ds2apple-0.6.6-windows-x64.zip"><img src="https://img.shields.io/badge/Download-Windows%20x64-0078D6?style=for-the-badge&logo=windows&logoColor=white" alt="Windows 런처 다운로드"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases/download/v0.6.6/3ds2apple-0.6.6-macos-universal.zip"><img src="https://img.shields.io/badge/Download-macOS%20universal-000000?style=for-the-badge&logo=apple&logoColor=white" alt="macOS 런처 다운로드"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases/download/v0.6.6/3ds2apple-0.6.6-linux-x86_64.tar.gz"><img src="https://img.shields.io/badge/Download-Linux%20x64-FCC624?style=for-the-badge&logo=linux&logoColor=black" alt="Linux 런처 다운로드"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases"><img src="https://img.shields.io/badge/All%20releases-GitHub-lightgrey?style=for-the-badge&logo=github&logoColor=white" alt="GitHub의 모든 릴리스"></a>
</p>

<details>
<summary><b>0.6.6 파일 크기와 SHA-256</b></summary>

| 파일 | 크기 | SHA-256 |
|---|---:|---|
| `3ds2apple-0.6.6-windows-x64.zip` | 155,963,683 B (156.0 MB) | `24a993b7698898caa719e9eb40f8d3e86a583a5031dbc41273731c91222be750` |
| `3ds2apple-0.6.6-macos-universal.zip` | 6,742,721 B (6.7 MB) | `ae24a9fbbea40a1ee750a7a9a65abb62aa5b2f5ac20a78683f42177bdebd23ce` |
| `3ds2apple-0.6.6-linux-x86_64.tar.gz` | 206,673,696 B (206.7 MB) | `a84f22d2fc5d522338ace1fe4f852af0861965a105a52d8d018ab496a948e3ff` |

</details>

<p align="center"><sub><b>최신 안정 릴리스: v0.6.6</b>(2026-12-23) · Windows 10/11 런처(검증된 경로) · macOS 13+ 런처(검증된 경로; Xcode 15+와 체크아웃 필요) · Linux x86_64 런처(검증된 경로; 로컬 AOT 빌드 포함) · iOS 앱은 런처가 사용자의 Apple ID로 구성·서명·설치하므로 별도의 iOS 다운로드는 없습니다.</sub></p>

<p align="center">
  <img src="docs/assets/hero.png" width="880" alt="3ds2apple 0.6.6 hero image: retained 0.6.4/0.6.3 iPhone Settings and Layout captures with an empty-library Windows launcher capture on a dark grid; no game data.">
</p>

## 3ds2apple이란?

3ds2apple은 직접 소유한 Nintendo 3DS 게임을 위한 네이티브 포팅 파이프라인이며 에뮬레이터 앱이 아닙니다. 직접 덤프한 복호화 ROM을 Windows, macOS 또는 Linux 런처로 가져오면 3dsrecomp가 게임을 C로 변환하고, 로컬 LLVM 또는 Apple clang 툴체인(Linux 런처는 내장 3dsrecomp + LLVM/LLD 23.1.7)이 ARM64 `GamePack`을 빌드합니다. 런처는 ROM이 없는 베이스 IPA를 구성해 사용자의 Apple ID로 서명·설치한 뒤 게임 데이터만 앱의 Documents 폴더로 푸시합니다. 휴대폰에서는 Zakuro HLE 런타임이 그 네이티브 코드를 직접 실행하고 MoltenVK가 PICA200 GPU 경로를 Metal로 변환합니다 — CPU JIT도, 인터프리터 폴백도 없습니다.

하나의 앱에 라이브러리 전체를 담습니다. **0.6.6**은 CoreMotion 기기 모션에서 **3축 모션(중력 + 각속도, yaw 포함)**을 추가합니다 — 터치 틸트 패드는 계속 2축 기울기입니다 — 그리고 Add/Edit/Delete/Save가 있는 게임 내 치트 편집기와 Azahar에 맞춘 치트 엔진, 진단 내보내기(보고서를 공유하고 `Documents/Diagnostics/`에 사본 저장)를 추가합니다. **0.6.5**는 자신이 준비한 NFC 키 파일(amiitool 호환 160바이트 `key_retail.bin` 형식 키를 `Documents/Amiibo/Keys/`에 두거나 파일 App에서 가져오기)이 있으면 암호화된 소매 amiibo 덤프를 완전히 읽고 쓸 수 있게 했으며 2축 기울기(yaw 없음)를 추가했습니다. 키는 기기에만 남고 번들·다운로드·로그 기록·업로드되지 않으며 언제든 제거할 수 있습니다. 키가 없으면 읽기 전용 폴백이 유지됩니다. **0.6.4**는 게임 내 Amiibo 페이지 개선(쓰기 전 백업, 복원/포맷, 암호화된 소매 덤프의 키 없는 읽기 전용 제공), Edit layout에 별도의 Cancel 버튼과 16개 접근성 요소 추가, 일시정지 메뉴가 열려 있을 때 앱 컨트롤의 접근성 숨김, 스킨 Quick 버튼 중복 제거를 제공했습니다. **0.6.3**은 창 전체를 채우는 스킨(회전 시 자동 숨김·복귀 포함), Azahar에 맞춘 화면 레이아웃(큰 화면 비율 슬라이더와 Hybrid + 전체 교체 3슬롯 형상), GPU 스킨 필터, 로컬 플레이의 참가자 로컬 쓰기 되돌림을 추가했습니다. **0.6.2**의 Azahar 기본 온스크린 컨트롤과 벡터 버튼, 작은 화면 오른쪽 위 기본값, Hybrid 사이드바 교체, 게임패드 매핑은 유지됩니다. 런처는 포터블 `.32a` 패키지나 서명되지 않은 싱글 게임 IPA를 내보내고, 직접 복호화한 update/DLC 데이터를 함께 담을 수 있으며, 안전하게 자체 업데이트합니다.

**전체 기능 설명, 스크린샷, FAQ, 제한 사항은 공식 사이트에서 확인하세요:** [hfykratos.github.io/3ds2apple](https://hfykratos.github.io/3ds2apple/) (영어·중국어)

## 하이라이트

- **에뮬레이션이 아닌 네이티브 AOT** — 각 타이틀을 ARM64로 정적 재컴파일해 Zakuro HLE 런타임으로 직접 실행합니다. Metal(MoltenVK)이 모든 레이아웃을 프레임별 화면 되읽기 없이 그립니다. [왜 네이티브인가 →](https://hfykratos.github.io/3ds2apple/#why)
- **로컬 플레이(실험적) 더욱 개선**——참가자는 핸드셰이크 시 방 네트워크 데이터를 로컬에 먼저 쓰고 호스트에 응답합니다(참가/재연결마다 1회, 관전자는 기존 동작 유지). 이전 early-sync 프레임은 제거됩니다. 두 대의 실기기로 호스트/참가자 양방향 참가, 40초 이상 홀 유지, 통신 끊김 → Deauth → 재연결을 검증했습니다. 최대 8인 방, 오래된 후보를 숨기는 자동 시작 등 0.6.2 개선은 유지됩니다. [로컬 플레이 →](https://hfykratos.github.io/3ds2apple/#localplay)
- **Azahar에 맞춘 조작과 레이아웃**——기본 온스크린 컨트롤과 벡터 버튼은 Azahar를 따릅니다. 화면 레이아웃 프리셋은 Azahar 형상에 맞춰 가로는 중앙 정렬, 세로는 상단 정렬, Large 화면 비율 1–5(기본 2.25), 현재 비율로 계산되는 8개 작은 화면 위치, Single / Side by Side / Original / Portrait Default / Portrait Original 교체 형상, 497.78×240 Hybrid + 전체 교체 3슬롯(왼쪽 큰 화면만 터치 가능)을 지원합니다. 작은 화면 오른쪽 위 기본값, Hybrid 사이드바 교체, Quick 세이프 영역 마진은 유지됩니다. [조작 →](https://hfykratos.github.io/3ds2apple/#controls) · [레이아웃 →](https://hfykratos.github.io/3ds2apple/#layouts)
- **창 전체를 채우는 스킨과 정확한 Edit layout**——선택한 스킨은 (노치 / Dynamic Island 포함) 창 전체를 채우며 배경·아트·히트 영역·화면·holes·터치·조작 버튼·기어·편집기가 같은 좌표계를 씁니다. 스킨 방향으로 회전하면 앱 조작 버튼이 자동으로 숨겨져 유지되고, 돌아오면 복원됩니다. Built-in 미리보기는 실행 시와 같은 형상. `screens[].filters`는 GPU에서 적용(색 필터 8종, 화면당 최대 12개, 미지원 항목은 경고 후 건너뜀, 되읽기는 Core Image 전체 체인 유지). Edit layout은 실행 시와 일치(앵커 Quick, 클램프, D-pad 일괄, 방향 고정, 16개 접근성 요소). Cancel은 초안을 버리고 게임으로 돌아가며, Reset은 확인 후 표준으로 되돌리고, Done은 사용자 지정으로 저장합니다. 일시정지 메뉴가 열려 있는 동안 앱 조작 버튼과 설정 기어는 접근성에서 숨겨집니다. 스킨 사용 시 앱의 여백 Quick 저장/불러오기가 스킨 아트와 히트 프레임 위에 그려지며, 앱이 Quick을 그릴 때(앵커 위치, 또는 조작 버튼 표시 중 사용자 지정 위치) 스킨 SAVE/LOAD 칩을 억제하므로 Quick이 중복되지 않습니다. [기능 →](https://hfykratos.github.io/3ds2apple/#features)
- **New 3DS 전체 조작과 게임패드 매핑**——가로 6·세로 3 프리셋과 사용자 지정 사각형을 게임 중 편집(Edit layout은 실행 시 위치에 맞고 접근성에도 노출). Auto / Nintendo / Xbox 면 버튼 레이아웃(0.6.2 도입), 컨트롤러 매핑 재설정, 0–35% 데드존, Cycle Layout, 백그라운드/연결 해제 시 입력 해제, 시스템 제스처 비활성화, DeltaSkin/ManicSkin 스킨과 PNG 텍스처 팩. [조작 →](https://hfykratos.github.io/3ds2apple/#controls)
- **하나의 앱, 라이브러리 전체** — 선택한 각 게임은 서명된 앱 안의 `GamePack`이며, 수 GB ROM은 윈도우 캐시로 스트리밍됩니다. [기능 →](https://hfykratos.github.io/3ds2apple/#features)
- **Amiibo: 내 덤프를 내 키로** — 자신이 준비한 NFC 키 파일(amiitool 호환 160바이트 `key_retail.bin` 형식을 `Documents/Amiibo/Keys/`에 두거나 파일 App에서 가져오기)이 있으면 게임 내 Amiibo 페이지에서 암호화된 소매 덤프를 읽고 쓸 수 있습니다. 쓰기는 쓰기 전 백업 후 암호화된 형태로 저장되며, 백업 복원과 포맷을 지원합니다. 키가 없으면 읽기 전용 폴백이 유지됩니다. 키는 기기에만 남고 번들·다운로드·로그 기록·업로드되지 않으며 언제든 제거할 수 있습니다. 앱은 본체의 시스템 `keys.bin`을 읽지 않으며 하드웨어에서 키를 파생하지 않습니다. [기능 →](https://hfykratos.github.io/3ds2apple/#features)
- **3축 모션(yaw 포함)** — Motion 페이지(기본 꺼짐)는 본체의 가속도계와 자이로를 읽는 게임을 위해 CoreMotion 기기 모션에서 **3축 모션 — 중력 + 각속도, yaw 포함**을 공급합니다. **터치 틸트 패드**는 계속 2축 기울기 소스이며 감도·데드존·최대 기울기·X/Y 반전은 터치 틸트 패드에만 적용됩니다(0.6.6에는 재보정 기능이 없습니다 — 터치 틸트 패드는 손을 떼면 중앙으로 복귀하고 Device motion은 원시 3축 입력입니다). 일시정지·메뉴·키보드·편집·백그라운드·타이틀 종료 시 모션 입력은 0이 됩니다. 모션 접근은 시스템 ‘동작 및 피트니스’ 개인정보 보호 설정을 따르며, 거부되었거나 데이터가 들어오지 않으면 입력은 0으로 유지되고 소스가 자동으로 전환되지 않습니다(대신 터치 틸트 패드로 전환하세요; 시뮬레이터에서는 Device motion을 사용할 수 없습니다). 원시 센서 데이터는 기록·업로드되지 않습니다. 컨트롤러 모션은 포함되지 않습니다. [기능 →](https://hfykratos.github.io/3ds2apple/#features)
- **그래픽·시스템·확장** — 내부 해상도 최대 8x, GPU 버텍스 셰이딩, 6개의 실험적 렌더러 스위치, 성능 오버레이. 지역/언어/시계/New 3DS 모드, 카메라 사진과 라이브 카메라, 직접 준비한 덤프를 끝까지 관리하는 Amiibo 페이지(태그 목록·전환, 쓰기 전 백업과 복원, 포맷, 복호화 덤프의 원자적 쓰기 되돌림, 직접 준비한 키로 암호화된 소매 덤프의 완전한 읽기·쓰기, 키 없는 읽기 전용 폴백), 직접 준비한 치트 파일. [기능 →](https://hfykratos.github.io/3ds2apple/#features)
- **기기에서 편집하는 치트** — 게임 내 Cheats 페이지는 실행 중인 타이틀의 직접 준비한 Citra/Azahar `.txt` 파일(`Documents/Cheats/<TITLEID>.txt`)을 표시하며, 이제 기기에서 치트를 추가·편집·삭제·저장할 수 있습니다: 이름과 코드는 필수, 메모는 선택 사항이며, 잘못된 코드 줄은 경고와 함께 보존되지만 실행되지 않습니다. 치트 삭제나 저장하지 않은 편집에서 나가기는 확인을 거치며, 가져오기와 활성화/비활성화는 유지됩니다. 치트 엔진은 Gateway 처리(조건·루프·오프셋·증분·패치 등 코드와 관련 형식)를 Azahar에 맞춥니다. 런처는 파일 가져오기·검증·교체·제거를 담당합니다. 치트는 게임 내에서만, 사용자 제공 파일만 사용합니다: 데이터베이스를 번들하거나 다운로드하지 않으며 데이터 패치를 지원합니다. [기능 →](https://hfykratos.github.io/3ds2apple/#features)
- **진단 내보내기** — 설정 → Debug → Diagnostics → **Export diagnostics**는 빌드·런타임 상태·모션 상태와 파생 필드(2축 기울기와 3축 중력/각속도, 미샘플링/일시정지 시 0, 실시간 값은 앱 로그)·앱 로그를 담은 보고서를 `Documents/Diagnostics/`에 저장한 뒤 공유 시트를 엽니다. 원시 센서 스트림, NFC 키 바이트, Apple ID, UDID, 기기 일련번호는 포함되지 않습니다. [기능 →](https://hfykratos.github.io/3ds2apple/#features)
- **빌드·업데이트·DLC** — 포터블 `.32a` 또는 서명되지 않은 싱글 게임 IPA 내보내기(복호화 update/DLC 포함 가능), 복호화 CIA/update/DLC 가져오기, 재빌드 시 컴파일 객체 재사용, 크기/SHA-256 검증과 롤백이 있는 런처 자체 업데이트. [기능 →](https://hfykratos.github.io/3ds2apple/#features)
- **오픈 소스, GPLv3**——소스와 빌드 방법은 이 저장소에 있습니다. Azahar/Citra에서 파생된 로컬 무선 코드, Azahar 터치 오버레이 기본 레이아웃과 버튼 컴포넌트, Azahar 화면 레이아웃 규칙, Azahar HID/모션 및 Azahar/Citra 치트 엔진 동작 참고 자료, 기타 제3자 구성 요소는 `NOTICE`와 `THIRD_PARTY_LICENSES.md`에 기록되어 있습니다. [내부 구조 →](https://hfykratos.github.io/3ds2apple/#under-the-hood)
## 빠른 시작

1. **컴퓨터용 런처를 다운로드해 실행**합니다. Windows, macOS, Linux 세 데스크톱 런처 모두 검증된 경로입니다. macOS 런처는 macOS 13+, 자신의 Apple ID로 로그인한 Xcode 15+, Apple clang, `xcodegen`, 빌드된 보조 도구가 포함된 저장소 체크아웃이 필요합니다(릴리스 `.app`에는 로컬 AOT 툴체인이 포함되지 않습니다). 플랫폼별 자세한 내용은 [공식 사이트](https://hfykratos.github.io/3ds2apple/#start)에 있습니다.
2. **직접 소유한 복호화 ROM**(또는 준비된 `.32a` 패키지)을 가져와 게임을 선택하고 **Deploy**를 누릅니다. 런처가 GamePack을 컴파일하고, ROM 없는 앱을 사용자의 Apple ID로 구성·서명해 USB로 설치한 뒤 게임 데이터만 푸시합니다. 무료 Apple ID는 기기당 앱 3개, 서명 약 7일이며 다시 배포하면 갱신됩니다.
3. **앱을 열고 플레이**합니다. 다시 배포해 게임을 추가·제거할 수 있고 푸시된 데이터와 세이브는 유지됩니다. 서명·업데이트·세이브·성능·문제 해결은 [FAQ](https://hfykratos.github.io/3ds2apple/#faq), 아직 실험적인 기능은 [제한](https://hfykratos.github.io/3ds2apple/#limits)을 참고하세요.

## 플랫폼

| 플랫폼 | 상태 | 비고 |
|---|---|---|
| iOS 16+(iPhone/iPad) | 구성된 앱 실행 | 네이티브 ARM64 AOT, MoltenVK를 통한 Metal. CPU JIT·인터프리터 없음. 별도 iOS 다운로드 없음 |
| Windows 10/11 x64 | 검증된 경로 | C#/Avalonia 런처. 로컬 AOT 툴체인과 공식 Impactor 내장. 기기를 인식하는 증분 배포 |
| macOS 13+(Intel + Apple 실리콘) | 검증된 경로 | SwiftUI 런처. Apple clang, 자신의 Apple ID로 로그인한 Xcode 15+ 자동 서명과 `devicectl`, `xcodegen`. 공증되지 않음(macOS 13/14: 오른쪽 클릭 → '열기', macOS 15+: 시스템 설정 → 개인정보 보호 및 보안 → '그래도 열기'). 저장소 체크아웃과 빌드된 보조 도구가 필요하며, 릴리스 `.app`에는 로컬 AOT 툴체인이 포함되지 않습니다 |
| Linux x86_64 | 검증된 경로 | 공통 Avalonia 런처. 3dsrecomp + LLVM/LLD 23.1.7, plumesign-linux, devpush 내장. X11 또는 Wayland와 `usbmuxd` 필요 |

## 법적 고지와 제한

3ds2apple은 0.6.1부터 **GPL-3.0-or-later**로 라이선스됩니다. **0.6.0 이전은 Apache-2.0**이었으며 원래 라이선스는 변경 불가능한 태그와 릴리스 자산에 남아 있고, Apache-2.0 텍스트는 [`licenses/Apache-2.0.txt`](licenses/Apache-2.0.txt)에 보존되어 있습니다. 런처와 앱은 **Nintendo ROM, 복호화 키, BIOS, 시스템 파일, 게임 자산, 게임 화면 스크린샷을 전혀 포함하지 않으며** ROM 다운로드나 불법 복제를 지원하지 않습니다. 법적으로 소유하고 직접 덤프한 게임만 사용하세요. 3ds2apple은 Nintendo 또는 Apple과 제휴·후원·보증 관계가 없습니다.

일부 타이틀은 부팅되지 않거나 느리게 실행될 수 있습니다. 로컬 플레이는 실험적이며 같은 네트워크에서 서로 접근할 수 있는 기기가 필요합니다. 렌더러 스위치는 실험적입니다. macOS 런처는 macOS 13+, 자신의 Apple ID로 로그인한 Xcode 15+, Apple clang, `xcodegen`, 빌드된 보조 도구가 포함된 저장소 체크아웃이 필요합니다. 릴리스 `.app`은 공증되지 않았고(macOS 13/14: 첫 실행 시 오른쪽 클릭 → '열기', macOS 15+: 시스템 설정 → 개인정보 보호 및 보안 → '그래도 열기'), 로컬 AOT 툴체인을 포함하지 않습니다. 보조 도구(`libzakuro_ios.a`, `3ds2apple-pack`, `devpush`, 체크아웃 방식의 3dsrecomp)를 빌드하려면 Rust/cargo(`libzakuro_ios.a`에는 `aarch64-apple-ios` target도 필요)가 필요합니다. 미리 빌드된 바이너리가 있으면 Deploy 자체에는 cargo가 필요 없습니다([`scripts/README.md`](scripts/README.md)의 Requirements 참고). Hybrid 및 Large 레이아웃에서는 온스크린 버튼이 사이드바 화면을 가릴 수 있습니다 — Edit layout을 사용하거나 Single/Side/Original로 전환하세요. 게임패드 호환성은 컨트롤러에 따라 다를 수 있습니다. 스킨을 선택하면 창 전체에 그려지며, 스킨이 활성화되면 스킨 레이아웃이 우선합니다(프리셋·비율·Swap은 덮어쓰지 않음). 지원되지 않는 스킨 필터는 GPU 경로에서 경고 후 건너뛰고, 되읽기에서는 전체 체인이 유지됩니다. 스킨 사용 시 앱의 여백 Quick 버튼은 스킨 아트 위에 그려지며, 앱이 Quick을 그릴 때는 스킨 SAVE/LOAD 칩이 억제됩니다. 조작 버튼이 숨겨진 상태에서 앵커 없는 사용자 지정 Quick인 경우에만 스킨 칩이 표시됩니다. Amiibo 태그는 Documents/Amiibo의 직접 준비한 540바이트 .bin에서 읽습니다. 자신이 준비한 NFC 키 파일(amiitool 호환 160바이트 `key_retail.bin` 형식을 `Documents/Amiibo/Keys/`에 두거나 파일 App에서 가져오기)이 있으면 암호화된 소매 덤프는 쓰기 전 백업 후 암호화된 형태로 읽고 쓸 수 있으며, 백업 복원과 포맷을 지원합니다. 키가 없으면 읽기 전용(캐릭터는 보이지만 쓰기는 세션 메모리에만 남고 저장되지 않음)이 유지됩니다. 키는 기기에만 남고 번들·다운로드·로그 기록·업로드되지 않습니다. 앱은 본체의 시스템 `keys.bin`을 읽지 않으며 하드웨어에서 키를 파생하지 않습니다. 잘못된 키나 손상된 덤프는 읽기 전용으로 조용히 대체되지 않고 오류로 보고됩니다. 합법적으로 소유한 키와 덤프만 사용하세요. 복호화 덤프에 대한 게임 쓰기는 flush 시 로드한 .bin에 다시 저장되며, 그 전에 Documents/Amiibo/Backups에 복사본이 저장됩니다. 모션은 기본 꺼짐입니다. Device motion은 본체의 가속도계와 자이로를 읽는 게임을 위해 CoreMotion에서 원시 3축 모션 입력(중력 + 각속도, yaw 포함)을 공급하며, 터치 틸트 패드는 2축 기울기로 유지됩니다. 감도·데드존·최대 기울기·X/Y 반전은 터치 틸트 패드에만 적용됩니다(0.6.6에는 재보정 기능이 없습니다 — 터치 틸트 패드는 손을 떼면 중앙으로 복귀하고 Device motion은 원시 입력입니다). 일시정지·메뉴·키보드·편집·백그라운드·타이틀 종료 시 모션 입력은 0이 됩니다. 원시 모션 데이터는 기록·업로드되지 않습니다. 접근이 거부되었거나 데이터가 들어오지 않으면 입력은 0으로 유지되고 소스가 자동으로 전환되지 않습니다(시뮬레이터에서는 Device motion을 사용할 수 없습니다). 컨트롤러 모션은 포함되지 않습니다. 이 릴리스에서는 특정 타이틀의 3축 모션 동작을 검증하지 않았습니다. 치트는 사용자 제공 Citra/Azahar `.txt` 파일이며 게임 내 메뉴에서만 관리합니다(데이터베이스 번들·다운로드 없음, 데이터 패치 지원, 게임 코드를 바꾸는 코드는 AOT 빌드를 느리게 할 수 있음). 진단 내보내기는 `Documents/Diagnostics/`에 로컬 보고서를 쓰며 사용자가 선택할 때만 공유됩니다. 기능에 의존하기 전에 [제한](https://hfykratos.github.io/3ds2apple/#limits)과 [FAQ](https://hfykratos.github.io/3ds2apple/#faq) 전문을 읽어 보세요.

iOS 앱과 각 런처의 About 페이지 및 저작권 표시는 0.6.1부터 GPL-3.0-or-later(0.6.0 이전은 Apache-2.0)임을 명시하고 준수 기록을 링크합니다.

**라이선스 및 준수:** [LICENSE](LICENSE) · [NOTICE](NOTICE) · [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md)(GPLv3 준수 및 Azahar/Citra 표시) · [THIRD_PARTY.md](THIRD_PARTY.md) · [licenses/Apache-2.0.txt](licenses/Apache-2.0.txt).

## 링크

[공식 사이트](https://hfykratos.github.io/3ds2apple/) · [프레스 키트](https://hfykratos.github.io/3ds2apple/press/) · [릴리스](https://github.com/HFYKratos/3ds2apple/releases) · [v0.6.6 릴리스 노트](https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.6) · [FAQ](https://hfykratos.github.io/3ds2apple/#faq) · [Discussions](https://github.com/HFYKratos/3ds2apple/discussions) · [Issues](https://github.com/HFYKratos/3ds2apple/issues) · [기여하기](CONTRIBUTING.md) · [릴리스 정책](CONTRIBUTING.md#release-policy) · [소스](https://github.com/HFYKratos/3ds2apple)

<sub>오픈 소스 작업 위에 서 있습니다: Zakuro, 3dsrecomp, MoltenVK, Impactor, apple-codesign, pocket-native, Azahar Emulator와 Citra Emulator Project(NWM_UDS 로컬 무선 구현 및 관련 서비스 stub 번역, Android 터치 오버레이 참조 데이터, 화면 레이아웃 규칙, 버튼 컴포넌트, HID/모션 및 치트 엔진 동작 참고 자료를 GPL-3.0-or-later로 구현), LLVM. 실기기에서 빌드를 테스트해 주신 모든 분께 감사합니다.</sub>
