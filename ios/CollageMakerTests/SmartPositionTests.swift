import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import CollageMaker

struct SmartPositionTests {
    #if targetEnvironment(simulator) && arch(x86_64)
    static let visionRuns = false
    #else
    static let visionRuns = true
    #endif

    @Test func focusIsCenteredInTheVisibleWindowAndClampedAtEdges() {
        // 4000×3000 cover-filled into a 100×100 cell is 133.33×100: only x overflows.
        // Centering focus 0.6: (50 − 0.6 × 133.33) / (100 − 133.33) = 0.9.
        let rotated = PhotoTransform(positionX: 0.5, positionY: 0.25, rotationDegrees: 90, scale: 1.5)
        let landscape = SmartPosition.transform(
            focus: CGPoint(x: 0.6, y: 0.95), imageSize: CGSize(width: 4000, height: 3000),
            cellSize: CGSize(width: 100, height: 100), current: rotated
        )
        #expect(abs(landscape.positionX - 0.9) < 0.0001)
        #expect(landscape.positionY == 0.25, "An axis without overflow keeps its value.")
        #expect(landscape.rotationDegrees == 90)
        #expect(landscape.scale == 1.5)

        // Focus 0.8 would need p = 1.7; the image cannot move past its edge.
        let edge = SmartPosition.transform(
            focus: CGPoint(x: 0.8, y: 0.5), imageSize: CGSize(width: 4000, height: 3000),
            cellSize: CGSize(width: 100, height: 100), current: PhotoTransform()
        )
        #expect(edge.positionX == 1)

        // 3000×4000 into 200×100 is 200×266.67: only y overflows.
        // (50 − 0.3 × 266.67) / (100 − 266.67) = 0.18.
        let portrait = SmartPosition.transform(
            focus: CGPoint(x: 0.1, y: 0.3), imageSize: CGSize(width: 3000, height: 4000),
            cellSize: CGSize(width: 200, height: 100), current: PhotoTransform()
        )
        #expect(portrait.positionX == 0.5)
        #expect(abs(portrait.positionY - 0.18) < 0.0001)
    }

    @Test func focusPrefersFacesThenPeopleThenSaliency() throws {
        let faces = [CGRect(x: 0.1, y: 0.2, width: 0.1, height: 0.1), CGRect(x: 0.5, y: 0.3, width: 0.1, height: 0.1)]
        let person = CGRect(x: 0.6, y: 0.1, width: 0.2, height: 0.8)
        let salient = CGRect(x: 0.7, y: 0.7, width: 0.2, height: 0.2)
        // The union of both faces spans x 0.1–0.6 and y 0.2–0.4.
        let facePoint = try #require(SmartPosition.focus(faces: faces, people: [person], salient: [salient]))
        #expect(abs(facePoint.x - 0.35) < 0.0001)
        #expect(abs(facePoint.y - 0.3) < 0.0001)
        let personPoint = try #require(SmartPosition.focus(faces: [], people: [person], salient: [salient]))
        #expect(abs(personPoint.x - 0.7) < 0.0001)
        #expect(abs(personPoint.y - 0.34) < 0.0001, "Head height: 0.1 + 0.3 × 0.8.")
        let salientPoint = try #require(SmartPosition.focus(faces: [], people: [], salient: [salient]))
        #expect(abs(salientPoint.x - 0.8) < 0.0001)
        #expect(SmartPosition.focus(faces: [], people: [], salient: [CGRect(x: 0, y: 0, width: 1, height: 1)]) == nil)
        #expect(SmartPosition.focus(faces: [], people: [], salient: []) == nil)
    }

    @Test func applyMovesOnlyPhotosWithFocusInTheirAssignedSlots() throws {
        let layout = try GridLayout(
            id: "pair", name: "Pair", photoCount: 2, rows: [1], columns: [1, 1],
            areas: [["a", "b"]], aspectRatio: 2, platforms: []
        )
        let wide = ProjectPhoto(id: UUID(), imageFilename: "wide.jpg", pixelWidth: 4000, pixelHeight: 1000)
        let other = ProjectPhoto(id: UUID(), imageFilename: "other.jpg", pixelWidth: 4000, pixelHeight: 1000)
        var project = CollageProject(id: UUID(), name: "Pair", createdAt: Date(), updatedAt: Date())
        project.photos = [wide, other]
        project.settings.gap = 0
        try project.selectLayout(layout)
        // Swap so slot b holds `wide`; the result must follow the photo, not the slot order.
        try project.swapPhotos(fromArea: "a", toArea: "b")
        let moved = try SmartPosition.apply(focus: [wide.id: CGPoint(x: 0.25, y: 0.5)], to: project, layout: layout)
        let slots = Dictionary(uniqueKeysWithValues: moved.positions.map { ($0.area, $0) })
        // Square cells; 4:1 photo overflows 4× its height. (h/2 − 0.25 × 4h) / (h − 4h) = 1/6.
        #expect(slots["b"]?.photoID == wide.id)
        #expect(abs((slots["b"]?.transform.positionX ?? 0) - 1.0 / 6) < 0.0001)
        #expect(slots["a"]?.transform == PhotoTransform())
    }

    /// Runs real Vision object saliency on a synthetic image with one detailed object
    /// in its upper-right region and flat gray elsewhere. Intel simulators cannot create
    /// Vision inference contexts, so this runs on devices and Apple silicon simulators.
    @Test(.enabled(if: SmartPositionTests.visionRuns))
    func visionFindsAnOffCenterSubject() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "smart-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: url) }
        let width = 1200, height = 800
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(gray: 0.55, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        // CGContext has a bottom-left origin: y 450–650 is the image's upper part.
        for row in 0..<10 {
            for column in 0..<10 {
                let red = (row + column).isMultiple(of: 2)
                context.setFillColor(red ? CGColor(red: 0.9, green: 0.1, blue: 0.1, alpha: 1) : CGColor(gray: 1, alpha: 1))
                context.fill(CGRect(x: 850 + column * 20, y: 450 + row * 20, width: 20, height: 20))
            }
        }
        try Self.write(try #require(context.makeImage()), to: url, type: .png)

        let focus = try #require(try await PhotoFocusAnalyzer.analyze(url: url))
        // The object's center is (950/1200, 250/800) = (0.79, 0.31) with a top-left origin.
        #expect(focus.x > 0.6, "focus=\(focus)")
        #expect(focus.y < 0.5, "focus=\(focus)")
    }

    /// Device timing for the 16-photo limit: camera-sized JPEGs, each with a detailed patch
    /// in a different place, analyzed one at a time as the app does.
    @Test(.enabled(if: SmartPositionTests.visionRuns))
    func sixteenCameraPhotosAnalyzeSequentially() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "smart-16-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        var urls: [URL] = []
        for index in 0..<16 {
            let context = try #require(CGContext(
                data: nil, width: 3024, height: 4032, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.setFillColor(CGColor(gray: 0.5, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 3024, height: 4032))
            let origin = CGPoint(x: 200 + (index % 4) * 600, y: 300 + (index / 4) * 900)
            for cell in 0..<64 {
                context.setFillColor(cell.isMultiple(of: 3) ? CGColor(red: 0.1, green: 0.3, blue: 0.9, alpha: 1) : CGColor(gray: 1, alpha: 1))
                context.fill(CGRect(x: origin.x + CGFloat(cell % 8) * 60, y: origin.y + CGFloat(cell / 8) * 60, width: 60, height: 60))
            }
            let url = directory.appending(path: "\(index).jpg")
            try Self.write(try #require(context.makeImage()), to: url, type: .jpeg)
            urls.append(url)
        }
        let clock = ContinuousClock()
        var found = 0
        let elapsed = try await clock.measure {
            for url in urls {
                if try await PhotoFocusAnalyzer.analyze(url: url) != nil { found += 1 }
            }
        }
        // Detection quality is covered above; these small striped patches are for timing,
        // and a photo without a clear subject correctly stays centered.
        print("Smart Position 16-photo analysis: \(elapsed), focus found for \(found) of 16")
        #expect(elapsed < .seconds(60))
    }

    private static func write(_ image: CGImage, to url: URL, type: UTType) throws {
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
    }
}
