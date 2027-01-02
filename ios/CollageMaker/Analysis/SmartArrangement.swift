import CoreGraphics
import Foundation
import Vision

/// Suggest Arrangement reassigns the current layout's slots. Like the web app's
/// `suggestPhotoArrangement`, photo shape comes first and better photos go in larger slots,
/// but the native version solves the whole assignment at once instead of greedily.
/// Each photo keeps its crop, rotation and zoom when it moves, as it does in a swap.
enum SmartArrangement {
    /// Shape mismatch outweighs quality: a portrait photo never trades a tall slot for a wide
    /// one just because it scores better, while near-square shapes can still trade on quality.
    static let shapeWeight = 2.0
    /// Photos without a score (Vision unavailable or failed) rank in the middle.
    static let neutralQuality = 0.5
    /// Breaks exact ties toward import order, the order a layout change uses.
    static let tieBreak = 1e-6

    /// Cost of putting a photo with `photoAspect` and `quality` (0…1) into a slot with
    /// `slotAspect` whose area is `relativeSize` of the largest slot.
    static func cost(photoAspect: Double, quality: Double, slotAspect: Double, relativeSize: Double) -> Double {
        shapeWeight * abs(log(photoAspect) - log(slotAspect)) - quality * relativeSize
    }

    static func arrange(_ project: CollageProject, layout: GridLayout, quality: [UUID: Double]) throws -> CollageProject {
        guard layout.photoCount == project.photos.count, project.selectedLayoutID == layout.id else {
            throw CollageValidationError.invalid("The arrangement must use the project's layout.")
        }
        let geometry = try CollageGeometry(layout: layout, canvasSize: layout.compositionSize, settings: project.settings)
        let cells = layout.areaNames.compactMap { area in geometry.cells.first { $0.area == area } }
        let largest = cells.map { $0.frame.width * $0.frame.height }.max() ?? 1
        let transforms = Dictionary(uniqueKeysWithValues: project.positions.map { ($0.photoID, $0.transform) })
        let costs = project.photos.enumerated().map { row, photo in
            let transform = transforms[photo.id] ?? PhotoTransform()
            return cells.enumerated().map { column, cell in
                cost(
                    photoAspect: aspect(of: photo, rotationDegrees: transform.rotationDegrees),
                    quality: quality[photo.id] ?? neutralQuality,
                    slotAspect: cell.frame.width / cell.frame.height,
                    relativeSize: cell.frame.width * cell.frame.height / largest
                ) + (row == column ? 0 : tieBreak)
            }
        }
        let slotForPhoto = assignment(costs)
        var photoForSlot = [UUID](repeating: project.photos[0].id, count: cells.count)
        for (row, column) in slotForPhoto.enumerated() { photoForSlot[column] = project.photos[row].id }
        var next = project
        next.positions = zip(layout.areaNames, photoForSlot).map { area, photoID in
            PhotoPosition(photoID: photoID, area: area, transform: transforms[photoID] ?? PhotoTransform())
        }
        return next
    }

    /// The shape the photo shows in its slot: a quarter turn swaps width and height.
    static func aspect(of photo: ProjectPhoto, rotationDegrees: Double) -> Double {
        let ratio = Double(photo.pixelWidth) / Double(photo.pixelHeight)
        return Int((rotationDegrees / 90).rounded()).isMultiple(of: 2) ? ratio : 1 / ratio
    }

    /// Minimum-cost perfect assignment of rows to columns (Hungarian method, O(n³)).
    /// Returns the column for each row.
    static func assignment(_ cost: [[Double]]) -> [Int] {
        let n = cost.count
        guard n > 0 else { return [] }
        var u = [Double](repeating: 0, count: n + 1)
        var v = [Double](repeating: 0, count: n + 1)
        var rowOfColumn = [Int](repeating: 0, count: n + 1)
        var way = [Int](repeating: 0, count: n + 1)
        for row in 1...n {
            rowOfColumn[0] = row
            var column0 = 0
            var minimum = [Double](repeating: .infinity, count: n + 1)
            var used = [Bool](repeating: false, count: n + 1)
            repeat {
                used[column0] = true
                let row0 = rowOfColumn[column0]
                var delta = Double.infinity
                var column1 = 0
                for column in 1...n where !used[column] {
                    let reduced = cost[row0 - 1][column - 1] - u[row0] - v[column]
                    if reduced < minimum[column] {
                        minimum[column] = reduced
                        way[column] = column0
                    }
                    if minimum[column] < delta {
                        delta = minimum[column]
                        column1 = column
                    }
                }
                for column in 0...n {
                    if used[column] {
                        u[rowOfColumn[column]] += delta
                        v[column] -= delta
                    } else {
                        minimum[column] -= delta
                    }
                }
                column0 = column1
            } while rowOfColumn[column0] != 0
            repeat {
                let column1 = way[column0]
                rowOfColumn[column0] = rowOfColumn[column1]
                column0 = column1
            } while column0 != 0
        }
        var result = [Int](repeating: 0, count: n)
        for column in 1...n { result[rowOfColumn[column] - 1] = column - 1 }
        return result
    }

    /// Vision's overall aesthetics score runs from −1 to 1. Utility images such as
    /// screenshots and receipts rank lowest whatever their score.
    static func quality(overallScore: Float, isUtility: Bool) -> Double {
        isUtility ? 0 : min(max((Double(overallScore) + 1) / 2, 0), 1)
    }
}

/// On-device Vision aesthetics scoring of a bounded copy of each original, cached per photo.
/// Suggest Arrangement uses the quality; cleanup hints use the utility flag.
actor PhotoQualityAnalyzer {
    struct Scores: Equatable, Sendable {
        let quality: Double
        let isUtility: Bool
    }

    static let shared = PhotoQualityAnalyzer()

    private var cache: [UUID: Scores?] = [:]

    /// Any decode or Vision failure yields nil, so the photo ranks as neutral.
    func scores(photoID: UUID, url: URL) async -> Scores? {
        if let cached = cache[photoID] { return cached }
        let scores = try? await Self.analyze(url: url)
        cache.updateValue(scores, forKey: photoID)
        return scores
    }

    func quality(photoID: UUID, url: URL) async -> Double? {
        await scores(photoID: photoID, url: url)?.quality
    }

    static func analyze(url: URL) async throws -> Scores {
        let image = try CollagePreviewLoader.downsample(at: url, maximumPixelSize: PhotoFocusAnalyzer.analysisPixelSize)
        let result = try await CalculateImageAestheticsScoresRequest().perform(on: image, orientation: nil)
        return Scores(
            quality: SmartArrangement.quality(overallScore: result.overallScore, isUtility: result.isUtility),
            isUtility: result.isUtility
        )
    }
}
