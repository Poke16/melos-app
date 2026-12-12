# melos-app

名古屋経済大学の学生ポータル「MELOS」をもっと使いやすくする、学生向け非公式アプリ（開発中）。

## これは何か
MELOS は時間割、休講・補講、お知らせ、履修、レポート、出欠、試験、単位・GPA など、学生生活に必要な情報が集まる学生ポータルです。melos-app は、その情報を学生の手元で読みやすく並べ直すための非公式アプリです。公式アプリではなく、大学公式の提供でもありません。

## なぜ作るのか
原本のポータルは情報が多く、目的の情報まで何度も画面を移動する必要があります。特に朝の確認（今日の授業、休講・補講、新しいお知らせ）が手間でした。本アプリは、まず朝に見る情報を一画面に集め、次に週の時間割、通知へと進める順序で並べます。見た目を整えるだけでなく、確認の手順そのものを短くすることが目的です。

## 機能一覧
開発中のため、まずは骨格（画面と遷移）を作り、データ接続は後で行います。以下が対象とする機能です。

### コア 11 機能
- 時間割：週の時間割をグリッドで表示する。
- 休講・補講：当日の休講と補講を一覧で知らせる。
- 履修登録状況：登録済みの科目と単位数を確認できる。
- 授業ポートフォリオ：授業ごとの資料と課題への入口をまとめる。
- レポート：提出物の一覧と締切を確認できる。
- 出欠：授業ごとの出欠状況を確認できる。
- 試験時間割：試験期間の時間割を表示する。
- 単位：修得単位の内訳を確認できる。
- GPA：GPA の推移を確認できる。
- お知らせ：大学からのお知らせを一覧で読む。
- すべて：上記以外の機能への入口を一か所に集める。

### 低頻度の機能
- 証明書発行、各種申請、学費・奨学金、図書館、キャリア支援など、毎日は使わない機能は「すべて」タブにまとめ、必要になったときに開く形にします。骨格段階では入口だけを用意し、中身は開発中表示とします。

### 書き込み操作について
- 履修登録、レポート提出、各種申請などの書き込み操作は、本アプリから直接行いません。該当する機能を開くと、原本の MELOS ページへ案内します。理由は二つあります。第一に、書き込み結果の責任範囲を明確にするためです。第二に、骨格段階では読み取り表示に集中し、誤操作の余地を残さないためです。書き込み対応は、読み取りが安定した後の課題とします。

## 技術スタック
- Flutter（対象：iOS / Android / Web / Windows。macOS / Linux のアプリ用 runner は未作成）
- Material 3（Flutter 原生 UI）：AppBar、Card、NavigationBar、Chip、Badge、ListTile などの標準部品
- 言語切替：日本語（既定）/ 中文 / English

## 三言語対応
- 画面の言語はマイページで切り替えます。既定は日本語です。
- 骨格段階では、底部ナビゲーションと各ページのタイトルが切り替わります。詳細な文言の対応は、画面の実装と合わせて広げます。
- 言語ごとの文言は文言表に集約し、画面側に直書きしません。

## 開発状況とロードマップ
- 現在：開発中。五つのタブ、今日の授業カード、週の時間割、言語切替を実装しています。時間割は架空のサンプル表示に加え、ポータル WebView の HTML を端末内メモリで解析できます。認証後の実ポータル DOM は未検証のため、未対応の構造はエラー表示になります。解析仕様と検証制限は [docs/portal-mapping.md](docs/portal-mapping.md) を参照してください。
- 次の段階：真機で実ポータルの読み取りを検証し、安定した表示を確認してから取得元と更新時刻を明示します。
- その後：三端パッケージ。iOS、Android、Web での配布形態を整え、動作確認と利用手順をまとめます。

## ローカルで動かす
- 1. Flutter の安定版 SDK を用意し、PATH を通します。flutter doctor で確認します。
- 2. 依存関係を取得します：flutter pub get
- 3. 静的解析を実行します：flutter analyze
- 4. 実行します：flutter run（端末選択は各自の環境に合わせます。Web で試す場合は flutter run -d chrome を使います）
- Windows 版は Windows runner 上で flutter run -d windows を実行します。Windows / Android / iOS の CI はビルド確認のみで、署名や配布は行いません。
- 注意：このリポジトリには実在の個人情報は含まれません。表示される時間割や名前は架空のサンプルです。

## バージョンとビルド
- `pubspec.yaml` の `version: major.minor.patch+build` がアプリの唯一のバージョン情報源です。機能更新は minor、互換性を壊す変更は major、修正は patch を更新し、配布ビルドごとに `build` 番号を増やします。
- CI はこの値をそのまま使い、`--build-name` / `--build-number` で別の番号を指定しません。Release 公開と Pages 更新は CI から行わず、監査後に手動で行います。

## スクリーンショット
- 骨格のプレビュー画像ができたら、この節に貼ります。
- （ホーム画面：準備中）
- （時間割画面：準備中）

## 貢献とフィードバック
- 不具合の報告や提案は、GitHub の Issues で受け付けます。再現手順、期待する表示、実際の表示を書いてください。
- コードの提案は Pull Request で受け付けます。変更は小さく分け、コミットメッセージは中国語で書きます。DESIGN.md と .github/copilot-instructions.md の決まりに従ってください。
- 実在の個人情報を含む報告や提案はしないでください。

## ライセンス
- MIT License。詳細は LICENSE を参照してください。
- 本ソフトウェアは学生による非公式アプリです。校章の著作権は名古屋経済大学に帰属します。

## 中文简介
- melos-app 是为名古屋经济大学学生做的非官方 MELOS 门户应用（开发中），目标是把课表、停课补课、通知、学分与 GPA 等常用信息整理得更易读。第一版先做界面骨架与示例数据，写操作仍走原 MELOS 页面；技术栈为 Flutter Material 3（原生组件），支持日文、中文、英文切换。本软件是学生自制的非官方应用，校徽版权归名古屋经济大学所有。

## Introduction in English
- melos-app is an unofficial student app for the MELOS portal of Nagoya University of Economics (work in progress). It reorganizes timetables, class cancellations, notices, credits, and GPA into a readable cross-platform app built with Flutter Material 3. The first version is a UI skeleton with sample data only. Write operations still go through the original MELOS pages. The interface supports Japanese, Chinese, and English.
