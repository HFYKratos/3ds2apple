<p align="center"><img src="docs/assets/readme-icon.png" width="128" alt="3ds2apple アイコン"></p>

<h1 align="center">3ds2apple</h1>

<p align="center">
  <a href="README.md">EN</a> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.ja.md">日本語</a> · <a href="README.ko.md">한국어</a>
</p>

<p align="center">
  <a href="#ダウンロード"><b>ダウンロード</b></a> ·
  <a href="https://hfykratos.github.io/3ds2apple/">公式サイト</a> ·
  <a href="https://hfykratos.github.io/3ds2apple/#localplay">ローカルプレイ</a> ·
  <a href="https://hfykratos.github.io/3ds2apple/#faq">FAQ</a> ·
  <a href="https://hfykratos.github.io/3ds2apple/press/">プレスキット</a> ·
  <a href="https://github.com/HFYKratos/3ds2apple/releases">リリース</a> ·
  <a href="https://github.com/HFYKratos/3ds2apple/discussions">Discussions</a> ·
  <a href="CONTRIBUTING.md">コントリビュート</a>
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPLv3-blue" alt="ライセンス: GPL-3.0-or-later"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.1"><img src="https://img.shields.io/badge/release-v0.6.1-brightgreen" alt="最新リリース: v0.6.1"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases/latest"><img src="https://img.shields.io/badge/platforms-iOS%2016%2B%20%C2%B7%20Windows%2010%2F11%20%C2%B7%20macOS%2013%2B%20%C2%B7%20Linux%20x86__64-blue" alt="Platforms: iOS 16+, Windows 10/11, macOS 13+, Linux x86_64"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases"><img src="https://img.shields.io/github/downloads/HFYKratos/3ds2apple/total?label=downloads" alt="GitHub ダウンロード数"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/HFYKratos/3ds2apple/ci.yml?branch=main&label=CI" alt="CI の状態"></a>
</p>

> [!NOTE]
> これはコミュニティ翻訳です。基準となるのは英語版 [README.md](README.md) で、内容が食い違う場合は英語版が優先されます。

**自分で所有する Nintendo 3DS のゲームを iPhone と iPad でネイティブに動作——AOT コンパイルされた ARM64、MoltenVK 経由の Metal、CPU JIT なし、インタプリタのフォールバックなし。**

> [!NOTE]
> 3ds2apple は無料のオープンソースソフトウェア（0.6.1 以降は GPL-3.0-or-later、0.6.0 以前は Apache-2.0）です。ランチャーとアプリにはゲーム、キー、BIOS は一切含まれません。自分で所有し自分で吸い出した復号済み ROM から、自分のゲームライブラリを構築してください。

## ダウンロード

<p align="center">
  <a href="https://github.com/HFYKratos/3ds2apple/releases/download/v0.6.1/3ds2apple-0.6.1-windows-x64.zip"><img src="https://img.shields.io/badge/Download-Windows%20x64-0078D6?style=for-the-badge&logo=windows&logoColor=white" alt="Windows ランチャーをダウンロード"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases/download/v0.6.1/3ds2apple-0.6.1-macos-universal.zip"><img src="https://img.shields.io/badge/Download-macOS%20universal-000000?style=for-the-badge&logo=apple&logoColor=white" alt="macOS ランチャーをダウンロード"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases/download/v0.6.1/3ds2apple-0.6.1-linux-x86_64.tar.gz"><img src="https://img.shields.io/badge/Download-Linux%20x64-FCC624?style=for-the-badge&logo=linux&logoColor=black" alt="Linux ランチャーをダウンロード"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases"><img src="https://img.shields.io/badge/All%20releases-GitHub-lightgrey?style=for-the-badge&logo=github&logoColor=white" alt="GitHub で全リリースを見る"></a>
</p>

<p align="center"><sub><b>最新の安定版: v0.6.1</b>（2026-12-17）· Windows 10/11 ランチャー（検証済みの経路）· macOS 13+ ランチャー（開発者プレビュー、<a href="https://github.com/HFYKratos/3ds2apple/issues/1">#1</a> を参照）· Linux x86_64 ランチャー（検証済みの経路；ローカル AOT ビルドを同梱）· iOS アプリはランチャーがあなた自身の Apple ID で構成・署名・インストールするため、iOS 単体のダウンロードはありません。</sub></p>

<p align="center">
  <img src="docs/assets/hero.png" width="880" alt="3ds2apple 0.6.1 hero image: an iPhone Settings and Local Play capture with empty-library macOS and Linux launcher captures on a dark grid; no game data.">
</p>

## 3ds2apple とは？

3ds2apple は、自分で所有する Nintendo 3DS ゲームのためのネイティブ移植パイプラインであり、エミュレーターアプリではありません。自分で吸い出した復号済み ROM を Windows、macOS、Linux のランチャーにインポートすると、3dsrecomp がゲームを C に変換し、ローカルの LLVM または Apple clang ツールチェーン（Linux ランチャーは同梱の 3dsrecomp + LLVM/LLD 23.1.7）が ARM64 `GamePack` をビルドします。ランチャーは ROM を含まないベース IPA を構成し、あなた自身の Apple ID で署名・インストールしたうえで、ゲームデータだけをアプリの Documents フォルダーへプッシュします。スマートフォン側では Zakuro HLE ランタイムがそのネイティブコードを直接実行し、PICA200 GPU パスを MoltenVK が Metal に変換します——CPU JIT もインタプリタのフォールバックもありません。

1 つのアプリにライブラリ全体を収めます。**0.6.1** では、**ローカルプレイ（実験的）**ページが刷新され（最大 8 人までのルーム、自動開始と満室時の処理、実機で検証されたローカルワイヤレス作業 L4-1〜L4-4）、プロジェクトのライセンスが **GPL-3.0-or-later** になりました。ランチャーはポータブルな `.32a` パッケージや未署名のシングルゲーム IPA を書き出し、自分で復号した update/DLC データを同梱でき、安全に自己更新も行います。

**機能一覧・スクリーンショット・FAQ・制限の詳細は公式サイトへ：** [hfykratos.github.io/3ds2apple](https://hfykratos.github.io/3ds2apple/)（英語・簡体中文）

## ハイライト

- **エミュレーションではなくネイティブ AOT**——各タイトルを ARM64 に静的再コンパイルし、Zakuro HLE ランタイムで直接実行。Metal（MoltenVK）が全レイアウトを毎フレームの画面読み戻しなしで描画します。[なぜネイティブか →](https://hfykratos.github.io/3ds2apple/#why)
- **0.6.1 で作り直したローカルプレイ**——「現在のルーム → ルーム作成 → 近くのルーム → 権限」のページ、最大 8 人（ホスト含む）のルーム、古い候補を隠す自動開始、満室時の拒否と再試行、実機で検証したローカルワイヤレス通信の作業。[ローカルプレイ →](https://hfykratos.github.io/3ds2apple/#localplay)
- **1 つのアプリにライブラリ全体**——選択した各ゲームは署名済みアプリ内の `GamePack`。数 GB の ROM はウィンドウ型キャッシュでストリーミングされます。[機能 →](https://hfykratos.github.io/3ds2apple/#features)
- **New 3DS のフル操作とレイアウト**——横 6・縦 3 のプリセットとカスタム矩形をゲーム内で編集可能。フルゲームパッド割り当て、ホットキー、アプリ別設定、自前の DeltaSkin/ManicSkin スキンと PNG テクスチャパック。[操作 →](https://hfykratos.github.io/3ds2apple/#controls) · [レイアウト →](https://hfykratos.github.io/3ds2apple/#layouts)
- **グラフィック・システム・拡張**——内部解像度最大 8x、GPU 頂点シェーディング、6 つの実験的レンダラー スイッチ、パフォーマンス オーバーレイ。リージョン/言語/時計/New 3DS モード、カメラ画像とライブカメラ、自前の復号済み amiibo ダンプとチートファイル。[機能 →](https://hfykratos.github.io/3ds2apple/#features)
- **ビルド・更新・DLC**——ポータブル `.32a` や未署名シングルゲーム IPA を書き出し（復号済み update/DLC を同梱可能）、復号済み CIA/update/DLC をインポート。再ビルドはコンパイル済みオブジェクトを再利用し、ランチャーはサイズ/SHA-256 検証とロールバック付きで自己更新します。[機能 →](https://hfykratos.github.io/3ds2apple/#features)
- **オープンソース、GPLv3**——ソースとビルド手順は本リポジトリにあります。Azahar/Citra 由来のローカルワイヤレスコードとその他の第三者コンポーネントは `NOTICE` と `THIRD_PARTY_LICENSES.md` に記録されています。[内部の仕組み →](https://hfykratos.github.io/3ds2apple/#under-the-hood)

## クイックスタート

1. **お使いの PC 用ランチャーをダウンロードして起動**します。Windows と Linux が検証済みの経路で、macOS は Xcode とリポジトリのチェックアウトが必要な開発者プレビューです。プラットフォーム別の詳細は[公式サイト](https://hfykratos.github.io/3ds2apple/#start)にあります。
2. **自分で所有する復号済み ROM**（または用意済みの `.32a` パッケージ）をインポートし、ゲームを選んで **Deploy** を押します。ランチャーが GamePack をコンパイルし、ROM を含まないアプリをあなたの Apple ID で構成・署名し、USB 経由でインストールしたうえでゲームデータだけをプッシュします。無料の Apple ID は 1 端末あたり 3 アプリ・署名は約 7 日間——再デプロイで更新できます。
3. **アプリを開いてプレイ**します。再デプロイでゲームを追加・削除でき、プッシュ済みデータとセーブは保持されます。署名・更新・セーブ・性能・トラブルシューティングは [FAQ](https://hfykratos.github.io/3ds2apple/#faq)、実験的な機能は[制限](https://hfykratos.github.io/3ds2apple/#limits)をご覧ください。

## プラットフォーム

| プラットフォーム | 状態 | 備考 |
|---|---|---|
| iOS 16+（iPhone/iPad） | 構成済みアプリを実行 | ネイティブ ARM64 AOT、MoltenVK 経由の Metal。CPU JIT・インタプリタなし。iOS 単体のダウンロードなし |
| Windows 10/11 x64 | 検証済みの経路 | C#/Avalonia ランチャー。ローカル AOT ツールチェーンと公式 Impactor を同梱。端末を認識した増分デプロイ |
| macOS 13+（Intel + Apple シリコン） | 開発者プレビュー | SwiftUI ランチャー、Xcode 署名と `devicectl`。まだ自己完結せず、実機受入は [#1](https://github.com/HFYKratos/3ds2apple/issues/1) で追跡 |
| Linux x86_64 | 検証済みの経路 | 共通 Avalonia ランチャー。3dsrecomp + LLVM/LLD 23.1.7、plumesign-linux、devpush を同梱。X11 または Wayland と `usbmuxd` が必要 |

## 法務と制限

3ds2apple は 0.6.1 以降 **GPL-3.0-or-later** でライセンスされます。**0.6.0 以前は Apache-2.0** で、元のライセンスは不変のタグとリリース資産に残り、Apache-2.0 のテキストは [`licenses/Apache-2.0.txt`](licenses/Apache-2.0.txt) に保存されています。ランチャーとアプリは **Nintendo の ROM、復号キー、BIOS、システムファイル、ゲーム資産、ゲーム画面のスクリーンショットを一切同梱せず**、ROM のダウンロードや海賊行為を支援しません。自分で合法的に所有し吸い出したゲームのみを使用してください。3ds2apple は Nintendo や Apple と提携・後援・承認関係にありません。

タイトルによっては起動しない、または動作が遅い場合があります。ローカルプレイは実験的で、同一ネットワーク上で相互到達できる端末が必要です。macOS は開発者プレビュー、レンダラー スイッチは実験的です。機能に依存する前に、[制限](https://hfykratos.github.io/3ds2apple/#limits)と [FAQ](https://hfykratos.github.io/3ds2apple/#faq)の全文をお読みください。

iOS アプリと各ランチャーの About ページおよび著作権表示は、0.6.1 以降 GPL-3.0-or-later（0.6.0 以前は Apache-2.0）と記載し、コンプライアンス記録にリンクしています。

**ライセンスとコンプライアンス：** [LICENSE](LICENSE) · [NOTICE](NOTICE) · [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md)（GPLv3 コンプライアンスと Azahar/Citra の表示）· [THIRD_PARTY.md](THIRD_PARTY.md) · [licenses/Apache-2.0.txt](licenses/Apache-2.0.txt)。

## リンク

[公式サイト](https://hfykratos.github.io/3ds2apple/) · [プレスキット](https://hfykratos.github.io/3ds2apple/press/) · [リリース](https://github.com/HFYKratos/3ds2apple/releases) · [v0.6.1 リリースノート](https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.1) · [FAQ](https://hfykratos.github.io/3ds2apple/#faq) · [Discussions](https://github.com/HFYKratos/3ds2apple/discussions) · [Issues](https://github.com/HFYKratos/3ds2apple/issues) · [コントリビュート](CONTRIBUTING.md) · [リリース方針](CONTRIBUTING.md#release-policy) · [ソース](https://github.com/HFYKratos/3ds2apple)

<sub>オープンソースの成果の上に成り立っています：Zakuro、3dsrecomp、MoltenVK、Impactor、apple-codesign、pocket-native、Azahar Emulator と Citra Emulator Project（NWM_UDS ローカルワイヤレス実装と関連サービス stub を GPL-3.0-or-later で翻訳）、LLVM。実機でビルドをテストしてくださるすべての方に感謝します。</sub>
