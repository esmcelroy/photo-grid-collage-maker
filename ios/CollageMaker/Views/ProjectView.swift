import SwiftUI
import Vision

/// One project-bound editing session. Import completion never changes another project.
///
/// The saved baseline and the draft both live here. `CollageEditorView` only edits the
/// draft through bindings, so there is no second storage path. Save writes the draft
/// and stays on this screen. Discard reverts to the baseline after confirmation.
/// Add Photos and Export stay disabled while the draft is dirty, so neither persists
/// nor drops unsaved edits.
struct ProjectView: View {
    @Environment(\.dismiss) private var dismiss
    @State var project: CollageProject
    let store: ProjectStore
    let catalog: LayoutCatalog
    let onImport: () -> Void

    @State private var draft: CollageProject
    @State private var originalURLs: [UUID: URL] = [:]
    @State private var loadingOriginals = true
    @State private var statusMessage: String?
    @State private var readError: String?
    @State private var reload = 0
    @State private var importing = false
    @State private var exporting = false
    @State private var saving = false
    @State private var saveError: String?
    @State private var confirmingDiscard = false
    @State private var confirmingLeave = false
    @State private var previewExpanded = false
    @State private var naming = false
    @State private var nameDraft = ""
    @State private var afterNaming = SaveDestination.stay
    /// A remembered preference, like the web app's. Off by default.
    @AppStorage("smartPositionEnabled") private var smartPositionEnabled = false
    /// Explicit Smart Position requests; `smartHandled` is the last one answered.
    @State private var smartRequest = 0
    @State private var smartHandled = 0
    @State private var positioning = false
    /// Suggest Arrangement requests, answered the same way as Smart Position's.
    @State private var arrangeRequest = 0
    @State private var arrangeHandled = 0
    @State private var arranging = false
    /// Notes about near-duplicate and screenshot photos; dismissing one hides it this session.
    @State private var hints: [CleanupHint] = []
    @State private var dismissedHints: Set<String> = []
    /// The photo a hint offered to remove, awaiting confirmation.
    @State private var removalCandidate: UUID?
    @State private var removing = false

    private enum SaveDestination { case stay, library, export }

    init(project: CollageProject, store: ProjectStore, catalog: LayoutCatalog, onImport: @escaping () -> Void) {
        self.project = project
        self.store = store
        self.catalog = catalog
        self.onImport = onImport
        _draft = State(initialValue: project)
    }

    private var isDirty: Bool { draft != project }
    private var needsName: Bool {
        project.name == ProjectStore.defaultProjectName && !draft.photos.isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            previewPane
            if let readError {
                ContentUnavailableView(
                    "Preview unavailable", systemImage: "exclamationmark.triangle", description: Text(readError)
                )
                Button("Try Again") { reload += 1 }
                    .buttonStyle(.bordered)
                    .padding(.bottom, 16)
            }
            CollageEditorView(
                draft: $draft,
                catalog: catalog,
                originalURLs: originalURLs,
                enabled: controlsEnabled,
                smartPosition: Binding(
                    get: { smartPositionEnabled },
                    set: { enabled in
                        smartPositionEnabled = enabled
                        // Turning it on explicitly reapplies to every slot, as on the web.
                        if enabled { smartRequest += 1 }
                    }
                ),
                positioning: positioning,
                arranging: arranging,
                onError: { saveError = $0 },
                onLayoutReset: requestSmartPosition,
                onSuggestArrangement: { arrangeRequest += 1 },
                photosSection: { photosSection }
            )
            .accessibilityIdentifier("workspaceControls")
            if isDirty || needsName { saveBar }
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(project.name)
        .navigationBarTitleDisplayMode(.inline)
        // Projects is the only back control. Hiding the system button also disables the
        // edge swipe, so a dirty draft cannot leave without the confirmation alert.
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button {
                    requestLeave()
                } label: {
                    Label("Projects", systemImage: "chevron.backward")
                        .labelStyle(.titleAndIcon)
                }
                .disabled(saving || removing)
                .accessibilityIdentifier("closeProject")
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Export", systemImage: "square.and.arrow.up") {
                    requestExport()
                }
                .disabled(!canExport)
                .accessibilityIdentifier("exportCollage")
            }
        }
        .interactiveDismissDisabled(isDirty || saving)
        .task(id: reload) { await loadOriginals() }
        // Waits for originals; a newer request or leaving the project cancels the run.
        .task(id: AnalysisRun(request: smartRequest, ready: !loadingOriginals && readError == nil)) {
            await runSmartPosition()
        }
        .task(id: AnalysisRun(request: arrangeRequest, ready: !loadingOriginals && readError == nil)) {
            await runArrangement()
        }
        .task(id: HintRun(photoIDs: draft.photos.map(\.id), ready: !loadingOriginals && readError == nil)) {
            await runHints()
        }
        // The library's NavigationStack owns this destination. Do not nest another stack.
        .navigationDestination(isPresented: $exporting) {
            if let savedLayout {
                ExportView(project: project, layout: savedLayout, originalURLs: originalURLs)
            }
        }
        .alert(
            "Remove Photo \(removalCandidate.flatMap(photoNumber) ?? 0)?",
            isPresented: Binding(get: { removalCandidate != nil }, set: { if !$0 { removalCandidate = nil } }),
            presenting: removalCandidate
        ) { photoID in
            Button("Cancel", role: .cancel) {}
                .accessibilityIdentifier("keepPhoto")
            Button("Remove Photo", role: .destructive) { removePhoto(photoID) }
                .accessibilityIdentifier("confirmRemovePhoto")
        } message: { _ in
            Text("It is deleted from this collage, and the layout resets to fit the remaining photos. Your photo library is not changed.")
        }
        .alert("Discard changes?", isPresented: $confirmingDiscard) {
            Button("Keep Editing", role: .cancel) {}
                .accessibilityIdentifier("keepEditing")
            Button("Discard Changes", role: .destructive) {
                discardDraft()
            }
            .accessibilityIdentifier("discardEdits")
        } message: {
            Text("Your edits to this collage haven't been saved.")
        }
        .alert("Discard changes?", isPresented: $confirmingLeave) {
            Button("Keep Editing", role: .cancel) {}
                .accessibilityIdentifier("keepEditing")
            Button("Discard Changes", role: .destructive) {
                draft = project
                leave()
            }
            .accessibilityIdentifier("discardEdits")
        } message: {
            Text("Your edits to this collage haven't been saved.")
        }
        .alert(
            "Changes could not be saved",
            isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })
        ) {
            Button("OK", role: .cancel) { saveError = nil }
        } message: {
            Text(saveError ?? "")
        }
        .alert("Name your collage", isPresented: $naming) {
            TextField("Collage name", text: $nameDraft)
                .accessibilityIdentifier("collageName")
            Button("Cancel", role: .cancel) {}
            Button("Save") { save(named: nameDraft, then: afterNaming) }
                .disabled(nameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || nameDraft.trimmingCharacters(in: .whitespacesAndNewlines).count > ProjectStore.maximumNameLength)
                .accessibilityIdentifier("saveCollageName")
        }
    }

    private var previewPane: some View {
        VStack(spacing: 6) {
            HStack {
                Text("\(draft.photos.count) of \(CollageProject.maximumPhotos) photos")
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("projectPhotoCount")
                Button {
                    previewExpanded.toggle()
                } label: {
                    Image(systemName: previewExpanded
                        ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        .frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel(previewExpanded ? "Compact preview" : "Enlarge preview")
                .accessibilityIdentifier("resizePreview")
                .disabled(draft.photos.isEmpty || loadingOriginals || readError != nil)
            }

            preview
        }
        // A container keeps projectPhotoCount and the collage preview as children.
        // Without it, SwiftUI copies projectPreview onto those elements and hides their IDs.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("projectPreview")
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
    }

    @ViewBuilder
    private var preview: some View {
        if loadingOriginals {
            ProgressView("Loading preview")
                .frame(maxWidth: .infinity, minHeight: 112)
        } else if readError != nil {
            EmptyView()
        } else if let layout = draftLayout, !draft.photos.isEmpty {
            CollagePreview(CollagePreviewRequest(
                project: draft, layout: layout, originalURLs: originalURLs,
                compositionSize: layout.compositionSize,
                maximumPixelSize: 1200
            ))
            .frame(maxWidth: previewExpanded ? 600 : pinnedPreviewWidth,
                   maxHeight: previewExpanded ? 320 : 168)
            .frame(maxWidth: .infinity)
        } else if draft.photos.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "photo.on.rectangle.angled")
                    .font(.title2)
                    .accessibilityHidden(true)
                Text("No photos yet")
                    .font(.headline)
                Text("Add photos to see the collage.")
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity)
        } else {
            ContentUnavailableView("Layout unavailable", systemImage: "rectangle.3.group")
                .frame(maxHeight: 120)
        }
    }

    /// Keeps the pinned preview compact without changing the composition ratio.
    private var pinnedPreviewWidth: CGFloat {
        guard let layout = draftLayout else { return 220 }
        let ratio = layout.compositionSize.width / max(layout.compositionSize.height, 1)
        return min(280, 148 * ratio)
    }

    private var photosSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Photos")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            if draft.photos.isEmpty {
                Text("Add photos to see layouts and start editing.")
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            addPhotosButton
            if isDirty {
                Text("Save or discard your changes before adding or removing photos.")
                    .font(.footnote)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("addPhotosBlocked")
            }
            if let statusMessage {
                Text(statusMessage)
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("importStatus")
            }
            ForEach(hints.filter { !dismissedHints.contains($0.id) }) { hint in
                CleanupHintRow(
                    message: CleanupHints.message(for: hint, photos: draft.photos),
                    urls: hint.photoIDs.compactMap { originalURLs[$0] },
                    removable: hint.photoIDs.compactMap { id in photoNumber(id).map { (number: $0, id: id) } },
                    removeEnabled: canRemovePhotos,
                    onRemove: { removalCandidate = $0 },
                    onDismiss: { dismissedHints.insert(hint.id) }
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var addPhotosButton: some View {
        PhotoImportButton(
            store: store, projectID: project.id, photoCount: project.photos.count,
            onPendingChange: { importing = $0 }
        ) { outcome in
            applyImport(outcome)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(isDirty || saving || removing)
        .accessibilityIdentifier("addPhotos")
    }

    private var saveBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(saving ? "Saving…" : (isDirty ? "Unsaved changes" : "Name this collage"))
                .font(.subheadline)
                .accessibilityIdentifier("draftStatus")
            HStack(spacing: 12) {
                if isDirty {
                    Button("Discard") {
                        confirmingDiscard = true
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .disabled(saving)
                    .frame(maxWidth: .infinity, minHeight: 44)
                }

                Button {
                    if needsName {
                        requestName(then: .stay)
                    } else {
                        save()
                    }
                } label: {
                    if saving {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 44)
                    } else {
                        Text("Save")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(saving)
                .accessibilityIdentifier("saveEdits")
            }
            .frame(minHeight: 44)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
    }

    private var controlsEnabled: Bool {
        !saving && !importing && !removing && readError == nil && !loadingOriginals
    }

    /// Removal writes the project immediately, so like Add Photos it waits for a clean draft.
    private var canRemovePhotos: Bool { controlsEnabled && !isDirty }

    /// Photos are numbered in import order, as in hints and slot labels.
    private func photoNumber(_ id: UUID) -> Int? {
        draft.photos.firstIndex { $0.id == id }.map { $0 + 1 }
    }

    private var canExport: Bool {
        !project.photos.isEmpty && !importing && !loadingOriginals && readError == nil
            && savedLayout != nil && !isDirty && !saving
    }

    /// The layout the preview is showing. Follows the draft so a newly chosen layout
    /// is composed with the draft's positions, not the last saved layout.
    private var draftLayout: GridLayout? {
        guard let id = draft.selectedLayoutID else { return nil }
        return catalog.layout(id: id)
    }

    /// Export is only offered once the draft matches the saved project, so this is
    /// the same layout the preview is showing.
    private var savedLayout: GridLayout? {
        guard let id = project.selectedLayoutID else { return nil }
        return catalog.layout(id: id)
    }

    private func requestLeave() {
        guard !saving else { return }
        if isDirty {
            confirmingLeave = true
        } else if needsName {
            requestName(then: .library)
        } else {
            leave()
        }
    }

    /// A collage the user opened, never named and never added photos to is not kept:
    /// leaving it removes it rather than adding a blank "Untitled collage" to the library.
    /// Named or nonempty collages, and any collage with an import in flight, are kept.
    private func leave() {
        guard project.photos.isEmpty, project.name == ProjectStore.defaultProjectName, !importing else {
            dismiss()
            return
        }
        saving = true
        let projectID = project.id
        Task {
            // A failed delete only leaves the empty project in the library; it is harmless.
            try? await store.deleteProject(projectID)
            saving = false
            onImport()
            dismiss()
        }
    }

    private func requestExport() {
        guard canExport else { return }
        if needsName {
            requestName(then: .export)
        } else {
            exporting = true
        }
    }

    private func requestName(then destination: SaveDestination) {
        afterNaming = destination
        naming = true
    }

    private func discardDraft() {
        draft = project
        statusMessage = nil
    }

    private func save(named name: String? = nil, then destination: SaveDestination = .stay) {
        guard !saving, isDirty || needsName else { return }
        saving = true
        saveError = nil
        var snapshot = draft
        if let name { snapshot.name = name }
        let projectID = project.id
        Task {
            do {
                let saved = try await store.saveProject(snapshot)
                guard saved.id == projectID else {
                    saving = false
                    return
                }
                project = saved
                draft = saved
                statusMessage = "Saved on this device."
                onImport()
                switch destination {
                case .stay: break
                case .library: dismiss()
                case .export: exporting = true
                }
            } catch {
                saveError = "Your draft is still here. Tap Save to retry, or Discard to revert."
            }
            saving = false
        }
    }

    private func applyImport(_ outcome: PhotoImportOutcome) {
        guard outcome.projectID == project.id else { return }
        switch outcome.result {
        case let .success(report):
            // A dirty draft cannot open the picker. A result that arrives after the
            // draft diverges must not replace those edits; the photos are already stored.
            guard !isDirty else {
                statusMessage = "Imported photos were saved. Save or discard this draft, then reopen the collage to see them."
                onImport()
                return
            }
            project = report.project
            draft = report.project
            reload += 1
            // The import reassigned every slot with default transforms; nothing manual is lost.
            requestSmartPosition()
            statusMessage = "Imported \(report.imported.count) photos."
            if !report.failures.isEmpty {
                statusMessage = "Imported \(report.imported.count) photos. \(report.failures.count) could not be added. Choose those photos again to retry."
            }
        case .failure:
            statusMessage = "Photos could not be imported. Tap Add Photos to try again."
        }
        onImport()
    }

    private struct AnalysisRun: Equatable {
        let request: Int
        let ready: Bool
    }

    private func requestSmartPosition() {
        if smartPositionEnabled { smartRequest += 1 }
    }

    /// Analyzes this project's photos on-device, then moves them in the current draft.
    /// Any manual edit, discard, layout or photo change while it runs wins: the result is
    /// dropped rather than applied late. Applying it makes a normal unsaved draft.
    private func runSmartPosition() async {
        let request = smartRequest
        guard smartPositionEnabled, request > smartHandled, !loadingOriginals, readError == nil else { return }
        let start = draft
        guard let layout = draftLayout, !start.photos.isEmpty else {
            smartHandled = request
            return
        }
        // Right after an import, wait for the new originals instead of answering early.
        guard start.photos.allSatisfy({ originalURLs[$0.id] != nil }) else { return }
        positioning = true
        defer { if smartRequest == request || smartHandled >= smartRequest { positioning = false } }
        var focus: [UUID: CGPoint] = [:]
        for photo in start.photos {
            guard let url = originalURLs[photo.id] else { continue }
            if let point = await PhotoFocusAnalyzer.shared.focus(photoID: photo.id, url: url) {
                focus[photo.id] = point
            }
            guard !Task.isCancelled else { return }
        }
        smartHandled = request
        guard draft.id == start.id, draft.selectedLayoutID == start.selectedLayoutID,
              draft.photos == start.photos, draft.positions == start.positions,
              let next = try? SmartPosition.apply(focus: focus, to: draft, layout: layout) else { return }
        draft = next
    }

    /// Scores this project's photos on-device, then reassigns the current layout's slots.
    /// Like Smart Position, a result is dropped if the draft changed while it ran.
    /// Each photo keeps its own crop, rotation and zoom when it moves, as in a swap.
    private func runArrangement() async {
        let request = arrangeRequest
        guard request > arrangeHandled, !loadingOriginals, readError == nil else { return }
        let start = draft
        guard let layout = draftLayout, start.photos.count > 1 else {
            arrangeHandled = request
            return
        }
        arranging = true
        defer { if arrangeRequest == request || arrangeHandled >= arrangeRequest { arranging = false } }
        var quality: [UUID: Double] = [:]
        for photo in start.photos {
            if let url = originalURLs[photo.id],
               let score = await PhotoQualityAnalyzer.shared.quality(photoID: photo.id, url: url) {
                quality[photo.id] = score
            }
            guard !Task.isCancelled else { return }
        }
        arrangeHandled = request
        // The status line is in the Photos section, above the button; announce it too.
        func report(_ message: String) {
            statusMessage = message
            AccessibilityNotification.Announcement(message).post()
        }
        guard draft == start else {
            report("The collage changed while photos were compared. Tap Suggest Arrangement to try again.")
            return
        }
        guard let next = try? SmartArrangement.arrange(start, layout: layout, quality: quality) else {
            saveError = "An arrangement could not be suggested."
            return
        }
        guard next.positions.map(\.photoID) != start.positions.map(\.photoID) else {
            report("These photos already fit this layout best.")
            return
        }
        draft = next
        report(quality.isEmpty
            ? "Arranged photos by shape. Save to keep it."
            : "Arranged photos by shape and quality. Save to keep it.")
        // Photos keep their own edits, but a new slot shape changes what is visible. Like
        // turning the toggle on, this explicit request recenters faces (position only).
        requestSmartPosition()
    }

    /// Deletes one photo from this saved collage after confirmation. The store commits the
    /// new manifest atomically and selects the default layout for the new photo count.
    private func removePhoto(_ photoID: UUID) {
        guard canRemovePhotos, let number = photoNumber(photoID) else { return }
        removing = true
        saveError = nil
        let projectID = project.id
        Task {
            do {
                let updated = try await store.removePhoto(photoID, from: projectID)
                guard updated.id == project.id else {
                    removing = false
                    return
                }
                project = updated
                draft = updated
                reload += 1
                requestSmartPosition()
                statusMessage = "Removed Photo \(number)."
                AccessibilityNotification.Announcement("Removed Photo \(number).").post()
                onImport()
            } catch {
                saveError = "Photo \(number) could not be removed. Try again."
            }
            removing = false
        }
    }

    private struct HintRun: Equatable {
        let photoIDs: [UUID]
        let ready: Bool
    }

    /// Finds near-duplicate and screenshot photos on-device. Only notes are produced; the
    /// project is untouched. A newer photo set cancels the run, and a late result for an
    /// older set is dropped.
    private func runHints() async {
        let photos = draft.photos
        guard !photos.isEmpty, !loadingOriginals, readError == nil else {
            hints = []
            return
        }
        var prints: [FeaturePrintObservation?] = []
        var utility: Set<UUID> = []
        for photo in photos {
            guard let url = originalURLs[photo.id] else {
                prints.append(nil)
                continue
            }
            prints.append(await PhotoFeaturePrintAnalyzer.shared.featurePrint(photoID: photo.id, url: url))
            if await PhotoQualityAnalyzer.shared.scores(photoID: photo.id, url: url)?.isUtility == true {
                utility.insert(photo.id)
            }
            guard !Task.isCancelled else { return }
        }
        guard draft.photos.map(\.id) == photos.map(\.id) else { return }
        #if DEBUG
        // UI tests on Intel simulators, where Vision cannot run, reach the hint and
        // removal flow by treating every photo as a screenshot. Release builds ignore it.
        if UserDefaults.standard.bool(forKey: "uiTestTreatPhotosAsScreenshots") {
            utility = Set(photos.map(\.id))
        }
        #endif
        hints = CleanupHints.hints(photoIDs: photos.map(\.id), distance: { i, j in
            guard let a = prints[i], let b = prints[j] else { return nil }
            return try? a.distance(to: b)
        }, utility: utility)
    }

    private func loadOriginals() async {
        loadingOriginals = true
        readError = nil
        let snapshot = project
        var urls: [UUID: URL] = [:]
        do {
            for photo in snapshot.photos {
                do {
                    urls[photo.id] = try await store.originalURL(photoID: photo.id, in: snapshot.id)
                } catch ProjectStoreError.missingOriginal {
                    // The preview shows the missing-photo recovery state.
                }
            }
            guard !Task.isCancelled, snapshot.id == project.id, snapshot.photos == project.photos else { return }
            originalURLs = urls
        } catch {
            guard !Task.isCancelled, snapshot.id == project.id, snapshot.photos == project.photos else { return }
            readError = "The original photos could not be loaded. Please try again."
        }
        loadingOriginals = false
    }
}

/// A dismissible cleanup note with small thumbnails of the photos it means.
/// It only informs: nothing in the collage changes until the user acts.
struct CleanupHintRow: View {
    let message: String
    let urls: [URL]
    /// Photos the user may remove from this hint, with their import numbers.
    let removable: [(number: Int, id: UUID)]
    let removeEnabled: Bool
    let onRemove: (UUID) -> Void
    let onDismiss: () -> Void
    @ScaledMetric(relativeTo: .footnote) private var thumbnailSide: CGFloat = 32

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: -8) {
                ForEach(urls.prefix(4), id: \.self) { url in
                    SlotThumbnail(url: url)
                        .frame(width: thumbnailSide, height: thumbnailSide)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(uiColor: .systemBackground), lineWidth: 2))
                }
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(message)
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("cleanupHint")
                removeControl
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Dismiss")
            .accessibilityHint(message)
            .accessibilityIdentifier("dismissHint")
        }
        .padding(10)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
    }

    /// One photo: a button. Several: a menu, so the user chooses which one to remove.
    @ViewBuilder private var removeControl: some View {
        if removable.count == 1, let photo = removable.first {
            // Not tinted red: red on the bordered fill fails contrast, and the confirmation
            // alert already marks the action as destructive.
            Button { onRemove(photo.id) } label: {
                Text("Remove Photo \(photo.number)…")
                    .frame(minHeight: 44)
            }
            .buttonStyle(.bordered)
            .disabled(!removeEnabled)
            .accessibilityIdentifier("removeHintPhoto")
        } else if removable.count > 1 {
            Menu {
                ForEach(removable, id: \.id) { photo in
                    Button("Remove Photo \(photo.number)…", role: .destructive) { onRemove(photo.id) }
                }
            } label: {
                Text("Remove a Photo…")
                    .frame(minHeight: 44)
            }
            .buttonStyle(.bordered)
            .disabled(!removeEnabled)
            .accessibilityIdentifier("removeHintPhoto")
        }
    }
}
