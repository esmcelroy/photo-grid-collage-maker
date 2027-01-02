import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import CollageMaker

struct CleanupHintsTests {
    private func matrix(_ ids: [UUID], _ pairs: [(Int, Int, Double)]) -> (Int, Int) -> Double? {
        var table: [String: Double] = [:]
        for (i, j, d) in pairs { table["\(min(i, j))-\(max(i, j))"] = d }
        return { i, j in table["\(min(i, j))-\(max(i, j))"] }
    }

    @Test func groupsAreTransitiveOrderedAndOmitSinglePhotos() {
        let ids = (0..<6).map { _ in UUID() }
        // Import order A E B C F D: A≈B and B≈C chain even though A–C is far apart;
        // E≈F is a second group; D matches nothing. Unknown pairs never group.
        let distance = matrix(ids, [(0, 2, 0.15), (2, 3, 0.15), (0, 3, 0.3), (1, 4, 0.1), (3, 5, 0.8)])
        let groups = CleanupHints.nearDuplicateGroups(ids, distance: distance)
        #expect(groups == [[ids[0], ids[2], ids[3]], [ids[1], ids[4]]])
    }

    @Test func thresholdIsInclusiveAtPointTwo() {
        let ids = [UUID(), UUID(), UUID(), UUID()]
        let groups = CleanupHints.nearDuplicateGroups(ids, distance: matrix(ids, [(0, 1, 0.2), (2, 3, 0.2001)]))
        #expect(groups == [[ids[0], ids[1]]])
        #expect(CleanupHints.nearDuplicateGroups([UUID()], distance: { _, _ in 0 }).isEmpty)
        #expect(CleanupHints.nearDuplicateGroups([], distance: { _, _ in 0 }).isEmpty)
    }

    @Test func hintsNamePhotosByImportNumber() {
        let photos = (0..<6).map { ProjectPhoto(id: UUID(), imageFilename: "\($0).jpg", pixelWidth: 10, pixelHeight: 10) }
        let ids = photos.map(\.id)
        let distance = matrix(ids, [(0, 2, 0.1), (2, 3, 0.2), (1, 4, 0.05)])
        let hints = CleanupHints.hints(photoIDs: ids, distance: distance, utility: [ids[5]])
        #expect(hints.map { CleanupHints.message(for: $0, photos: photos) } == [
            "Photos 1, 3 and 4 look nearly the same.",
            "Photos 2 and 5 look nearly the same.",
            "Photo 6 looks like a screenshot or document.",
        ])
        #expect(Set(hints.map(\.id)).count == 3, "Each hint dismisses separately.")
    }

    /// Real revision-2 feature prints of synthetic scenes: an exact copy, an edited copy
    /// (3% crop, brighter, low-quality JPEG) and a different scene. Then 16-photo timing.
    @Test(.enabled(if: SmartPositionTests.visionRuns))
    func featurePrintDistancesSeparateEditsFromDifferentScenes() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "hints-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        func write(_ name: String, seed: Int, crop: CGFloat = 0, brighten: CGFloat = 0, quality: Double = 0.9) throws -> URL {
            let url = directory.appending(path: name)
            let image = try Self.scene(seed: seed, crop: crop, brighten: brighten)
            let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            #expect(CGImageDestinationFinalize(destination))
            return url
        }
        let original = try await PhotoFeaturePrintAnalyzer.analyze(url: write("a.jpg", seed: 1))
        let copy = try await PhotoFeaturePrintAnalyzer.analyze(url: write("b.jpg", seed: 1))
        let edited = try await PhotoFeaturePrintAnalyzer.analyze(url: write("c.jpg", seed: 1, crop: 0.03, brighten: 0.08, quality: 0.5))
        let other = try await PhotoFeaturePrintAnalyzer.analyze(url: write("d.jpg", seed: 2))
        let dCopy = try original.distance(to: copy), dEdited = try original.distance(to: edited), dOther = try original.distance(to: other)
        print("Feature print distances: copy \(dCopy), edited \(dEdited), different \(dOther)")
        #expect(dCopy < 0.05)
        #expect(dEdited <= CleanupHints.nearDuplicateDistance)
        #expect(dOther > CleanupHints.nearDuplicateDistance)

        var urls: [URL] = []
        for index in 0..<16 { urls.append(try write("t\(index).jpg", seed: 10 + index)) }
        let clock = ContinuousClock()
        let elapsed = try await clock.measure {
            for url in urls { _ = try await PhotoFeaturePrintAnalyzer.analyze(url: url) }
        }
        print("Cleanup hints 16-photo feature prints: \(elapsed)")
        #expect(elapsed < .seconds(60))
    }

    /// A 3024×4032 scene of sky, ground and seeded shapes, optionally cropped and brightened.
    private static func scene(seed: Int, crop: CGFloat, brighten: CGFloat) throws -> CGImage {
        let width = 3024, height = 4032
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        var state = UInt64(seed) &* 6364136223846793005 &+ 1442695040888963407
        func next() -> CGFloat {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(state >> 33) / CGFloat(1 << 31)
        }
        func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGColor {
            CGColor(red: min(r + brighten, 1), green: min(g + brighten, 1), blue: min(b + brighten, 1), alpha: 1)
        }
        // Crop by drawing the full scene scaled up about the center.
        let scale = 1 / (1 - crop)
        context.translateBy(x: CGFloat(width) / 2, y: CGFloat(height) / 2)
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -CGFloat(width) / 2, y: -CGFloat(height) / 2)
        context.setFillColor(color(next() * 0.4, 0.5 + next() * 0.3, 0.8))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(color(0.2 + next() * 0.3, 0.4 + next() * 0.3, 0.1))
        context.fill(CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height) * (0.3 + next() * 0.3)))
        for _ in 0..<14 {
            context.setFillColor(color(next(), next(), next()))
            let side = 200 + next() * 900
            let rect = CGRect(x: next() * CGFloat(width), y: next() * CGFloat(height), width: side, height: side * (0.5 + next()))
            if next() > 0.5 { context.fillEllipse(in: rect) } else { context.fill(rect) }
        }
        return try #require(context.makeImage())
    }
}
