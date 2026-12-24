import Foundation

// Rectangles in the editor are always in upright image pixels, origin at top left.
enum Geometry {
    static func pixels(_ vision: CGRect, in size: CGSize) -> CGRect {
        CGRect(
            x: vision.minX * size.width, y: (1 - vision.maxY) * size.height,
            width: vision.width * size.width, height: vision.height * size.height)
    }

    static func mask(line: CGRect, part: CGRect?, fraction: CGFloat, size: CGSize) -> CGRect {
        var chosen = line
        if let part, !part.isEmpty, part.width >= line.width * fraction * 0.5 {
            chosen = part
        }
        let box = pixels(chosen, in: size)
        let margin = box.height * 0.15
        return box.insetBy(dx: -margin, dy: -margin).integral.intersection(CGRect(origin: .zero, size: size))
    }

    static func merge(_ items: [Region]) -> [Region] {
        var result: [Region] = []
        for var item in items where !item.rect.isEmpty {
            while let i = result.firstIndex(where: {
                $0.kind == item.kind && !$0.rect.intersection(item.rect).isEmpty
            }) {
                item.rect = item.rect.union(result.remove(at: i).rect)
            }
            result.append(item)
        }
        return result.sorted {
            $0.rect.minY == $1.rect.minY ? $0.rect.minX < $1.rect.minX : $0.rect.minY < $1.rect.minY
        }
    }

    static func point(_ p: CGPoint, scale: CGFloat, size: CGSize) -> CGPoint {
        CGPoint(x: min(size.width, max(0, p.x / scale)), y: min(size.height, max(0, p.y / scale)))
    }

    static func between(_ a: CGPoint, _ b: CGPoint) -> CGRect {
        CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    static func move(_ r: CGRect, from a: CGPoint, to b: CGPoint, in size: CGSize) -> CGRect {
        CGRect(
            x: max(0, min(size.width - r.width, r.minX + b.x - a.x)),
            y: max(0, min(size.height - r.height, r.minY + b.y - a.y)), width: r.width, height: r.height)
    }
}
