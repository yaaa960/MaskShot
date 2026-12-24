import Foundation
import ImageIO
import UniformTypeIdentifiers

enum Problem: String, Error {
    case format, read, oversized, analysis
    case save = "saveError"
    case original, copy
}

struct Source {
    let url: URL
    let image: CGImage
    let path: String
    private let fileID: AnyHashable?
    var size: CGSize { CGSize(width: image.width, height: image.height) }

    init(url: URL, image: CGImage) {
        self.url = url
        self.image = image
        path = Self.resolved(url)
        fileID = Self.identifier(url)
    }

    private static func resolved(_ url: URL) -> String {
        url.standardizedFileURL.resolvingSymlinksInPath().path.precomposedStringWithCanonicalMapping.lowercased()
    }

    private static func identifier(_ url: URL) -> AnyHashable? {
        (try? url.resourceValues(forKeys: [.fileResourceIdentifierKey]))?.fileResourceIdentifier as? AnyHashable
    }

    func checkDestination(_ dest: URL) throws {
        guard Self.resolved(dest) != path, fileID == nil || Self.identifier(dest) != fileID else {
            throw Problem.original
        }
    }
}

enum ImageLoader {
    static let types: [UTType] = [.png, .jpeg, .heic]
    static func load(_ url: URL) throws -> Source {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            if let type = UTType(filenameExtension: url.pathExtension), !types.contains(type) {
                throw Problem.format
            }
            throw Problem.read
        }
        return Source(url: url, image: try decode(source))
    }

    static func decode(_ source: CGImageSource) throws -> CGImage {
        guard let type = CGImageSourceGetType(source), types.contains(where: { $0.identifier == type as String })
        else { throw Problem.format }
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int, min(width, height) > 0
        else { throw Problem.read }
        guard max(width, height) <= 16000 else { throw Problem.oversized }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(width, height),
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
            CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete
        else { throw Problem.read }
        return image
    }
}
