import CoreGraphics
import Foundation
import Testing
@testable import CollageMaker

struct SmartArrangementTests {
    @Test func assignmentFindsTheMinimumTotalCost() {
        // Of the six permutations, only rows → columns (1, 0, 2) totals 5 (1 + 2 + 2).
        // In the second matrix the optimum is also (1, 0, 2) = 7, but taking row 0's
        // cheapest column first (1) forces 9 + 10 = 20, so a greedy pass fails it.
        #expect(SmartArrangement.assignment([[4, 1, 3], [2, 0, 5], [3, 2, 2]]) == [1, 0, 2])
        #expect(SmartArrangement.assignment([[1, 2, 9], [2, 10, 9], [9, 10, 3]]) == [1, 0, 2])
        #expect(SmartArrangement.assignment([[7]]) == [0])
        #expect(SmartArrangement.assignment([]) == [])
    }

    @Test func qualityMapsVisionScoresAndRanksUtilityImagesLowest() {
        #expect(SmartArrangement.quality(overallScore: 0.5, isUtility: false) == 0.75)
        #expect(SmartArrangement.quality(overallScore: -1, isUtility: false) == 0)
        #expect(SmartArrangement.quality(overallScore: 1.5, isUtility: false) == 1)
        #expect(SmartArrangement.quality(overallScore: 0.9, isUtility: true) == 0)
    }

    /// Slot a is the tall left column (200×400 with no gap); b and c are 200×200 squares.
    private func tallAndTwoSquares() throws -> GridLayout {
        try GridLayout(
            id: "tall-left", name: "Tall Left", photoCount: 3, rows: [1, 1], columns: [1, 1],
            areas: [["a", "b"], ["a", "c"]], aspectRatio: 1, platforms: []
        )
    }

    private func project(_ photos: [ProjectPhoto], layout: GridLayout) throws -> CollageProject {
        var project = CollageProject(id: UUID(), name: "Test", createdAt: Date(), updatedAt: Date())
        project.photos = photos
        project.settings.gap = 0
        try project.selectLayout(layout)
        return project
    }

    private func photo(_ width: Int, _ height: Int) -> ProjectPhoto {
        ProjectPhoto(id: UUID(), imageFilename: "\(UUID().uuidString).jpg", pixelWidth: width, pixelHeight: height)
    }

    @Test func shapeOutweighsQualityAndEditsFollowThePhoto() throws {
        let layout = try tallAndTwoSquares()
        let square = photo(1000, 1000), portrait = photo(1000, 2000), landscape = photo(2000, 1000)
        var start = try project([square, portrait, landscape], layout: layout)
        let zoomed = PhotoTransform(positionX: 0.2, positionY: 0.7, rotationDegrees: 0, scale: 2)
        start.positions[0].transform = zoomed
        // Portrait in the tall slot, square and landscape in the squares:
        // shape 2·ln 2 = 1.386, quality −(0 × 1 + 1 × 0.5 + 1 × 0.5) = −1, total 0.386.
        // The better-scoring square in the tall slot instead: shape 3 × 1.386 = 4.159,
        // quality −1.5, total 2.659. So the low-quality portrait keeps the tall slot.
        let arranged = try SmartArrangement.arrange(
            start, layout: layout, quality: [square.id: 1, portrait.id: 0, landscape.id: 1]
        )
        let slots = Dictionary(uniqueKeysWithValues: arranged.positions.map { ($0.area, $0) })
        #expect(slots["a"]?.photoID == portrait.id)
        // b and c cost the same for both; the tie goes to import order (landscape was in c).
        #expect(slots["b"]?.photoID == square.id)
        #expect(slots["c"]?.photoID == landscape.id)
        #expect(arranged.positions.map(\.area) == layout.areaNames)
        #expect(slots["b"]?.transform == zoomed, "The square's zoom moved with it from slot a.")
        #expect(slots["a"]?.transform == PhotoTransform())
        try arranged.validate(catalog: LayoutCatalog(layouts: [layout]))
    }

    @Test func betterPhotosGoInLargerSlotsAndMissingScoresAreNeutral() throws {
        // A 2×2 square a at the top left of a 3×3 grid, five single-cell squares around it.
        let layout = try GridLayout(
            id: "big-corner", name: "Big Corner", photoCount: 6, rows: [1, 1, 1], columns: [1, 1, 1],
            areas: [["a", "a", "b"], ["a", "a", "c"], ["d", "e", "f"]], aspectRatio: 1, platforms: []
        )
        let photos = (0..<6).map { _ in photo(1200, 1200) }
        let start = try project(photos, layout: layout)
        // Every shape fits exactly, so only quality × relative size (1 for a, 0.25 elsewhere)
        // matters. Photo 3 scores highest and takes a; photo 0 moves to photo 3's slot d,
        // which is the smallest change from import order.
        let quality: [UUID: Double] = [photos[0].id: 0.2, photos[1].id: 0.2, photos[2].id: 0.2,
                                       photos[3].id: 0.9, photos[5].id: 0.2]
        let arranged = try SmartArrangement.arrange(start, layout: layout, quality: quality)
        #expect(arranged.positions.map(\.photoID) == [3, 1, 2, 0, 4, 5].map { photos[$0].id })

        // Photo 4 has no score, so it ranks at 0.5 and beats every 0.2 photo to slot a.
        var lower = quality
        lower[photos[3].id] = 0.2
        let neutral = try SmartArrangement.arrange(start, layout: layout, quality: lower)
        #expect(neutral.positions.first { $0.area == "a" }?.photoID == photos[4].id)
    }

    @Test func aQuarterTurnCountsAsTheRotatedShape() throws {
        let layout = try tallAndTwoSquares()
        // A landscape photo turned 90° shows as portrait, so it takes the tall slot from
        // the unrotated square, which was there in import order.
        let square = photo(1000, 1000), turned = photo(2000, 1000), other = photo(1000, 1000)
        var start = try project([square, turned, other], layout: layout)
        start.positions[1].transform.rotationDegrees = -270
        let arranged = try SmartArrangement.arrange(start, layout: layout, quality: [:])
        let slots = Dictionary(uniqueKeysWithValues: arranged.positions.map { ($0.area, $0) })
        #expect(slots["a"]?.photoID == turned.id)
        #expect(slots["a"]?.transform.rotationDegrees == -270)
        #expect(SmartArrangement.aspect(of: turned, rotationDegrees: 180) == 2)
        #expect(SmartArrangement.aspect(of: turned, rotationDegrees: 90) == 0.5)
    }

    @Test func arrangeRejectsADifferentLayout() throws {
        let layout = try tallAndTwoSquares()
        var other = try project([photo(10, 10), photo(10, 10), photo(10, 10)], layout: layout)
        other.selectedLayoutID = "something-else"
        #expect(throws: CollageValidationError.self) {
            try SmartArrangement.arrange(other, layout: layout, quality: [:])
        }
    }

    /// Real Vision aesthetics scoring, plus device timing for the 16-photo limit.
    @Test(.enabled(if: SmartPositionTests.visionRuns))
    func sixteenCameraPhotosScoreSequentially() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "arrange-16-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        var urls: [URL] = []
        for index in 0..<16 {
            let context = try #require(CGContext(
                data: nil, width: 3024, height: 4032, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            let hue = CGFloat(index) / 16
            context.setFillColor(CGColor(red: hue, green: 0.5, blue: 1 - hue, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 3024, height: 4032))
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fillEllipse(in: CGRect(x: 400 + index * 80, y: 1200, width: 1400, height: 1400))
            let url = directory.appending(path: "\(index).jpg")
            try SmartPositionTests.write(try #require(context.makeImage()), to: url, type: .jpeg)
            urls.append(url)
        }
        let clock = ContinuousClock()
        var scores: [Double] = []
        let elapsed = try await clock.measure {
            for url in urls { scores.append(try await PhotoQualityAnalyzer.analyze(url: url).quality) }
        }
        print("Suggest Arrangement 16-photo scoring: \(elapsed), scores \(scores.map { ($0 * 100).rounded() / 100 })")
        #expect(scores.count == 16)
        #expect(scores.allSatisfy { (0...1).contains($0) })
        #expect(elapsed < .seconds(60))
    }
}
