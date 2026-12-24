# MaskShot

A single-window macOS app for redacting screenshots locally. Open a PNG, JPEG or HEIC image, review the suggested regions, then drag over anything the app missed. Preview the result before saving a new PNG or JPEG, or copying a flattened PNG.

**Always review the entire image.** Automatic detection can miss text or mark unrelated content. Names, street addresses, passwords and faces need manual review. An unchecked box leaves that area visible.

![Editor with fictional data](docs/Editor.png)

## Run locally

Open MaskShot.xcodeproj in Xcode with Swift Testing support, choose the MaskShot scheme and My Mac, then press ⌘R. Deployment target is macOS 14.0. No external packages, accounts or network entitlements are required.

```sh
xcodebuild -project MaskShot.xcodeproj -scheme MaskShot -destination 'platform=macOS' -derivedDataPath build build
xcodebuild -project MaskShot.xcodeproj -scheme MaskShot -destination 'platform=macOS' -derivedDataPath build test
```

Try [a fictional example](docs/Sample.png) and compare it with the [masked output](docs/Sample-masked.png). The example contains an email, two phone numbers, IPv4, IPv6 and a QR code. Vision results may vary with the OS and image quality.

## 日本語

画像を開き、赤い枠を確認します。枠のない場所をドラッグすると手動で追加できます。既存の枠に重ねて追加するには「隠す枠を追加」を押します。プレビューで見落としがないか確認してから別名で保存してください。詳しくは[使い方と設計](docs/DESIGN.md)と[検証記録](docs/PROGRESS.md)をご覧ください。

## 简体中文

打开图片后，请逐一检查红色遮盖框。拖动鼠标即可补充遗漏的区域。自动检测可能漏掉个人信息，请在预览中仔细检查整张图片，再另存或复制。

## License

[MIT](LICENSE)
