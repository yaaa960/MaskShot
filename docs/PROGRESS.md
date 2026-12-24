# 実装・検証記録

2026年12月24日、Mac上で版1.0のローカル実行版を作成。既存プロジェクトがなかったため、Xcodeプロジェクト、SwiftUIアプリ、Swift Testingターゲット、文字列カタログ、アイコン、設計資料を新規作成しました。原本のWordファイルは変更していません。

## 実行結果

Xcode 27.3、Apple Silicon、macOS 26.6.2。対象OSはmacOS 14.0以降です。開発環境では次のコマンドをプロジェクトのフォルダから実行しました。

```sh
xcodebuild -project MaskShot.xcodeproj -scheme MaskShot -destination 'platform=macOS' -derivedDataPath ../../work/build build
xcodebuild -project MaskShot.xcodeproj -scheme MaskShot -destination 'platform=macOS' -derivedDataPath ../../work/build test
xcodebuild -project MaskShot.xcodeproj -scheme MaskShot -destination 'platform=macOS' -derivedDataPath ../../work/build -configuration Release build
codesign --verify --deep --strict --verbose=2 ../MaskShot.app
codesign -d --entitlements - ../MaskShot.app
```

ビルドおよび署名検証成功。Release版はarm64とx86_64を収録し、このMacでの起動を確認しました。署名の権限はApp Sandboxとユーザーが選択したファイルの読み書きだけです。ネットワークの送信・受信権限はありません。外部パッケージの依存はありません。Appleの公証や外部公開は行っていません。

## 自動テスト

5スイート、16テストすべて成功しました。テストデータは架空の値です。

| 対象 | 確認内容 |
|---|---|
| MatchTests | 検出する18例、除外する15例、全角文字と絵文字が混在する行の範囲対応 |
| GeometryTests | 座標変換、拡大率、15%の余白、行全体への切り替え、重複統合、移動範囲 |
| ImageTests | EXIFの8方向、PNG・JPEG・HEIC、非対応形式と上限超過、黒塗り画素、無効枠、メタデータとサムネイルの除去、元画像とハードリンク保護、履歴 |
| VisionTests | 混在言語のサンプル6件、暗い背景、小さい文字、傾いた画像、QRコード2個の検出と黒塗り後の再解析 |
| ClipboardTests | テスト専用クリップボードへの出力はPNG1件のみ。黒塗りの内外を画素で確認 |

Image I/Oは新規ビットマップにも画像寸法や色空間のEXIFを付けることがあるため、出力ファイルから除去します。サムネイル生成APIは埋め込みサムネイルがない場合にも元画像を返すことがあったため、テストでは埋め込みに使われるJPEGセグメントおよびPNGチャンクの有無も直接検査しています。

## 画面の確認と残る確認事項

- アプリと同じSwiftUIビューをテスト用ウィンドウに載せ、ライト・ダークと3言語の表示を確認しました。掲載画像はこのビューに架空データを表示したものです。
- テスト用ウィンドウにマウスイベントを入力し、枠の追加・移動・右下角のサイズ変更、チェック解除とプレビュー切り替えを確認しました。
- 実アプリのウィンドウ自動操作はタイムアウトしました。Finderからのファイルドロップ、実際の開く・保存パネル、別アプリへの貼り付け、終了時の未保存確認と再起動、ネットワークを切った状態での一連の操作、macOS 14実機での動作は未確認です。
- 自動検出の精度は画像とOSによって変わります。保存前には画面全体を確認してください。試し方は[使い方と設計](DESIGN.md)にあります。
