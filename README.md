# melos-app

名古屋経済大学の学生ポータル「MELOS」をもっと使いやすくする、学生向け非公式アプリ（開発中）。

## これは何か
MELOS は時間割、休講・補講、お知らせ、履修、レポート、出欠、試験、単位・GPA など、学生生活に必要な情報が集まる学生ポータルです。melos-app は、その情報を学生の手元で読みやすく並べ直すための非公式アプリです。公式アプリではなく、大学公式の提供でもありません。

## なぜ作るのか
原本のポータルは情報が多く、目的の情報まで何度も画面を移動する必要があります。特に朝の確認（今日の授業、休講・補講、新しいお知らせ）が手間でした。本アプリは、まず朝に見る情報を一画面に集め、次に週の時間割、通知へと進める順序で並べます。見た目を整えるだけでなく、確認の手順そのものを短くすることが目的です。

## 機能一覧
未ログイン時はログイン画面を表示し、確認済みの資格情報は端末の secure storage にのみ保存します。ログイン画面とマイページには「パスワードを保存する」スイッチがあり、既定でオンです。オフにするとパスワードはメモリ内にのみ保持し、端末には保存しません。アプリに示例课程或通知を埋め込まず、読み取りに失敗した場合は前回のデータを残して表示し、「これは{time}のデータです。更新に失敗しました。」と表示します。キャッシュがない場合のみエラー表示します。

### コア 12 機能
- 時間割：週の時間割をグリッドで表示する。ホームの「次の授業」カードに次の授業の時間・科目・担当教員を表示する（教室は解析できた場合のみ表示する）。授業がない日や授業終了後はその旨を表示する。
- 休講・補講：当日の休講と補講を一覧で知らせる。更新後に自分の時間割と比べ、新しい休講・補講・教室変更があればホーム上部の変更カードで知らせ、ローカル通知を一度だけ送る。
- 履修登録状況：登録済みの科目と単位数を確認できる。
- 授業ポートフォリオ：授業ごとの資料と課題への入口をまとめる。
- レポート：提出物の一覧と締切を確認できる。
- 出欠：授業ごとの出欠状況を確認できる。
- 試験時間割：試験期間の時間割を表示する。
- 単位：修得単位の内訳を確認できる。
- GPA：GPA の推移を確認できる。
- お知らせ：大学からのお知らせを一覧で読む。
- すべて：上記以外の機能への入口を一か所に集める。
- バス：学校校车（田県神社前駅 ↔ 大学）时刻表与下一班车倒计时。时刻表为官网静态数据，断网也可查看。（数据来源：名古屋経済大学官网 https://www.nagoya-ku.ac.jp/access/schoolbus.php ，ダイヤ改正 2025-09-27）

### 低頻度の機能
- マッピング済みの機能は「すべて」タブにまとめます。読み取り専用の入口は対応するセマンティック HTML をネイティブ表示し、書き込み操作は内蔵 MELOS WebView で行います。

### 書き込み操作について
- 履修登録、レポート提出、各種申請などの書き込み操作は、本アプリから直接行いません。原本の MELOS ページ内でのみ操作し、アプリからは送信しません。

## 技術スタック
- Flutter（対象：iOS / Android / Web / Windows。macOS / Linux のアプリ用 runner は未作成）
- Material 3（Flutter 原生 UI）：AppBar、Card、NavigationBar、Chip、Badge、ListTile などの標準部品
- 言語切替：日本語（既定）/ 中文 / English

## 三言語対応
- 画面の言語はマイページで切り替えます。既定は日本語です。
- 画面文言は日本語・中国語・英語の文言表で切り替えます。
- 言語ごとの文言は文言表に集約し、画面側に直書きしません。

## 開発状況とロードマップ
- 現在：ログイン首屏、端末内 secure storage、ポータルへの直達、ネイティブ読み取り画面とバス（校车时刻表）页面、ホームの「次の授業」カード、休講・補講・教室変更の差分提醒を実装しています。「休講補講参照」ページを解析して休講・補講を読み取り、自分の時間割と比べて新しい休講・補講・教室変更があればホーム上部の変更カードで知らせ、ローカル通知を一度だけ送ります（当日の休講は「次の授業」カードでも飛ばします）。解析形式は実ポータル DOM では未検証で、取得・解析が不完全な場合はホームに「今回の更新を確認できませんでした」と表示します。解析仕様と検証制限は [docs/portal-mapping.md](docs/portal-mapping.md) を参照してください。
- 次の段階：許可された真機ログインで実ポータルの読み取り構造を検証し、実データを含めずに対応形式を確認します。
- CI は Windows、Android、iOS のビルドを検証します。署名や配布は実施しません。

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

### ビルド修正履歴
- 2026-12-15（1.4.4+10）：全機能面の多角度レビュー（第四輪）で見つけた 4 件を修正しました。①休講・補講データを未取得のまま差分チェックが走ると、空の一覧で基線が上書きされ、後で取得した既存の休講・補講がすべて「新規変更」と誤報される問題を修正（未取得の間は不完全扱いにし、差分も基線更新もしない）。あわせて、初回基線に含まれる当日の休講が「次の授業」カードのスキップへ次回起動まで反映されない問題も修正。②認証情報の読み込みで想定外の保存層例外が起きると「確認中」のまま固まる問題を、復旧画面へ落とすよう修正。③見出し行のないお知らせ表で先頭行のお知らせが読み飛ばされていた問題を修正。④時間割解析が連結 HTML の先頭の表を採っていたのを、対象 iframe 側（文書の後方）の表を採るようお知らせ解析と規約を統一。テストは 180 件に増加。
- 2026-12-15（1.4.3+9）：自己検証レポート §3 の残件 6 項目を処理しました。①休講・補講の日付で年が省略された場合（M/D・M月D日）は前年・当年・翌年から今日に最も近い日を選ぶようにし、12 月取得の翌年 1 月の補講が当年 1 月に化ける問題を修正。②お知らせ解析は候補表をすべて集め、見出し明示の表を優先・同格では iframe 側を優先して、主文書側の別表を取り違えないように変更（休講解析の表選択も同方針）。③時間割の時限見出しは「第N限」「N時限」全角数字も受理。④ログイン送信スクリプトはクリック発火後に成功を返し、待機中にページが再読み込みされた場合はエラーとして扱う。⑤手動送信キャプチャ時のロック取得失敗を無視せず、未追跡フラグに切り替える。⑥ログアウト時の Web Storage 消去を全プラットフォームで試行し、未実装（Windows の現行プラグイン）では許容する。Windows の画面過曝（HDR 取り込み経路の問題）は実機検証なしには変更しない方針を維持。テストは 174 件に増加。
- 2026-12-15（1.4.2+8）：ログイン修正の自己検証で見つけた 3 点を訂正しました。①送信スクリプトが置いていた `window._melosSilentLogin` は、認証情報キャプチャ側が読む `window.__melosSilentLogin` と名前がずれていて、自動送信が手動送信と誤認されていました（サイレントログイン失敗時に誤ったバナー表示と状態の詰まりが発生）。名前を統一し回帰テストを追加しました。②`_flowExecutionKey` はログインフォーム内ではなく TopForm にあり、`loadPortletPost` も参照しないため、それを待つ処理（実質空転）を削除しました。③ポータル画面の WebView を包んでいた `IgnorePointer` を外し、失敗時に案内される「ポータルで手動で再試行」が実際に操作できるようにしました。
- 2026-12-15：ポータルログインの送信処理を修正しました。実測したログインページの `<button type="submit">ログイン</button>`（name・id なし）をクリックする方式に変更し、ログインフォームの出現を約 10 秒まで待ってから、ネイティブの value setter で userName/password を設定して input/change イベントを送ります。手動ログインと headless のサイレントログインの同時実行を排他制御し、直近のログイン失敗理由をログインページに小さく表示します。バージョンを 1.4.1+7 に上げました。
- 2026-12-13：iOS の CocoaPods trunk CDN source と最低対応 iOS 15.0 を明示しました。Platform builds workflow では Windows、Android APK、iOS 未署名アプリを Actions artifacts として 7 日間保存します。
- 2026-12-13：iOS CI で trunk specs が古く `OrderedSet (~> 6.0.3)` を解決できなかったため、ビルド前の処理を `pod install --repo-update` に変更し、修正後の Platform builds で Windows、Android APK、iOS 未署名アプリを再生成します。

## 校徽と著作権
- アプリアイコンは名古屋経済大学公式サイトの大学マーク（[デザインマニュアルと配布元](https://www.nagoya-ku.ac.jp/info/design-logo/)）を使用しています。
- マークの著作権は学校法人市邨学園および名古屋経済大学に帰属します。本アプリは非公式の学生プロジェクトです。

## 貢献とフィードバック
- 不具合の報告や提案は、GitHub の Issues で受け付けます。再現手順、期待する表示、実際の表示を書いてください。
- コードの提案は Pull Request で受け付けます。変更は小さく分け、コミットメッセージは中国語で書きます。DESIGN.md と .github/copilot-instructions.md の決まりに従ってください。
- 実在の個人情報を含む報告や提案はしないでください。

## ライセンス
- MIT License。詳細は LICENSE を参照してください。
- 本ソフトウェアは学生による非公式アプリです。校章の著作権は名古屋経済大学に帰属します。

## 中文简介
- melos-app 是为名古屋经济大学学生做的非官方 MELOS 门户应用。登录凭据只保存在本机 secure storage；登录页与设置页有「记住密码」开关（默认开启），关闭时密码只留内存、不落盘；不内置虚构课表或通知。只读页面在支持的语义 HTML 结构下原生呈现，写操作只在原门户 WebView 中完成。新增「校车」页：田県神社前站 ↔ 大学的校车时刻表与下一班车倒计时，时刻表来自大学官网最新官方数据，断网也可查看。校徽使用已获授权的官网标志，版权归名古屋经济大学所有。

## Introduction in English
- melos-app is an unofficial student app for the MELOS portal of Nagoya University of Economics. Credentials are stored only in local secure storage when the Remember password switch is on (it is on by default and shared by the login and settings pages); when it is off, the password is kept in memory only and never written to disk. The app ships no fictional timetable or notices. Supported read-only semantic HTML is rendered natively; unsupported pages show an error and clear stale results. Write operations stay in the embedded portal WebView. The interface supports Japanese, Chinese, and English. A new Bus page shows the school bus timetable (Tagata-jinja-mae Station ↔ University) with a live countdown to the next bus; the timetable is static data transcribed from the university's official site and works offline.
