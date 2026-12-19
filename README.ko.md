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
  <a href="https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.2"><img src="https://img.shields.io/badge/release-v0.6.2-brightgreen" alt="최신 릴리스: v0.6.2"></a>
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
  <a href="https://github.com/HFYKratos/3ds2apple/releases/download/v0.6.2/3ds2apple-0.6.2-windows-x64.zip"><img src="https://img.shields.io/badge/Download-Windows%20x64-0078D6?style=for-the-badge&logo=windows&logoColor=white" alt="Windows 런처 다운로드"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases/download/v0.6.2/3ds2apple-0.6.2-macos-universal.zip"><img src="https://img.shields.io/badge/Download-macOS%20universal-000000?style=for-the-badge&logo=apple&logoColor=white" alt="macOS 런처 다운로드"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases/download/v0.6.2/3ds2apple-0.6.2-linux-x86_64.tar.gz"><img src="https://img.shields.io/badge/Download-Linux%20x64-FCC624?style=for-the-badge&logo=linux&logoColor=black" alt="Linux 런처 다운로드"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases"><img src="https://img.shields.io/badge/All%20releases-GitHub-lightgrey?style=for-the-badge&logo=github&logoColor=white" alt="GitHub의 모든 릴리스"></a>
</p>

<details>
<summary><b>0.6.2 파일 크기와 SHA-256</b></summary>

| 파일 | 크기 | SHA-256 |
|---|---:|---|
| `3ds2apple-0.6.2-windows-x64.zip` | 155,608,457 B (155.6 MB) | `1afca22619eb9e6567d2a90e5ac8fffab1e505cd3f1f50f7f95e0305eeb99613` |
| `3ds2apple-0.6.2-macos-universal.zip` | 6,683,875 B (6.7 MB) | `e2ec092c03a7eb969a7232592e1029d4aa62a8007cdbda8b68d886801103a37b` |
| `3ds2apple-0.6.2-linux-x86_64.tar.gz` | 206,307,981 B (206.3 MB) | `8324a0f1b342c5529c298783f4c8d01b120955a9347a7b615fe894433704214d` |

</details>

<p align="center"><sub><b>최신 안정 릴리스: v0.6.2</b>(2026-12-19) · Windows 10/11 런처(검증된 경로) · macOS 13+ 런처(개발자 프리뷰, <a href="https://github.com/HFYKratos/3ds2apple/issues/1">#1</a> 참고) · Linux x86_64 런처(검증된 경로; 로컬 AOT 빌드 포함) · iOS 앱은 런처가 사용자의 Apple ID로 구성·서명·설치하므로 별도의 iOS 다운로드는 없습니다.</sub></p>

<p align="center">
  <img src="docs/assets/hero.png" width="880" alt="3ds2apple 0.6.2 hero image: iPhone 0.6.2 Settings and Layout captures with empty-library launcher captures on a dark grid; no game data.">
</p>

## 3ds2apple이란?

3ds2apple은 직접 소유한 Nintendo 3DS 게임을 위한 네이티브 포팅 파이프라인이며 에뮬레이터 앱이 아닙니다. 직접 덤프한 복호화 ROM을 Windows, macOS 또는 Linux 런처로 가져오면 3dsrecomp가 게임을 C로 변환하고, 로컬 LLVM 또는 Apple clang 툴체인(Linux 런처는 내장 3dsrecomp + LLVM/LLD 23.1.7)이 ARM64 `GamePack`을 빌드합니다. 런처는 ROM이 없는 베이스 IPA를 구성해 사용자의 Apple ID로 서명·설치한 뒤 게임 데이터만 앱의 Documents 폴더로 푸시합니다. 휴대폰에서는 Zakuro HLE 런타임이 그 네이티브 코드를 직접 실행하고 MoltenVK가 PICA200 GPU 경로를 Metal로 변환합니다 — CPU JIT도, 인터프리터 폴백도 없습니다.

하나의 앱에 라이브러리 전체를 담습니다. **0.6.2**는 기본 온스크린 컨트롤 레이아웃을 Azahar에 맞추고, Azahar 스타일 벡터 버튼, Hybrid 사이드바 상하 화면 교체, 작은 화면 기본 위치를 오른쪽 위로 변경, 터치 및 스킨/Quick 콘텐츠 박스 처리 개선, 재설정 가능한 가상 컨트롤과 안정적인 스킨 자동 숨김, 게임패드 매핑 강화를 추가합니다. **로컬 플레이(실험적)**는 방 흐름을 유지하며 로컬 무선 정렬과 회귀를 더 진행합니다. 런처는 포터블 `.32a` 패키지나 서명되지 않은 싱글 게임 IPA를 내보내고, 직접 복호화한 update/DLC 데이터를 함께 담을 수 있으며, 안전하게 자체 업데이트합니다.

**전체 기능 설명, 스크린샷, FAQ, 제한 사항은 공식 사이트에서 확인하세요:** [hfykratos.github.io/3ds2apple](https://hfykratos.github.io/3ds2apple/) (영어·중국어)

## 하이라이트

- **에뮬레이션이 아닌 네이티브 AOT** — 각 타이틀을 ARM64로 정적 재컴파일해 Zakuro HLE 런타임으로 직접 실행합니다. Metal(MoltenVK)이 모든 레이아웃을 프레임별 화면 되읽기 없이 그립니다. [왜 네이티브인가 →](https://hfykratos.github.io/3ds2apple/#why)
- **로컬 플레이(실험적) 더욱 개선** — 방에 참여한 동안 「방 만들기」 섹션을 숨기고, 나가면 다시 표시합니다. 호스트 포함 최대 8인 방, 오래된 후보를 숨기는 자동 시작, 정원 초과 거부와 재시도, 로컬 무선 정렬과 회귀. [로컬 플레이 →](https://hfykratos.github.io/3ds2apple/#localplay)
- **Azahar에 맞춘 조작과 레이아웃** — 기본 온스크린 컨트롤 세트와 위치를 Azahar에 맞추고 L/R 알약, 밝은 원형 버튼, 통합 D-pad, 스틱 캡을 적용했습니다. Hybrid 사이드바 상하 교체, 작은 화면 기본 위치 오른쪽 위, Quick 세이브/로드 세이프 영역 마진. [조작 →](https://hfykratos.github.io/3ds2apple/#controls) · [레이아웃 →](https://hfykratos.github.io/3ds2apple/#layouts)
- **터치·스킨·Quick 개선** — UIKit 터치 캡처, 화면/조작/스킨 공용 세이프 영역 콘텐츠 박스, 스킨 전체 콘텐츠 박스 수정, 가상 컨트롤 재설정, 설정 기어에 닿는 스킨 자동 숨김, Quick 세로 16%/84% 안쪽·가로 선두 세이프 스트립. [기능 →](https://hfykratos.github.io/3ds2apple/#features)
- **New 3DS 전체 조작과 게임패드 매핑** — 가로 6·세로 3 프리셋과 사용자 지정 사각형을 게임 중 편집, Auto/Nintendo/Xbox 면 버튼 레이아웃, 컨트롤러 매핑 재설정, 0–35% 데드존, Cycle Layout, 백그라운드/연결 해제 시 입력 해제, 시스템 제스처 비활성화, DeltaSkin/ManicSkin 스킨과 PNG 텍스처 팩. [조작 →](https://hfykratos.github.io/3ds2apple/#controls)
- **하나의 앱, 라이브러리 전체** — 선택한 각 게임은 서명된 앱 안의 `GamePack`이며, 수 GB ROM은 윈도우 캐시로 스트리밍됩니다. [기능 →](https://hfykratos.github.io/3ds2apple/#features)
- **그래픽·시스템·확장** — 내부 해상도 최대 8x, GPU 버텍스 셰이딩, 6개의 실험적 렌더러 스위치, 성능 오버레이. 지역/언어/시계/New 3DS 모드, 카메라 사진과 라이브 카메라, 직접 준비한 복호화 amiibo 덤프와 치트 파일. [기능 →](https://hfykratos.github.io/3ds2apple/#features)
- **빌드·업데이트·DLC** — 포터블 `.32a` 또는 서명되지 않은 싱글 게임 IPA 내보내기(복호화 update/DLC 포함 가능), 복호화 CIA/update/DLC 가져오기, 재빌드 시 컴파일 객체 재사용, 크기/SHA-256 검증과 롤백이 있는 런처 자체 업데이트. [기능 →](https://hfykratos.github.io/3ds2apple/#features)
- **오픈 소스, GPLv3** — 소스와 빌드 방법은 이 저장소에 있습니다. Azahar/Citra에서 파생된 로컬 무선 코드, Azahar 터치 오버레이 기본 레이아웃과 버튼 컴포넌트, 기타 제3자 구성 요소는 `NOTICE`와 `THIRD_PARTY_LICENSES.md`에 기록되어 있습니다. [내부 구조 →](https://hfykratos.github.io/3ds2apple/#under-the-hood)
## 빠른 시작

1. **컴퓨터용 런처를 다운로드해 실행**합니다. Windows와 Linux가 검증된 경로이며, macOS는 Xcode와 저장소 체크아웃이 필요한 개발자 프리뷰입니다. 플랫폼별 자세한 내용은 [공식 사이트](https://hfykratos.github.io/3ds2apple/#start)에 있습니다.
2. **직접 소유한 복호화 ROM**(또는 준비된 `.32a` 패키지)을 가져와 게임을 선택하고 **Deploy**를 누릅니다. 런처가 GamePack을 컴파일하고, ROM 없는 앱을 사용자의 Apple ID로 구성·서명해 USB로 설치한 뒤 게임 데이터만 푸시합니다. 무료 Apple ID는 기기당 앱 3개, 서명 약 7일이며 다시 배포하면 갱신됩니다.
3. **앱을 열고 플레이**합니다. 다시 배포해 게임을 추가·제거할 수 있고 푸시된 데이터와 세이브는 유지됩니다. 서명·업데이트·세이브·성능·문제 해결은 [FAQ](https://hfykratos.github.io/3ds2apple/#faq), 아직 실험적인 기능은 [제한](https://hfykratos.github.io/3ds2apple/#limits)을 참고하세요.

## 플랫폼

| 플랫폼 | 상태 | 비고 |
|---|---|---|
| iOS 16+(iPhone/iPad) | 구성된 앱 실행 | 네이티브 ARM64 AOT, MoltenVK를 통한 Metal. CPU JIT·인터프리터 없음. 별도 iOS 다운로드 없음 |
| Windows 10/11 x64 | 검증된 경로 | C#/Avalonia 런처. 로컬 AOT 툴체인과 공식 Impactor 내장. 기기를 인식하는 증분 배포 |
| macOS 13+(Intel + Apple 실리콘) | 개발자 프리뷰 | SwiftUI 런처, Xcode 서명과 `devicectl`. 아직 자체 완결적이지 않으며 실기기 수용은 [#1](https://github.com/HFYKratos/3ds2apple/issues/1)에서 추적 |
| Linux x86_64 | 검증된 경로 | 공통 Avalonia 런처. 3dsrecomp + LLVM/LLD 23.1.7, plumesign-linux, devpush 내장. X11 또는 Wayland와 `usbmuxd` 필요 |

## 법적 고지와 제한

3ds2apple은 0.6.1부터 **GPL-3.0-or-later**로 라이선스됩니다. **0.6.0 이전은 Apache-2.0**이었으며 원래 라이선스는 변경 불가능한 태그와 릴리스 자산에 남아 있고, Apache-2.0 텍스트는 [`licenses/Apache-2.0.txt`](licenses/Apache-2.0.txt)에 보존되어 있습니다. 런처와 앱은 **Nintendo ROM, 복호화 키, BIOS, 시스템 파일, 게임 자산, 게임 화면 스크린샷을 전혀 포함하지 않으며** ROM 다운로드나 불법 복제를 지원하지 않습니다. 법적으로 소유하고 직접 덤프한 게임만 사용하세요. 3ds2apple은 Nintendo 또는 Apple과 제휴·후원·보증 관계가 없습니다.

일부 타이틀은 부팅되지 않거나 느리게 실행될 수 있습니다. 로컬 플레이는 실험적이며 같은 네트워크에서 서로 접근할 수 있는 기기가 필요합니다. macOS는 개발자 프리뷰이고 렌더러 스위치는 실험적입니다. Hybrid 및 Large 레이아웃에서는 온스크린 버튼이 사이드바 화면을 가릴 수 있습니다 — Edit layout을 사용하거나 Single/Side/Original로 전환하세요. 게임패드 호환성은 컨트롤러에 따라 다를 수 있습니다. 기능에 의존하기 전에 [제한](https://hfykratos.github.io/3ds2apple/#limits)과 [FAQ](https://hfykratos.github.io/3ds2apple/#faq) 전문을 읽어 보세요.

iOS 앱과 각 런처의 About 페이지 및 저작권 표시는 0.6.1부터 GPL-3.0-or-later(0.6.0 이전은 Apache-2.0)임을 명시하고 준수 기록을 링크합니다.

**라이선스 및 준수:** [LICENSE](LICENSE) · [NOTICE](NOTICE) · [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md)(GPLv3 준수 및 Azahar/Citra 표시) · [THIRD_PARTY.md](THIRD_PARTY.md) · [licenses/Apache-2.0.txt](licenses/Apache-2.0.txt).

## 링크

[공식 사이트](https://hfykratos.github.io/3ds2apple/) · [프레스 키트](https://hfykratos.github.io/3ds2apple/press/) · [릴리스](https://github.com/HFYKratos/3ds2apple/releases) · [v0.6.2 릴리스 노트](https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.2) · [FAQ](https://hfykratos.github.io/3ds2apple/#faq) · [Discussions](https://github.com/HFYKratos/3ds2apple/discussions) · [Issues](https://github.com/HFYKratos/3ds2apple/issues) · [기여하기](CONTRIBUTING.md) · [릴리스 정책](CONTRIBUTING.md#release-policy) · [소스](https://github.com/HFYKratos/3ds2apple)

<sub>오픈 소스 작업 위에 서 있습니다: Zakuro, 3dsrecomp, MoltenVK, Impactor, apple-codesign, pocket-native, Azahar Emulator와 Citra Emulator Project(NWM_UDS 로컬 무선 구현 및 관련 서비스 stub을 GPL-3.0-or-later로 번역), LLVM. 실기기에서 빌드를 테스트해 주신 모든 분께 감사합니다.</sub>
