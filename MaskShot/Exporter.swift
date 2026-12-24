import Foundation
import ImageIO
import UniformTypeIdentifiers

enum Exporter {
    // Only pixels from this new bitmap can reach either output. Never copy source properties.
    static func render(_ image: CGImage, regions: [Region], opaque: Bool = false) throws -> CGImage {
        guard
            let context = CGContext(
                data: nil, width: image.width, height: image.height,
                bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw Problem.save }
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        if opaque {
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(bounds)
        } else {
            context.clear(bounds)
        }
        context.draw(image, in: bounds)
        context.setShouldAntialias(false)
        context.setBlendMode(.copy)
        context.setFillColor(gray: 0, alpha: 1)
        for region in regions where region.enabled {
            let rect = region.rect.integral.intersection(bounds)
            guard !rect.isEmpty else { continue }
            context.fill(
                CGRect(x: rect.minX, y: bounds.height - rect.maxY, width: rect.width, height: rect.height))
        }
        guard let result = context.makeImage() else { throw Problem.save }
        return result
    }

    static func data(_ image: CGImage, regions: [Region], jpeg: Bool) throws -> Data {
        let result = try render(image, regions: regions, opaque: jpeg)
        let buffer = NSMutableData()
        let type: UTType = jpeg ? .jpeg : .png
        guard let dest = CGImageDestinationCreateWithData(buffer, type.identifier as CFString, 1, nil)
        else { throw Problem.save }
        var options: [CFString: Any] = [kCGImageDestinationEmbedThumbnail: false]
        if jpeg { options[kCGImageDestinationLossyCompressionQuality] = 0.97 }
        CGImageDestinationAddImage(dest, result, options as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw Problem.save }
        return try stripped(buffer as Data, jpeg: jpeg)
    }

    // Image I/O can synthesize fresh EXIF even for an empty bitmap.
    // Parse only our own encoder's output, keeping the compressed pixels intact.
    private static func stripped(_ data: Data, jpeg: Bool) throws -> Data {
        let start = jpeg ? 2 : 8
        guard data.count > start else { throw Problem.save }
        var output = Data(data.prefix(start))
        var offset = start
        if jpeg {
            while offset + 4 <= data.count {
                guard data[offset] == 0xff else { throw Problem.save }
                let marker = data[offset + 1]
                if marker == 0xda {
                    output.append(data[offset...])
                    return output
                }
                let length = Int(data[offset + 2]) * 256 + Int(data[offset + 3])
                let end = offset + 2 + length
                guard length >= 2, end <= data.count else { throw Problem.save }
                if !(0xe0...0xef).contains(marker) && marker != 0xfe {
                    output.append(data[offset..<end])
                }
                offset = end
            }
        } else {
            while offset + 12 <= data.count {
                let length = data[offset..<offset + 4].reduce(0) { $0 * 256 + Int($1) }
                let end = offset + 12 + length
                guard end <= data.count else { throw Problem.save }
                let name = String(decoding: data[offset + 4..<offset + 8], as: UTF8.self)
                if ["IHDR", "PLTE", "IDAT", "IEND", "sRGB", "gAMA", "cHRM", "tRNS"].contains(name) {
                    output.append(data[offset..<end])
                }
                if name == "IEND" { return output }
                offset = end
            }
        }
        throw Problem.save
    }

    static func write(_ source: Source, regions: [Region], to url: URL, jpeg: Bool) throws {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        try source.checkDestination(url)
        let bytes = try data(source.image, regions: regions, jpeg: jpeg)
        try source.checkDestination(url)
        try bytes.write(to: url, options: .atomic)
    }
}
