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
  <a href="https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.6"><img src="https://img.shields.io/badge/release-v0.6.6-brightgreen" alt="最新リリース: v0.6.6"></a>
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
  <a href="https://github.com/HFYKratos/3ds2apple/releases/download/v0.6.6/3ds2apple-0.6.6-windows-x64.zip"><img src="https://img.shields.io/badge/Download-Windows%20x64-0078D6?style=for-the-badge&logo=windows&logoColor=white" alt="Windows ランチャーをダウンロード"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases/download/v0.6.6/3ds2apple-0.6.6-macos-universal.zip"><img src="https://img.shields.io/badge/Download-macOS%20universal-000000?style=for-the-badge&logo=apple&logoColor=white" alt="macOS ランチャーをダウンロード"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases/download/v0.6.6/3ds2apple-0.6.6-linux-x86_64.tar.gz"><img src="https://img.shields.io/badge/Download-Linux%20x64-FCC624?style=for-the-badge&logo=linux&logoColor=black" alt="Linux ランチャーをダウンロード"></a>
  <a href="https://github.com/HFYKratos/3ds2apple/releases"><img src="https://img.shields.io/badge/All%20releases-GitHub-lightgrey?style=for-the-badge&logo=github&logoColor=white" alt="GitHub で全リリースを見る"></a>
</p>

<details>
<summary><b>0.6.6 ファイルサイズと SHA-256</b></summary>

| ファイル | サイズ | SHA-256 |
|---|---:|---|
| `3ds2apple-0.6.6-windows-x64.zip` | 155,963,683 B (156.0 MB) | `24a993b7698898caa719e9eb40f8d3e86a583a5031dbc41273731c91222be750` |
| `3ds2apple-0.6.6-macos-universal.zip` | 6,742,721 B (6.7 MB) | `ae24a9fbbea40a1ee750a7a9a65abb62aa5b2f5ac20a78683f42177bdebd23ce` |
| `3ds2apple-0.6.6-linux-x86_64.tar.gz` | 206,673,696 B (206.7 MB) | `a84f22d2fc5d522338ace1fe4f852af0861965a105a52d8d018ab496a948e3ff` |

</details>

<p align="center"><sub><b>最新の安定版: v0.6.6</b>（2026-12-23）· Windows 10/11 ランチャー（検証済みの経路）· macOS 13+ ランチャー（検証済みの経路；Xcode 15+ とチェックアウトが必要）· Linux x86_64 ランチャー（検証済みの経路；ローカル AOT ビルドを同梱）· iOS アプリはランチャーがあなた自身の Apple ID で構成・署名・インストールするため、iOS 単体のダウンロードはありません。</sub></p>

<p align="center">
  <img src="docs/assets/hero.png" width="880" alt="3ds2apple 0.6.6 hero image: retained 0.6.4/0.6.3 iPhone Settings and Layout captures with an empty-library Windows launcher capture on a dark grid; no game data.">
</p>

## 3ds2apple とは？

3ds2apple は、自分で所有する Nintendo 3DS ゲームのためのネイティブ移植パイプラインであり、エミュレーターアプリではありません。自分で吸い出した復号済み ROM を Windows、macOS、Linux のランチャーにインポートすると、3dsrecomp がゲームを C に変換し、ローカルの LLVM または Apple clang ツールチェーン（Linux ランチャーは同梱の 3dsrecomp + LLVM/LLD 23.1.7）が ARM64 `GamePack` をビルドします。ランチャーは ROM を含まないベース IPA を構成し、あなた自身の Apple ID で署名・インストールしたうえで、ゲームデータだけをアプリの Documents フォルダーへプッシュします。スマートフォン側では Zakuro HLE ランタイムがそのネイティブコードを直接実行し、PICA200 GPU パスを MoltenVK が Metal に変換します——CPU JIT もインタプリタのフォールバックもありません。

1 つのアプリにライブラリ全体を収めます。**0.6.6** は CoreMotion の端末モーションから**3 軸モーション（重力 + 角速度、ヨーを含む）**を追加します——タッチ傾きパッドは引き続き 2 軸チルトです——さらに Add/Edit/Delete/Save を備えたゲーム内チート エディターと Azahar に合わせたチート エンジン、診断エクスポート（レポートを共有し `Documents/Diagnostics/` にコピーを保存）を追加します。**0.6.5** は、自分で用意した NFC キー ファイル（amiitool 互換 160 バイトの `key_retail.bin` 形式キーを `Documents/Amiibo/Keys/` に置くか「ファイル」App からインポート）があれば暗号化された市販 amiibo ダンプを完全に読み書きできるようにし、2 軸チルト（ヨーなし）を追加しました。キーは端末内にのみ保持され、同梱・ダウンロード・ログ記録・アップロードは行われず、いつでも削除できます。キーがない場合は読み取り専用フォールバックが残ります。**0.6.4** は、Amiibo ページの改善（書き戻し前バックアップ、復元/フォーマット、暗号化された市販ダンプのキー不要な読み取り専用提供）、Edit layout への独立した Cancel ボタンと 16 個のアクセシビリティ要素の追加、一時停止メニュー表示中のアプリ操作ボタンのアクセシビリティ非表示、スキン Quick ボタンの重複解消を行いました。**0.6.3** は、ウィンドウ全体を埋めるスキン（回転時の自動非表示・復帰付き）、Azahar に合わせた画面レイアウト（大画面比率スライダーと Hybrid + 全体入れ替えの 3 スロット形状）、GPU スキン フィルター、ローカルプレイの参加側ローカル書き戻しを追加しました。**0.6.2** の Azahar 準拠の既定オンスクリーン操作とベクター ボタン、小画面の右上既定、Hybrid サイドバー入れ替え、ゲームパッド マッピングは維持されます。ランチャーはポータブルな `.32a` パッケージや未署名のシングルゲーム IPA を書き出し、自分で復号した update/DLC データを同梱でき、安全に自己更新も行います。

**機能一覧・スクリーンショット・FAQ・制限の詳細は公式サイトへ：** [hfykratos.github.io/3ds2apple](https://hfykratos.github.io/3ds2apple/)（英語・簡体中文）

## ハイライト

- **エミュレーションではなくネイティブ AOT**——各タイトルを ARM64 に静的再コンパイルし、Zakuro HLE ランタイムで直接実行。Metal（MoltenVK）が全レイアウトを毎フレームの画面読み戻しなしで描画します。[なぜネイティブか →](https://hfykratos.github.io/3ds2apple/#why)
- **ローカルプレイ（実験的）をさらに改善**——参加側はハンドシェイク時にルームのネットワークデータをローカルへ書き戻してからホストに応答します（参加/再接続ごとに 1 回、観戦者は従来どおり）。旧 early-sync フレームは削除。2 台の実機でホスト/参加側の双方向参加、40 秒以上のホール維持、通信切断 → Deauth → 再接続を検証しました。最大 8 人、古い候補を隠す自動開始など 0.6.2 の改善は維持されます。[ローカルプレイ →](https://hfykratos.github.io/3ds2apple/#localplay)
- **Azahar に合わせた操作とレイアウト**——既定のオンスクリーン操作とベクター ボタンは Azahar 準拠。画面レイアウト プリセットは Azahar の形状に合わせ、横画面は中央揃え、縦画面は上揃え、Large 画面比率 1–5（既定 2.25）、現在の比率で計算される 8 つの小画面位置、Single / Side by Side / Original / Portrait Default / Portrait Original の入れ替え形状、497.78×240 の Hybrid + 全体入れ替え 3 スロット（左の大画面のみタッチ可能）に対応。小画面の右上既定、Hybrid サイドバー入れ替え、Quick のセーフエリア マージンは維持されます。[操作 →](https://hfykratos.github.io/3ds2apple/#controls) · [レイアウト →](https://hfykratos.github.io/3ds2apple/#layouts)
- **ウィンドウ全体を埋めるスキンと正確な Edit layout**——選択したスキンは（ノッチ / Dynamic Island を含む）ウィンドウ全体を埋め、背景・アート・ヒット領域・画面・holes・タッチ・操作ボタン・ギア・エディターが同じ座標系を使います。スキンの向きへ回転するとアプリの操作ボタンを自動で隠して永続化し、戻ると復帰。Built-in プレビューは実行時と同じ形状。`screens[].filters` は GPU で適用（色フィルター 8 種、1 画面あたり最大 12、非対応は警告してスキップ、読み戻しは Core Image 全チェーンを維持）。Edit layout は実行時と一致（アンカー付き Quick、クランプ、D-pad 一括、向き固定、16 個のアクセシビリティ要素）。Cancel は下書きを破棄してゲームへ戻り、Reset は確認後に標準へ戻し、Done はカスタムとして保存します。一時停止メニュー表示中はアプリの操作ボタンと設定ギアがアクセシビリティから隠れます。スキン使用時はアプリのマージン Quick 保存/読み込みがスキンのアートとヒット フレームの上に描画され、アプリが Quick を描くとき（アンカー付き、または操作ボタン表示中のカスタム位置）はスキンの SAVE/LOAD チップを抑制するため、Quick は重複しません。[機能 →](https://hfykratos.github.io/3ds2apple/#features)
- **New 3DS のフル操作とゲームパッド マッピング**——横 6・縦 3 のプリセットとカスタム矩形をゲーム内で編集（Edit layout は実行時の位置に一致しアクセシビリティにも公開）。Auto / Nintendo / Xbox 面ボタン レイアウト（0.6.2 で導入）、コントローラー マッピングのリセット、0–35% デッドゾーン、Cycle Layout、バックグラウンド/切断時の入力解放、システム ジェスチャー無効化、DeltaSkin/ManicSkin スキンと PNG テクスチャ パック。[操作 →](https://hfykratos.github.io/3ds2apple/#controls)
- **1 つのアプリにライブラリ全体**——選択した各ゲームは署名済みアプリ内の `GamePack`。数 GB の ROM はウィンドウ型キャッシュでストリーミングされます。[機能 →](https://hfykratos.github.io/3ds2apple/#features)
- **Amiibo：自前のダンプを、自前のキーで**——自分で用意した NFC キー ファイル（amiitool 互換 160 バイトの `key_retail.bin` 形式を `Documents/Amiibo/Keys/` に置くか「ファイル」App からインポート）があれば、ゲーム内 Amiibo ページで暗号化された市販ダンプを読み書きできます。書き込みは書き戻し前バックアップの後に暗号化されたまま保存され、バックアップの復元とフォーマットに対応します。キーがない場合は読み取り専用フォールバックが残ります。キーは端末内にのみ保持され、同梱・ダウンロード・ログ記録・アップロードは行われず、いつでも削除できます。アプリは本体のシステム `keys.bin` を読み取らず、ハードウェアからキーを派生しません。[機能 →](https://hfykratos.github.io/3ds2apple/#features)
- **3 軸モーション（ヨーあり）**——Motion ページ（既定でオフ）は、本体の加速度計とジャイロを読み取るゲーム向けに、CoreMotion の端末モーションから**3 軸モーション——重力 + 角速度、ヨーを含む**を供給します。**タッチ傾きパッド**は引き続き 2 軸チルトのソースで、感度・デッドゾーン・最大傾き・X/Y 反転はタッチ傾きパッドにのみ適用されます（0.6.6 に再キャリブレーション機能はありません。タッチ傾きパッドは離すと中央に戻り、Device motion は生の 3 軸入力です）。一時停止・メニュー・キーボード・編集・バックグラウンド・タイトル終了時にモーション入力はゼロになります。モーションへのアクセスはシステムの「モーションとフィットネス」プライバシー設定に従い、拒否された場合やデータが届かない場合、入力は 0 のままでソースは自動的に切り替わりません（代わりにタッチ傾きパッドへ切り替えてください。シミュレータでは Device motion は利用できません）。生のセンサー データは記録・アップロードされません。コントローラー モーションは含まれません。本リリースでは、特定タイトルの 3 軸モーションの動作は検証していません。[機能 →](https://hfykratos.github.io/3ds2apple/#features)
- **グラフィック・システム・拡張**——内部解像度最大 8x、GPU 頂点シェーディング、6 つの実験的レンダラー スイッチ、パフォーマンス オーバーレイ。リージョン/言語/時計/New 3DS モード、カメラ画像とライブカメラ、自前のダンプを端末内で管理する Amiibo ページ（タグの一覧・切替、書き戻し前バックアップと復元、フォーマット、復号済みダンプの原子的書き戻し、自前キーでの暗号化された市販ダンプの完全な読み書き、キー不要の読み取り専用フォールバック）と自前のチートファイル。[機能 →](https://hfykratos.github.io/3ds2apple/#features)
- **端末内で編集できるチート**——ゲーム内の Cheats ページは実行中のタイトルの自前の Citra/Azahar `.txt` ファイル（`Documents/Cheats/<TITLEID>.txt`）を表示し、端末内でチートを追加・編集・削除・保存できるようになりました：名前とコードは必須、メモは任意、無効なコード行は警告付きで保持され実行されません。チートの削除や未保存の編集からの離脱は確認され、インポートと有効/無効の切り替えは残ります。チート エンジンは Gateway の処理（条件・ループ・オフセット・インクリメント・パッチ等のコードと関連形式）を Azahar に合わせます。ランチャーはファイルのインポート・検証・置換・削除を行います。チートはゲーム内のみ・ユーザー提供のみ：データベースの同梱やダウンロードはなく、データ パッチがサポート対象です。[機能 →](https://hfykratos.github.io/3ds2apple/#features)
- **診断エクスポート**——設定 → Debug → Diagnostics → **Export diagnostics** で、ビルド・ランタイム状態・モーション状態と派生フィールド（2 軸チルトと 3 軸の重力/角速度。未サンプリング/一時停止時は 0、リアルタイム値はアプリ ログ）・アプリ ログを含むレポートを `Documents/Diagnostics/` に保存して共有シートを開きます。生のセンサー ストリーム、NFC キー バイト、Apple ID、UDID、端末シリアル番号は含まれません。[機能 →](https://hfykratos.github.io/3ds2apple/#features)
- **ビルド・更新・DLC**——ポータブル `.32a` や未署名シングルゲーム IPA を書き出し（復号済み update/DLC を同梱可能）、復号済み CIA/update/DLC をインポート。再ビルドはコンパイル済みオブジェクトを再利用し、ランチャーはサイズ/SHA-256 検証とロールバック付きで自己更新します。[機能 →](https://hfykratos.github.io/3ds2apple/#features)
- **オープンソース、GPLv3**——ソースとビルド手順は本リポジトリにあります。Azahar/Citra 由来のローカルワイヤレスコード、Azahar タッチオーバーレイの既定レイアウトとボタン コンポーネント、Azahar の画面レイアウト規則、Azahar HID/モーションおよび Azahar/Citra チート エンジンの挙動参照、その他の第三者コンポーネントは `NOTICE` と `THIRD_PARTY_LICENSES.md` に記録されています。[内部の仕組み →](https://hfykratos.github.io/3ds2apple/#under-the-hood)
## クイックスタート

1. **お使いの PC 用ランチャーをダウンロードして起動**します。Windows、macOS、Linux の 3 つのデスクトップ ランチャーはすべて検証済みの経路です。macOS ランチャーには macOS 13+、ご自身の Apple ID でサインインした Xcode 15+、Apple clang、`xcodegen`、ビルド済みの補助ツールを含むリポジトリのチェックアウトが必要です（リリース版 `.app` にローカル AOT ツールチェーンは同梱されません）。プラットフォーム別の詳細は[公式サイト](https://hfykratos.github.io/3ds2apple/#start)にあります。
2. **自分で所有する復号済み ROM**（または用意済みの `.32a` パッケージ）をインポートし、ゲームを選んで **Deploy** を押します。ランチャーが GamePack をコンパイルし、ROM を含まないアプリをあなたの Apple ID で構成・署名し、USB 経由でインストールしたうえでゲームデータだけをプッシュします。無料の Apple ID は 1 端末あたり 3 アプリ・署名は約 7 日間——再デプロイで更新できます。
3. **アプリを開いてプレイ**します。再デプロイでゲームを追加・削除でき、プッシュ済みデータとセーブは保持されます。署名・更新・セーブ・性能・トラブルシューティングは [FAQ](https://hfykratos.github.io/3ds2apple/#faq)、実験的な機能は[制限](https://hfykratos.github.io/3ds2apple/#limits)をご覧ください。

## プラットフォーム

| プラットフォーム | 状態 | 備考 |
|---|---|---|
| iOS 16+（iPhone/iPad） | 構成済みアプリを実行 | ネイティブ ARM64 AOT、MoltenVK 経由の Metal。CPU JIT・インタプリタなし。iOS 単体のダウンロードなし |
| Windows 10/11 x64 | 検証済みの経路 | C#/Avalonia ランチャー。ローカル AOT ツールチェーンと公式 Impactor を同梱。端末を認識した増分デプロイ |
| macOS 13+（Intel + Apple シリコン） | 検証済みの経路 | SwiftUI ランチャー。Apple clang、ご自身の Apple ID でサインインした Xcode 15+ の自動署名と `devicectl`、`xcodegen`。未公証（macOS 13/14：右クリック →「開く」、macOS 15+：システム設定 → プライバシーとセキュリティ →「このまま開く」）。リポジトリのチェックアウトとビルド済みの補助ツールが必要で、リリース版 `.app` にローカル AOT ツールチェーンは同梱されません |
| Linux x86_64 | 検証済みの経路 | 共通 Avalonia ランチャー。3dsrecomp + LLVM/LLD 23.1.7、plumesign-linux、devpush を同梱。X11 または Wayland と `usbmuxd` が必要 |

## 法務と制限

3ds2apple は 0.6.1 以降 **GPL-3.0-or-later** でライセンスされます。**0.6.0 以前は Apache-2.0** で、元のライセンスは不変のタグとリリース資産に残り、Apache-2.0 のテキストは [`licenses/Apache-2.0.txt`](licenses/Apache-2.0.txt) に保存されています。ランチャーとアプリは **Nintendo の ROM、復号キー、BIOS、システムファイル、ゲーム資産、ゲーム画面のスクリーンショットを一切同梱せず**、ROM のダウンロードや海賊行為を支援しません。自分で合法的に所有し吸い出したゲームのみを使用してください。3ds2apple は Nintendo や Apple と提携・後援・承認関係にありません。

タイトルによっては起動しない、または動作が遅い場合があります。ローカルプレイは実験的で、同一ネットワーク上で相互到達できる端末が必要です。レンダラー スイッチは実験的です。macOS ランチャーには macOS 13+、ご自身の Apple ID でサインインした Xcode 15+、Apple clang、`xcodegen`、ビルド済みの補助ツールを含むリポジトリのチェックアウトが必要です。リリース版 `.app` は未公証（macOS 13/14：初回起動時は右クリック →「開く」、macOS 15+：システム設定 → プライバシーとセキュリティ →「このまま開く」）で、ローカル AOT ツールチェーンは同梱しません。補助ツール（`libzakuro_ios.a`、`3ds2apple-pack`、`devpush`、チェックアウト方式の 3dsrecomp）のビルドには Rust/cargo（`libzakuro_ios.a` には `aarch64-apple-ios` target も）が必要です。ビルド済みバイナリがあれば Deploy 自体に cargo は不要です（[`scripts/README.md`](scripts/README.md) の Requirements 参照）。Hybrid と Large のレイアウトでは、オンスクリーン ボタンがサイドバー画面に重なることがあります——Edit layout を使うか Single/Side/Original に切り替えてください。ゲームパッドの互換性はコントローラーによって異なる場合があります。スキンを選ぶとウィンドウ全体に描画され、スキン有効時はスキンのレイアウトが優先されます（プリセット・比率・Swap は上書きしません）。非対応のスキン フィルターは GPU パスで警告してスキップされ、読み戻しでは全チェーンが維持されます。スキン使用時、アプリのマージン Quick ボタンはスキンのアートの上に描画され、アプリが Quick を描くときはスキンの SAVE/LOAD チップが抑制されます。操作ボタンが非表示でアンカーなしのカスタム Quick の場合のみ、スキンのチップが表示されます。Amiibo タグは Documents/Amiibo の自前の 540 バイト .bin から読み込みます。自分で用意した NFC キー ファイル（amiitool 互換 160 バイトの `key_retail.bin` 形式を `Documents/Amiibo/Keys/` に置くか「ファイル」App からインポート）がある場合、暗号化された市販ダンプは書き戻し前バックアップの後に暗号化されたまま読み書きでき、バックアップの復元とフォーマットに対応します。キーがない場合は読み取り専用（キャラクターは見えますが、書き込みはセッション中のメモリのみで保存されません）のままです。キーは端末内にのみ保持され、同梱・ダウンロード・ログ記録・アップロードは行われません。アプリは本体のシステム `keys.bin` を読み取らず、ハードウェアからキーを派生しません。誤ったキーや破損したダンプは、読み取り専用へ黙ってフォールバックせずエラーとして報告されます。合法に所有するキーとダンプのみを使用してください。復号済みダンプへの書き込みは flush 時に読み込んだ .bin へ書き戻され、その前に Documents/Amiibo/Backups へコピーされます。モーションは既定でオフです。Device motion は、本体の加速度計とジャイロを読み取るゲーム向けに CoreMotion から生の 3 軸モーション入力（重力 + 角速度、ヨーを含む）を供給し、タッチ傾きパッドは 2 軸チルトのままです。感度・デッドゾーン・最大傾き・X/Y 反転はタッチ傾きパッドにのみ適用されます（0.6.6 に再キャリブレーション機能はなく、タッチ傾きパッドは離すと中央に戻り、Device motion は生入力です）。一時停止・メニュー・キーボード・編集・バックグラウンド・タイトル終了時にモーション入力はゼロになります。生のモーション データは記録・アップロードされません。アクセスが拒否された場合やデータが届かない場合、入力は 0 のままでソースは自動で切り替わりません（シミュレータでは Device motion は利用できません）。コントローラー モーションは含まれません。本リリースでは、特定タイトルの 3 軸モーションの動作は検証していません。本リリースでは、特定タイトルの 3 軸モーションの動作は検証していません。チートはユーザー提供の Citra/Azahar `.txt` ファイルで、ゲーム内メニューのみで管理します（データベースの同梱・ダウンロードなし、データ パッチが対象、ゲーム コードを書き換えるコードは AOT ビルドを遅くする場合があります）。診断エクスポートは `Documents/Diagnostics/` にローカル レポートを書き込み、共有する場合のみ共有されます。機能に依存する前に、[制限](https://hfykratos.github.io/3ds2apple/#limits)と [FAQ](https://hfykratos.github.io/3ds2apple/#faq)の全文をお読みください。

iOS アプリと各ランチャーの About ページおよび著作権表示は、0.6.1 以降 GPL-3.0-or-later（0.6.0 以前は Apache-2.0）と記載し、コンプライアンス記録にリンクしています。

**ライセンスとコンプライアンス：** [LICENSE](LICENSE) · [NOTICE](NOTICE) · [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md)（GPLv3 コンプライアンスと Azahar/Citra の表示）· [THIRD_PARTY.md](THIRD_PARTY.md) · [licenses/Apache-2.0.txt](licenses/Apache-2.0.txt)。

## リンク

[公式サイト](https://hfykratos.github.io/3ds2apple/) · [プレスキット](https://hfykratos.github.io/3ds2apple/press/) · [リリース](https://github.com/HFYKratos/3ds2apple/releases) · [v0.6.6 リリースノート](https://github.com/HFYKratos/3ds2apple/releases/tag/v0.6.6) · [FAQ](https://hfykratos.github.io/3ds2apple/#faq) · [Discussions](https://github.com/HFYKratos/3ds2apple/discussions) · [Issues](https://github.com/HFYKratos/3ds2apple/issues) · [コントリビュート](CONTRIBUTING.md) · [リリース方針](CONTRIBUTING.md#release-policy) · [ソース](https://github.com/HFYKratos/3ds2apple)

<sub>オープンソースの成果の上に成り立っています：Zakuro、3dsrecomp、MoltenVK、Impactor、apple-codesign、pocket-native、Azahar Emulator と Citra Emulator Project（NWM_UDS ローカルワイヤレス実装と関連サービス stub の翻訳、Android タッチオーバーレイの参照データ、画面レイアウト規則、ボタン コンポーネント、HID/モーションおよびチート エンジンの挙動参照を GPL-3.0-or-later で実装）、LLVM。実機でビルドをテストしてくださるすべての方に感謝します。</sub>
