import CoreGraphics
import Foundation
import Vision

/// Smart Position moves each photo inside its slot so a detected focus point sits at the
/// center of the visible window. Only `positionX`/`positionY` change; rotation and zoom are
/// kept, and an axis without overflow keeps its current value. Originals are never modified.
enum SmartPosition {
    /// `focus` is normalized to the upright image, top-left origin. Positions use the same
    /// object-position semantics as `PhotoGeometry`: x = (cell − image) × positionX.
    static func transform(
        focus: CGPoint, imageSize: CGSize, cellSize: CGSize, current: PhotoTransform
    ) -> PhotoTransform {
        let cover = max(cellSize.width / imageSize.width, cellSize.height / imageSize.height)
        var next = current
        next.positionX = position(focus.x, image: imageSize.width * cover, cell: cellSize.width) ?? current.positionX
        next.positionY = position(focus.y, image: imageSize.height * cover, cell: cellSize.height) ?? current.positionY
        return next
    }

    /// Solves (cell − image) × p + focus × image = cell / 2 for p, clamped to the image edges.
    private static func position(_ focus: CGFloat, image: CGFloat, cell: CGFloat) -> Double? {
        let overflow = cell - image
        guard overflow < -0.5 else { return nil }
        return Double(min(max((cell / 2 - focus * image) / overflow, 0), 1))
    }

    /// Applies every known focus point to the project's current slot assignment.
    static func apply(focus: [UUID: CGPoint], to project: CollageProject, layout: GridLayout) throws -> CollageProject {
        let geometry = try CollageGeometry(layout: layout, canvasSize: layout.compositionSize, settings: project.settings)
        let cells = Dictionary(uniqueKeysWithValues: geometry.cells.map { ($0.area, $0.frame.size) })
        let photos = Dictionary(uniqueKeysWithValues: project.photos.map { ($0.id, $0) })
        var next = project
        for index in next.positions.indices {
            let position = next.positions[index]
            guard let point = focus[position.photoID], let photo = photos[position.photoID],
                  let cell = cells[position.area] else { continue }
            next.positions[index].transform = transform(
                focus: point,
                imageSize: CGSize(width: photo.pixelWidth, height: photo.pixelHeight),
                cellSize: cell,
                current: position.transform
            )
        }
        return next
    }

    /// Faces first, then people, then object saliency. Rectangles are normalized with a
    /// top-left origin. Returns nil when nothing useful was found.
    static func focus(faces: [CGRect], people: [CGRect], salient: [CGRect]) -> CGPoint? {
        if let union = union(faces) {
            return CGPoint(x: union.midX, y: union.midY)
        }
        if let union = union(people) {
            // A person's head is near the top of the body box; keep it in view.
            return CGPoint(x: union.midX, y: union.minY + union.height * 0.3)
        }
        if let union = union(salient), union.width * union.height < 0.9 {
            return CGPoint(x: union.midX, y: union.midY)
        }
        return nil
    }

    private static func union(_ rects: [CGRect]) -> CGRect? {
        let valid = rects.filter { !$0.isEmpty && $0.minX.isFinite && $0.minY.isFinite }
        guard let first = valid.first else { return nil }
        return valid.dropFirst().reduce(first) { $0.union($1) }
    }
}

/// On-device Vision analysis of a bounded copy of each original. Results are cached per
/// photo ID: originals are immutable once imported, so a layout change reuses them.
actor PhotoFocusAnalyzer {
    static let shared = PhotoFocusAnalyzer()
    static let analysisPixelSize = 1024

    private enum Result { case focus(CGPoint), none }
    private var cache: [UUID: Result] = [:]

    /// Any decode or Vision failure yields nil, so one photo cannot block the others.
    func focus(photoID: UUID, url: URL) async -> CGPoint? {
        if let cached = cache[photoID] {
            if case let .focus(point) = cached { return point }
            return nil
        }
        let point = try? await Self.analyze(url: url)
        cache[photoID] = point.map(Result.focus) ?? Result.none
        return point
    }

    static func analyze(url: URL) async throws -> CGPoint? {
        // The downsample applies EXIF orientation, so Vision sees the upright image.
        let image = try CollagePreviewLoader.downsample(at: url, maximumPixelSize: analysisPixelSize)
        let faces = (try? await DetectFaceRectanglesRequest().perform(on: image, orientation: nil)) ?? []
        var humans = DetectHumanRectanglesRequest()
        humans.upperBodyOnly = false
        let people = faces.isEmpty ? ((try? await humans.perform(on: image, orientation: nil)) ?? []) : []
        var salient: [CGRect] = []
        if faces.isEmpty, people.isEmpty {
            // Objectness finds foreground objects. Attention saliency was tested too, but on
            // device it spread across most of an image with one off-center subject.
            let saliency = try await GenerateObjectnessBasedSaliencyImageRequest().perform(on: image, orientation: nil)
            salient = saliency.salientObjects.map { topLeft($0.boundingBox.cgRect) }
        }
        return SmartPosition.focus(
            faces: faces.map { topLeft($0.boundingBox.cgRect) },
            people: people.map { topLeft($0.boundingBox.cgRect) },
            salient: salient
        )
    }

    /// Vision rectangles are normalized with a lower-left origin.
    private static func topLeft(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: 1 - rect.maxY, width: rect.width, height: rect.height)
    }
}
