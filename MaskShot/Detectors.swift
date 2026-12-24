import Darwin
import Foundation

enum Kind: String, CaseIterable {
    case email, phone, ipv4, ipv6, qr, manual

    var symbol: String {
        switch self {
        case .email: return "envelope"
        case .phone: return "phone"
        case .ipv4, .ipv6: return "network"
        case .qr: return "qrcode"
        case .manual: return "rectangle.dashed"
        }
    }
}

struct Region: Identifiable, Equatable {
    let id = UUID()
    let kind: Kind
    var rect: CGRect
    var value = ""
    var enabled = true
    var manual: Bool { kind == .manual }
    var hint: String {
        switch kind {
        case .email:
            let parts = value.split(separator: "@")
            guard parts.count == 2 else { return "•••" }
            return String(parts[0].prefix(min(2, max(0, parts[0].count - 1)))) + "***@"
                + parts[1].trimmingCharacters(in: .whitespaces)
        case .phone: return "••• ••• " + value.filter(\.isNumber).suffix(4)
        case .ipv4: return value.split(separator: ".").prefix(2).joined(separator: ".") + ".•••.•••"
        case .ipv6: return value.prefix(4) + "…"
        case .qr, .manual: return ""
        }
    }
}

struct Hit {
    let kind: Kind
    let range: Range<String.Index>
    let value: String
}

enum Detectors {
    private static let rules: [(Kind, NSRegularExpression)] = {
        let patterns: [(Kind, String)] = [
            (.email, #"[a-z0-9.!#$%&'*+/=?^_\x60{|}~-]+\s*@\s*[a-z0-9-]+(?:\.[a-z0-9-]+)+"#),
            (
                .ipv6,
                #"(?<![a-f0-9:])(?:[a-f0-9]{0,4}:){2,8}(?:[0-9]{1,3}(?:\.[0-9]{1,3}){3}|[a-f0-9]{0,4})(?![a-f0-9:])"#
            ),
            (.ipv4, #"(?<![0-9.])(?:[0-9]{1,3}\.){3}[0-9]{1,3}(?![0-9]|\.[0-9])"#),
            (
                .phone,
                #"(?<![0-9+])(?:\+[1-9](?:[ ()-]*[0-9]){7,14}|\(?0(?:[ ()-]*[0-9]){9,10}|1(?:[ ()-]*[0-9]){10})(?![0-9])"#
            ),
        ]
        return patterns.map { ($0.0, try! NSRegularExpression(pattern: $0.1, options: [.caseInsensitive])) }
    }()

    static func possibleIPv6(_ text: String) -> Bool {
        let folded = text.folding(options: .widthInsensitive, locale: nil)
        return folded.contains(":") && folded.filter(\.isHexDigit).count >= 4
            && (folded.filter { $0 == ":" }.count >= 2 || folded.contains { $0.isHexDigit && $0.isLetter })
    }

    // Track each UTF-16 unit back to the original grapheme, including after an emoji.
    static func scan(_ text: String) -> [Hit] {
        var normalized = ""
        var indices: [String.Index] = []
        for i in text.indices {
            let folded = String(text[i]).folding(options: .widthInsensitive, locale: nil)
            let value = ["‐", "‑", "–", "−", "ー", "—"].contains(folded) ? "-" : folded
            normalized.append(value)
            indices.append(contentsOf: repeatElement(i, count: value.utf16.count))
        }
        var hits: [Hit] = []
        for (kind, regex) in rules {
            for match in regex.matches(in: normalized, range: NSRange(location: 0, length: indices.count)) {
                let ns = match.range
                guard let range = Range(ns, in: normalized) else { continue }
                let value = String(normalized[range])
                switch kind {
                case .ipv4:
                    guard value.split(separator: ".").allSatisfy({ UInt8($0) != nil }) else { continue }
                case .ipv6:
                    var addr = in6_addr()
                    guard inet_pton(AF_INET6, value, &addr) == 1 else { continue }
                case .phone:
                    let digits = value.filter(\.isNumber)
                    if value.hasPrefix("+81") && !(11...13).contains(digits.count) { continue }
                    if value.hasPrefix("+86") && !(digits.count == 13 && digits.hasPrefix("861")) { continue }
                default: break
                }
                let original = indices[ns.location]..<text.index(after: indices[NSMaxRange(ns) - 1])
                if kind == .ipv4 && hits.contains(where: { $0.kind == .ipv6 && $0.range.overlaps(original) }) {
                    continue
                }
                hits.append(Hit(kind: kind, range: original, value: value))
            }
        }
        return hits
    }
}
