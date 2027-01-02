import Foundation
import Vision

/// A note about the collage's photos. Hints never change the project; the user decides.
struct CleanupHint: Equatable, Identifiable, Sendable {
    enum Kind: String, Sendable { case nearDuplicates, screenshot }

    let kind: Kind
    /// In import order.
    let photoIDs: [UUID]

    var id: String { ([kind.rawValue] + photoIDs.map(\.uuidString)).joined(separator: ".") }
}

enum CleanupHints {
    /// Feature print revision 2 distances run from 0 to about 1.4; unrelated photos are near 1.
    /// On the iPhone 12, an edited copy (3% crop, brighter, low-quality JPEG) measured 0.018,
    /// but two different scenes drawn in the same style measured 0.26. A collage often uses
    /// several shots of one event on purpose, so only copies, edits and re-encodes (others
    /// report about 0.1, at most 0.22) should count as nearly the same.
    static let nearDuplicateDistance = 0.2

    /// Groups photos whose distance is at most `nearDuplicateDistance`, transitively, so a
    /// burst A≈B≈C is one group. `distance(i, j)` is nil when either photo has no print.
    /// Groups and their members keep import order; single photos are omitted.
    static func nearDuplicateGroups(_ ids: [UUID], distance: (Int, Int) -> Double?) -> [[UUID]] {
        var parent = Array(ids.indices)
        func root(_ index: Int) -> Int {
            var index = index
            while parent[index] != index {
                parent[index] = parent[parent[index]]
                index = parent[index]
            }
            return index
        }
        for i in ids.indices {
            for j in ids.indices where j > i {
                guard let d = distance(i, j), d <= nearDuplicateDistance else { continue }
                let (a, b) = (root(i), root(j))
                if a != b { parent[max(a, b)] = min(a, b) }
            }
        }
        var groups: [Int: [UUID]] = [:]
        for index in ids.indices { groups[root(index), default: []].append(ids[index]) }
        return groups.sorted { $0.key < $1.key }.map(\.value).filter { $0.count > 1 }
    }

    static func hints(photoIDs: [UUID], distance: (Int, Int) -> Double?, utility: Set<UUID>) -> [CleanupHint] {
        nearDuplicateGroups(photoIDs, distance: distance).map { CleanupHint(kind: .nearDuplicates, photoIDs: $0) }
            + photoIDs.filter(utility.contains).map { CleanupHint(kind: .screenshot, photoIDs: [$0]) }
    }

    /// Photos are numbered in import order, as in the editor's slot labels.
    static func message(for hint: CleanupHint, photos: [ProjectPhoto]) -> String {
        let numbers = hint.photoIDs.compactMap { id in photos.firstIndex { $0.id == id }.map { $0 + 1 } }
        switch hint.kind {
        case .nearDuplicates:
            let list = numbers.dropLast().map(String.init).joined(separator: ", ")
            return "Photos \(list) and \(numbers.last ?? 0) look nearly the same."
        case .screenshot:
            return "Photo \(numbers.first ?? 0) looks like a screenshot or document."
        }
    }
}

/// On-device Vision feature prints of a bounded copy of each original, cached per photo.
actor PhotoFeaturePrintAnalyzer {
    static let shared = PhotoFeaturePrintAnalyzer()
    static let analysisPixelSize = 512

    private var cache: [UUID: FeaturePrintObservation?] = [:]

    /// Any decode or Vision failure yields nil, so that photo is never grouped.
    func featurePrint(photoID: UUID, url: URL) async -> FeaturePrintObservation? {
        if let cached = cache[photoID] { return cached }
        let print = try? await Self.analyze(url: url)
        cache.updateValue(print, forKey: photoID)
        return print
    }

    static func analyze(url: URL) async throws -> FeaturePrintObservation {
        let image = try CollagePreviewLoader.downsample(at: url, maximumPixelSize: analysisPixelSize)
        // Pinned: distance scales differ between revisions, and the threshold assumes 2.
        return try await GenerateImageFeaturePrintRequest(.revision2).perform(on: image, orientation: nil)
    }
}
