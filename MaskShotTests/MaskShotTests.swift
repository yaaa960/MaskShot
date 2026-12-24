import AppKit
import CoreImage
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import MaskShot

struct MatchTests {
    @Test(arguments: [
        ("taro@example.com", Kind.email), ("taro @ example.com", .email),
        ("ｔａｒｏ＠ｅｘａｍｐｌｅ．ｃｏｍ", .email),
        ("090-0000-0000", .phone), ("(03) 0000 0000", .phone), ("０９０－００００－００００", .phone),
        ("+81 90 0000 0000", .phone), ("10000000000", .phone), ("+86 100 0000 0000", .phone),
        ("+1 202 555 0100", .phone), ("+12345678", .phone), ("+123456789012345", .phone),
        ("192.0.2.10", .ipv4), ("255.0.255.0", .ipv4), ("2001:db8::1", .ipv6),
        ("2001:0db8:0000:0000:0000:0000:0000:0001", .ipv6), ("::1", .ipv6),
        ("::ffff:192.0.2.10", .ipv6),
    ])
    func accepts(_ input: String, _ kind: Kind) {
        let hits = Detectors.scan(input)
        #expect(hits.map(\.kind) == [kind])
        #expect(hits.first?.range == input.startIndex..<input.endIndex)
    }

    @Test(arguments: [
        "taro@example", "example.com", "12:34:56", "2026-12-24", "2026/12/24",
        "090000000000", "310000000000", "100000000000", "+1234567890123456",
        "12345678", "256.0.2.10", "1.2.3.4.5", "2001:::db8", "12:34:56:78", "2001::db8::1",
    ])
    func rejects(_ input: String) { #expect(Detectors.scan(input).isEmpty) }

    @Test func sourceMapping() throws {
        let text = "👩‍💻 日本語 連絡先：ｔａｒｏ＠example.com，電話：０９０－００００－００００"
        let hits = Detectors.scan(text)
        try #require(hits.count == 2)
        #expect(text[hits[0].range] == "ｔａｒｏ＠example.com")
        #expect(text[hits[1].range] == "０９０－００００－００００")
    }
}

struct GeometryTests {
    let size = CGSize(width: 1000, height: 500)
    @Test func flipAndScale() {
        let r = CGRect(x: 0.25, y: 0.5, width: 0.5, height: 0.25)
        #expect(Geometry.pixels(r, in: size) == CGRect(x: 250, y: 125, width: 500, height: 125))
        for factor: CGFloat in [0.25, 1, 2, 4] {
            #expect(
                Geometry.point(CGPoint(x: 30 * factor, y: 90 * factor), scale: factor, size: size)
                    == CGPoint(x: 30, y: 90))
        }
    }
    @Test func marginFallbackAndClip() {
        let line = CGRect(x: 0, y: 0.75, width: 1, height: 0.25)
        let narrow = CGRect(x: 0.3, y: 0.75, width: 0.24, height: 0.25)
        for part in [nil, narrow] {
            #expect(
                Geometry.mask(line: line, part: part, fraction: 0.5, size: size)
                    == CGRect(x: 0, y: 0, width: 1000, height: 144))
        }
        let part = CGRect(x: 0.25, y: 0.75, width: 0.25, height: 0.25)
        #expect(
            Geometry.mask(line: line, part: part, fraction: 0.5, size: size)
                == CGRect(x: 231, y: 0, width: 288, height: 144))
    }
    @Test func mergeAcrossBridge() {
        let rect = CGRect(x: 0, y: 0, width: 20, height: 10)
        let items = [0, 30, 15, 50].map { Region(kind: .phone, rect: rect.offsetBy(dx: CGFloat($0), dy: 0)) }
        let result = Geometry.merge(items + [Region(kind: .email, rect: rect)])
        #expect(result.count == 3)
        #expect(result.contains { $0.kind == .phone && $0.rect.width == 50 })
    }
    @Test func constrainMovement() {
        let original = CGRect(x: 10, y: 10, width: 200, height: 40)
        #expect(
            Geometry.move(original, from: .zero, to: CGPoint(x: -900, y: 610), in: size)
                == CGRect(x: 0, y: 460, width: 200, height: 40))
    }
}

private func white(_ w: Int = 120, _ h: Int = 80) throws -> CGContext {
    let ctx = try #require(
        CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    ctx.setFillColor(gray: 1, alpha: 1)
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    return ctx
}

private func encoded(_ image: CGImage, _ type: UTType = .jpeg, orientation: Int = 1) throws -> CGImageSource {
    let data = NSMutableData()
    let dest = try #require(CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil))
    let properties: [CFString: Any] = [
        kCGImagePropertyOrientation: orientation,
        kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 35.0, kCGImagePropertyGPSLatitudeRef: "N"],
        kCGImagePropertyExifDictionary: [kCGImagePropertyExifUserComment: "fixture-secret"],
        kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFArtist: "fixture-artist"],
        kCGImageDestinationEmbedThumbnail: true,
    ]
    CGImageDestinationAddImage(dest, image, properties as CFDictionary)
    try #require(CGImageDestinationFinalize(dest))
    return try #require(CGImageSourceCreateWithData(data, nil))
}

private func rgba(_ image: CGImage, _ x: Int, _ y: Int) throws -> [UInt8] {
    let ctx = try white(1, 1)
    ctx.setBlendMode(.copy)
    ctx.draw(image, in: CGRect(x: -x, y: y + 1 - image.height, width: image.width, height: image.height))
    let data = try #require(ctx.data?.assumingMemoryBound(to: UInt8.self))
    return (0..<4).map { data[$0] }
}

struct ImageTests {
    @Test(arguments: [1, 2, 3, 4, 5, 6, 7, 8])
    func exifOrientation(_ orientation: Int) throws {
        let ctx = try white()
        ctx.setFillColor(gray: 0, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 40, width: 60, height: 40))
        let src = try encoded(#require(ctx.makeImage()), orientation: orientation)
        let image = try ImageLoader.decode(src)
        #expect(image.width == (orientation > 4 ? 80 : 120))
        #expect(image.height == (orientation > 4 ? 120 : 80))
        let right = [2, 3, 6, 7].contains(orientation)
        let bottom = [3, 4, 7, 8].contains(orientation)
        let pixel = try rgba(image, right ? image.width - 10 : 10, bottom ? image.height - 10 : 10)
        #expect(pixel[0] < 10)
    }

    @Test func formatsAndLimit() throws {
        let image = try #require(white().makeImage())
        for type: UTType in [.png, .jpeg, .heic] {
            let result = try ImageLoader.decode(encoded(image, type))
            #expect(result.width == image.width)
        }
        let other = try encoded(image, .tiff)
        #expect(throws: Problem.format) { try ImageLoader.decode(other) }
        let large = try encoded(#require(white(16001, 2).makeImage()), .png)
        #expect(throws: Problem.oversized) { try ImageLoader.decode(large) }
    }

    @Test(arguments: [false, true])
    func exportIsFlattened(_ jpeg: Bool) throws {
        let input = try encoded(#require(white().makeImage()))
        let original = try #require(CGImageSourceCopyPropertiesAtIndex(input, 0, nil) as? [CFString: Any])
        #expect(original[kCGImagePropertyGPSDictionary] != nil)
        let image = try ImageLoader.decode(input)
        let marks = [
            Region(kind: .manual, rect: CGRect(x: 5.4, y: 3.5, width: 52, height: 31)),
            Region(kind: .phone, rect: CGRect(x: 80, y: 10, width: 25, height: 25), enabled: false),
        ]
        let data = try Exporter.data(image, regions: marks, jpeg: jpeg)
        let output = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        #expect(CGImageSourceGetCount(output) == 1)
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(output, 0, nil) as? [CFString: Any])
        #expect(properties[kCGImagePropertyGPSDictionary] == nil)
        #expect(properties[kCGImagePropertyExifDictionary] == nil)
        #expect(properties[kCGImagePropertyTIFFDictionary] == nil)
        // Image I/O returns the full raster when no embedded preview exists.
        // Check the actual containers that can carry an embedded thumbnail.
        if jpeg {
            for marker in UInt8(0xe0)...UInt8(0xef) {
                #expect(data.range(of: Data([0xff, marker])) == nil)
            }
        } else {
            for chunk in ["eXIf", "iTXt", "tEXt", "zTXt"] {
                #expect(data.range(of: Data(chunk.utf8)) == nil)
            }
        }
        #expect(data.range(of: Data("fixture-".utf8)) == nil)
        let decoded = try ImageLoader.decode(output)
        #expect(try rgba(decoded, 22, 20) == [0, 0, 0, 255])
        #expect(try rgba(decoded, 22, 60) == [255, 255, 255, 255])
        #expect(try rgba(decoded, 90, 20) == [255, 255, 255, 255])
        if !jpeg {
            #expect(try rgba(decoded, 5, 3) == [0, 0, 0, 255])
            #expect(try rgba(decoded, 57, 34) == [0, 0, 0, 255])
            #expect(try rgba(decoded, 58, 35) == [255, 255, 255, 255])
        }
    }

    @Test func protectOriginal() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let original = dir.appendingPathComponent("input.png")
        let alias = dir.appendingPathComponent("alias.png")
        let copy = dir.appendingPathComponent("copy.png")
        let bytes = try Exporter.data(#require(white().makeImage()), regions: [], jpeg: false)
        try bytes.write(to: original)
        try FileManager.default.linkItem(at: original, to: alias)
        let source = try ImageLoader.load(original)
        for url in [original, alias] {
            #expect(throws: Problem.original) { try Exporter.write(source, regions: [], to: url, jpeg: false) }
        }
        try Exporter.write(
            source, regions: [Region(kind: .manual, rect: CGRect(x: 0, y: 0, width: 30, height: 30))], to: copy,
            jpeg: false)
        #expect(try Data(contentsOf: original) == bytes)
        #expect(try Data(contentsOf: copy) != bytes)
    }

    @MainActor @Test func editingHistory() throws {
        let model = EditorModel()
        let rect = CGRect(x: 2, y: 6, width: 32, height: 24)
        model.reset(Source(url: URL(fileURLWithPath: "/fixture"), image: try #require(white().makeImage())))
        model.add(rect)
        let id = try #require(model.selection)
        #expect(model.dirty)
        model.change(id)
        #expect(model.activeCount == 0)
        model.undo()
        #expect(model.activeCount == 1)
        model.redo()
        #expect(model.activeCount == 0)
        model.selection = id
        model.deleteSelection()
        #expect(model.regions.isEmpty)
        #expect(!model.dirty)
        model.undo()
        model.add(rect)
        #expect(!model.canRedo)
        let automatic = Region(kind: .phone, rect: rect)
        model.commit([automatic])
        model.selection = automatic.id
        model.deleteSelection()
        #expect(model.regions.count == 1 && model.activeCount == 0)
        model.reset(nil)
        #expect(!model.canUndo && !model.canRedo && model.regions.isEmpty && model.source == nil)
    }
}
private func fixture(dark: Bool = false, tilt: CGFloat = 0, small: Bool = false, multiple: Bool = false) throws
    -> CGImage
{
    let width = 1440
    let height = 920
    let ctx = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(gray: dark ? 0.1 : 0.96, alpha: 1)
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    ctx.translateBy(x: 720, y: 460)
    ctx.rotate(by: tilt)
    ctx.translateBy(x: -720, y: -460)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    defer { NSGraphicsContext.restoreGraphicsState() }
    let ink = dark ? NSColor.white : NSColor(srgbRed: 0.1, green: 0.15, blue: 0.24, alpha: 1)
    let subtle = dark ? NSColor.lightGray : NSColor.gray
    let teal = NSColor(srgbRed: 0.02, green: 0.55, blue: 0.5, alpha: 1)
    (dark ? NSColor(white: 0.16, alpha: 1) : .white).setFill()
    NSBezierPath(roundedRect: CGRect(x: 66, y: 62, width: 1308, height: 796), xRadius: 28, yRadius: 28).fill()
    func line(
        _ s: String, _ x: Int, _ y: Int, _ size: CGFloat, _ color: NSColor, _ weight: NSFont.Weight = .regular
    ) {
        (s as NSString).draw(
            at: NSPoint(x: x, y: y),
            withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color])
    }
    line("アカウント情報", 130, 724, 52, ink, .bold)
    line("SAMPLE", 1125, 744, 32, teal, .bold)
    subtle.withAlphaComponent(0.3).setFill()
    NSBezierPath(rect: CGRect(x: 130, y: 680, width: 1180, height: 2)).fill()
    for (i, p) in [
        ("メール", "taro@example.com"), ("電話番号", "090-0000-0000"), ("手机号码", "＋８６ １００ ００００ ００００"),
        ("IPv4", "192.0.2.10"), ("IPv6", "2001:db8::1"),
    ].enumerated() {
        let y = 560 - i * 101
        line(p.0, 130, y, 32, subtle)
        line(p.1, 376, y, small ? 22 : 40, ink, .medium)
    }
    let filter = CIFilter(
        name: "CIQRCodeGenerator",
        parameters: ["inputMessage": Data("https://example.com".utf8), "inputCorrectionLevel": "M"])!
    let code = filter.outputImage!.transformed(by: .init(scaleX: 10, y: 10))
    let qr = CIContext(options: [.useSoftwareRenderer: true]).createCGImage(code, from: code.extent)!
    for y in (multiple ? [120, 445] : [370]) {
        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.fill(CGRect(x: 975, y: y - 25, width: 300, height: 300))
        ctx.interpolationQuality = .none
        ctx.draw(qr, in: CGRect(x: 1000, y: y, width: 250, height: 250))
    }
    if !multiple { line("QR コード", 1040, 275, 32, subtle) }
    return ctx.makeImage()!
}

@Suite(.serialized)
struct VisionTests {
    @Test func mixedLanguageImage() throws {
        let image = try fixture()
        let marks = try TextRecognizer.detect(image)
        #expect(marks.contains { $0.kind == .email && $0.rect.contains(CGPoint(x: 520, y: 335)) })
        #expect(marks.filter { $0.kind == .phone }.count == 2)
        #expect(marks.contains { $0.kind == .ipv4 })
        #expect(marks.contains { $0.kind == .ipv6 })
        #expect(marks.contains { $0.kind == .qr })
    }

    @Test func multipleQRCodesCannotBeReadAfterExport() throws {
        let image = try fixture(multiple: true)
        let marks = try TextRecognizer.detect(image)
        try #require(marks.filter { $0.kind == .qr }.count == 2)
        for jpeg in [false, true] {
            let data = try Exporter.data(image, regions: marks, jpeg: jpeg)
            let output = try ImageLoader.decode(#require(CGImageSourceCreateWithData(data as CFData, nil)))
            let rescanned = try TextRecognizer.detect(output)
            #expect(!rescanned.contains { $0.kind == .qr })
        }
    }

    @Test(arguments: ["dark", "tilted", "small"])
    func variedLayouts(_ variant: String) throws {
        let image = try fixture(
            dark: variant == "dark", tilt: variant == "tilted" ? 0.055 : 0, small: variant == "small")
        let marks = try TextRecognizer.detect(image)
        #expect(marks.contains { $0.kind == .email })
        #expect(marks.contains { $0.kind == .qr })
        #expect(marks.contains { $0.kind == .phone })
    }
}

struct ClipboardTests {
    @MainActor @Test func onlyMaskedPNGIsCopied() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let model = EditorModel()
        let image = try #require(white().makeImage())
        model.reset(Source(url: URL(fileURLWithPath: "/fixture.png"), image: image))
        model.add(CGRect(x: 1, y: 1, width: 55, height: 30))
        model.copy(to: board)
        for _ in 0..<200 where model.busy != nil { try await Task.sleep(for: .milliseconds(10)) }
        #expect(model.problem == nil)
        let data = try #require(board.data(forType: .png))
        #expect(board.pasteboardItems?.count == 1)
        #expect(board.pasteboardItems?.first?.types == [.png])
        let result = try ImageLoader.decode(#require(CGImageSourceCreateWithData(data as CFData, nil)))
        #expect(try rgba(result, 20, 15) == [0, 0, 0, 255])
        #expect(try rgba(result, 80, 65) == [255, 255, 255, 255])
    }
}
