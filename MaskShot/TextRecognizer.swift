import Vision

enum TextRecognizer {
    static func detect(_ image: CGImage) throws -> [Region] {
        let ocr = VNRecognizeTextRequest()
        ocr.recognitionLevel = .accurate
        ocr.usesLanguageCorrection = false
        ocr.recognitionLanguages = ["ja-JP", "zh-Hans", "zh-Hant", "en-US"]
        ocr.minimumTextHeight = 0
        let codes = VNDetectBarcodesRequest()
        codes.symbologies = [.qr]
        let handler = VNImageRequestHandler(cgImage: image, orientation: .up)
        try handler.perform([ocr, codes])
        guard let lines = ocr.results, let barcodes = codes.results else { throw Problem.analysis }
        let size = CGSize(width: image.width, height: image.height)
        var regions: [Region] = []
        var retries = 0
        for line in lines {
            guard let best = line.topCandidates(1).first else { continue }
            let string = best.string
            let matches = Detectors.scan(string)
            // OCR sometimes collapses a double colon into one. Retry the line in isolation.
            if retries < 24, !matches.contains(where: { $0.kind == .ipv6 }),
                Detectors.possibleIPv6(string)
            {
                retries += 1
                if let recovered = recoverIPv6(line.boundingBox, image: image, size: size) {
                    regions.append(recovered)
                }
            }
            for hit in matches {
                let box = try? best.boundingBox(for: hit.range)?.boundingBox
                let ratio = CGFloat(string[hit.range].count) / CGFloat(max(1, string.count))
                let rect = Geometry.mask(line: line.boundingBox, part: box, fraction: ratio, size: size)
                regions.append(Region(kind: hit.kind, rect: rect, value: hit.value))
            }
        }
        for code in barcodes {
            let box = Geometry.mask(line: code.boundingBox, part: nil, fraction: 1, size: size)
            regions.append(Region(kind: .qr, rect: box))
        }
        return Geometry.merge(regions)
    }

    private static func recoverIPv6(_ line: CGRect, image: CGImage, size: CGSize) -> Region? {
        let rect = Geometry.pixels(line, in: size)
        let crop = rect.insetBy(dx: -rect.height * 0.50, dy: -rect.height * 0.55).integral
            .intersection(CGRect(origin: .zero, size: size))
        guard !crop.isEmpty, let piece = image.cropping(to: crop) else { return nil }
        let retry = VNRecognizeTextRequest()
        retry.recognitionLevel = .accurate
        retry.usesLanguageCorrection = false
        retry.recognitionLanguages = ["en-US"]
        guard (try? VNImageRequestHandler(cgImage: piece).perform([retry])) != nil else { return nil }
        for result in retry.results ?? [] {
            guard let candidate = result.topCandidates(1).first,
                let match = Detectors.scan(candidate.string).first(where: { $0.kind == .ipv6 })
            else { continue }
            let box = Geometry.mask(line: line, part: nil, fraction: 1, size: size)
            return Region(kind: .ipv6, rect: box, value: match.value)
        }
        return nil
    }
}
