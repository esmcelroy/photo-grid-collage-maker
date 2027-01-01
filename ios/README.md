# CollageMaker (iOS)

A native SwiftUI iPhone app for building photo-grid collages, developed alongside the
web app in this repository. Everything stays on the device: there is no account,
backend, analytics or sync.

"Collager" is the provisional display name. Another App Store app already uses it,
so expect it to change.

## Current state

The library now creates local collages and reopens saved projects. Each project
opens the system Photos picker, imports selected photos, and displays a native
count-aware collage preview. Imports save automatically and survive app relaunch.
The project opens directly in a live-preview workspace with count-aware visual layout
selection, horizontal/vertical crop position, 90-degree rotation, 50–300% zoom, reset
and swapping. Photos, Layout and Style share one scrolling controls area beneath a
pinned preview with an enlarge/compact control. Layout choices show the collage's actual
photos using bounded 128-pixel thumbnails and the same layout-selection rules as the editor.
Style edits photo spacing, corner radius, transparent or preset
backgrounds, and custom sRGB color with opacity, without another editing sheet.
Standard spacing/radius ranges
match the web editor (0–40 and 0–32, step 2); valid saved values above these ranges
remain available without being clamped on opening. Named preset choices, native
selection checkmarks and a written background status supplement color cues.
Save atomically persists edits and stays in the workspace; confirmed Discard reverts the
draft without changing the saved project. Untitled nonempty collages show Save even when
only their imported photos have changed. Saving, exporting or returning to the library
from that clean untitled state asks for a name; Cancel stays in the workspace. Naming and
edits use the same atomic save. Leaving an unnamed collage that has no photos deletes it instead of adding a blank
project to the library; a named empty collage is kept. The library keeps project
actions and recovery messages without promotional information blocks; About retains the
privacy and working-name information. Selecting a different layout resets assignments
and transforms; swapping moves each photo's transform
with the photo, matching the web editor. Editing is disabled during photo import.
Library project actions include rename, independent duplication, confirmed deletion,
and native backup/restore. Export offers exact-size PNG/JPEG images through the system
share sheet. The product scope and rules are in [`AGENTS.md`](AGENTS.md).

The native core now includes versioned project/photo/settings/transform models,
the generated layout catalog, and shared cell and photo geometry. These are value
types, independent of SwiftUI and main-actor isolation. The storage and rendering
layers consume this core independently of SwiftUI. `LibraryView` owns one store;
`ProjectView` binds import completion and preview reads to its originating project.

## Sixteen-photo stress verification

`testSixteenPhotoPickerLimitReopenAndExport` drives the real system picker with sixteen
synthetic library images, checks rendered color at every preview-slot center, verifies the
persisted count and disabled Add Photos button, relaunches and reopens that same project,
then prepares both 1920 × 1920 PNG and JPEG images and opens their native share sheets.
Run `ios/scripts/seed-simulator-photos.py` for the selected simulator immediately before
this stress journey so its newest sixteen images are known synthetic fixtures; the script
adds images and never deletes existing library contents. Selection takes visible unselected
photos before scrolling: the system picker virtualizes its image query, so query indices
are not stable library-wide indices. This is functional coverage, not an accessibility
waiver; the existing audited journeys and exception predicates are unchanged.

`CollageExporterTests.sixteenCameraOriginalsReopenAndExportEverySlot` imports sixteen
distinct synthetic 3024 × 4032 JPEG originals through `PhotoImporter`, rejects a
seventeenth item, reopens the saved project through a fresh store, and exports PNG/JPEG
at 8192 × 4882 (39,993,344 pixels). It decodes both files and independently checks all
sixteen grid centers, exact size/format, transparent PNG corners and white JPEG corners.
These flat-color fixtures exercise camera-sized decoding and the near-40 MP output
allocation, not the encoding complexity of arbitrary real photographs.

Final real-picker stress evidence: `.amp/in/artifacts/native-sixteen-corrected.xcresult`
(one test passed in 385 seconds), with inspected workspace/PNG/JPEG screenshots under
`native-sixteen-corrected-captures`. All sixteen rendered preview centers pass their
color checks; the same saved project survives relaunch and both share sheets open.
The stress work exposed blank Canvas cells despite populated thumbnails. Normalizing
bounded ImageIO thumbnails to explicit premultiplied sRGB pixels fixes that preview
without changing originals or export resolution. A controlled reversal fails the same
rendered-pixel check; the exact internal SwiftUI cause is not established.

The full run `native-sixteen-full-suite.xcresult` executed 71 logical tests: 69 passed,
2 failed, none skipped. All 64 core tests and the other five functional UI journeys
passed. One failure was the picker test's unstable global-index selection; the corrected
stress-only rerun above passes without loosening its color assertion. The other is the
owner-accepted, unfiltered offscreen Photo contrast report. The entire suite was not
rerun after the test-only selector correction, and no all-green suite is claimed.
The separate, unwaived Export Dynamic Type warning remains tracked in
`collage-ios-later.4`; the original audited journey stops earlier at Photo contrast.

The earlier core/memory evidence is `native-sixteen-final-core.xcresult` and
`native-sixteen-memory.json`: sampled peak simulator app RSS was 496.2 MiB across
fixture generation, tests and output-verification decoding. Near-40 MP PNG/JPEG
render-plus-verification times in that run were 9.33/8.53 seconds. These measurements
are not exporter-only memory, physical-device footprint, real-photo encoding benchmarks,
or an iPhone 12 reliability guarantee.

## Personal-device installation

The preceding build was signed, installed and launched on the paired iPhone 12 after
the owner refreshed Xcode sign-in and unlocked the phone. An explicit physical-device
destination allowed Xcode to register the phone and generate development provisioning.
Signature verification passed and a later process query confirmed the app still running.
The embedded profile expires December 30, 2027. Team selection remains a local build
override, not a repository setting. No App Store/TestFlight upload or membership purchase
was performed. The owner subsequently reported successful 9- and 12-photo collages;
this is user-reported coverage, not an automated physical-device export or memory test.
The naming/preview refinements above have not yet been installed on the phone.

## Naming and preview verification

`feedback-native-suite.xcresult` ran the full native scheme on iPhone 17 Pro /
iOS 26.3.1 Simulator: 72 logical tests passed, one failed, none skipped. All 64 core
tests and eight UI journeys passed, including naming/cancel/export/relaunch, actual-photo
layout previews, compact/enlarged normal and largest-text states, pinned scrolling,
project management, saved-edit export and sixteen-photo PNG/JPEG sharing. The failing
audited journey still assumed it could leave an untitled collage without naming it.
Its scaling helper now saves a name before returning to the library; audit predicates
and scaling assertions are unchanged. The entire suite was not rerun after this test-only fix.

The corrected selected journey in `feedback-audit-final.xcresult` passes all four
layout-label growth checks and then fails the strict contrast audit on
"Slot adjustments stay with the slot when photos are swapped." Its reported frame
is `(16,111.34,293.33,33.67)`, outside the controls viewport `(0,352,402,364)`.
The inspected failure screenshot does not render that sentence at the reported location.
This resembles the previously investigated clipped-node reports, but this different
node is not implicitly accepted under the owner's Photo-heading decision. No exception
was added, no all-green accessibility result is claimed, and the separate Export Dynamic
Type finding remains open. Logs and inspected synthetic captures share those result-bundle
names under `.amp/in/` and `.amp/in/artifacts/`. The 105-layout drift and native whitespace
checks pass. These refinements remain local and uncommitted, pending review of the finding
and permission to push/install; existing iPhone projects have not been touched.

## Smart Position (Vision, on-device)

Smart Position is an editor toggle under Layout, off by default and remembered across
launches. When it is on, `Analysis/SmartPosition.swift` analyzes a 1024px downsample of
each photo with Apple Vision and moves the photo inside its slot so the focus sits in the
visible window. Nothing leaves the device, and originals are untouched.

- Focus priority: the union of face rectangles, then people rectangles (using a head-height
  point), then objectness-based saliency. A saliency box covering 90% or more of the image
  is ignored. Attention-based saliency was rejected: on device its box spread over most of
  the image.
- Only position changes. Rotation and zoom stay as they are, and an axis with no overflow
  keeps its value. Turning the toggle on, changing layout, and importing photos request
  analysis. The result is dropped if the collage, layout, photos, or positions changed
  while it ran, so manual adjustments win. Applied positions are unsaved edits.
- Results are cached by photo ID in the `PhotoFocusAnalyzer` actor.
- On the iPhone 12, 16 camera-sized JPEGs analyze in about 0.74 s. x86 simulators cannot
  create a Vision inference context, so the two Vision tests skip there and run on device.
- The UI journey `testSmartPositionToggleIsRememberedAndFinishes` measures layout-label
  scaling for all nine two-photo tiles first, then audits the workspace with the toggle on.
  On iOS 26.3 that audit still reports contrast for a section heading hidden behind the
  pinned preview: "Photos" (frame y≈117) before Suggest Arrangement was added, "Layout"
  (y≈91) since. The controls start at y=352. Its largest-text audit, like the picker
  journey's, also sometimes reports the iOS 26.3 SwiftUI Dynamic Type warning for a
  header label ("Photos", "Layout" or "2 of 16 photos"). Shipped build 311ed9f reports it
  the same way, and no exception covers it. This is the
  same off-screen report as the accepted Photo-heading finding (`collage-ios-later.3`).
  It stays an unfiltered failure.

## Suggest Arrangement (Vision, on-device)

The Layout section's Suggest Arrangement button reassigns the current layout's slots.
It follows the web app's `suggestPhotoArrangement` rules: shape first, then better
photos in larger slots. Unlike the web app's greedy passes, it solves the whole
assignment at once (`Analysis/SmartArrangement.swift`, Hungarian method, at most 16×16).

- Each photo–slot cost is 2 × |ln(photo aspect) − ln(slot aspect)| − quality × slot area
  ÷ largest slot area. A quarter-turned photo counts as its rotated shape. A shape
  mismatch outweighs quality, so a portrait photo keeps a tall slot even when a better
  square photo wants it. Exact ties keep import order.
- Quality is Vision's `CalculateImageAestheticsScoresRequest` overall score mapped from
  −1…1 to 0…1, on a 1024px downsample. Utility images such as screenshots score 0.
  Photos without a score (x86 simulators, decode failures) count as 0.5, so the
  arrangement then follows shape alone, and the status line says so.
- Each photo keeps its crop, rotation and zoom when it moves, as in a swap. When Smart
  Position is on, it then recenters faces for the new slot shapes (position only).
- The result is an unsaved draft. It is dropped if the draft changed while photos were
  being scored. The status line and a VoiceOver announcement report the result,
  including "These photos already fit this layout best."
- `testSmartPositionToggleIsRememberedAndFinishes` also taps Suggest Arrangement and
  waits for that result before its workspace audit.

## Cleanup hints (Vision, on-device)

When a collage opens or gains photos, the Photos section may show notes such as
"Photos 2 and 5 look nearly the same." or "Photo 4 looks like a screenshot or document."
Each note shows small thumbnails of the photos it means and has a Dismiss button, which
hides it for the rest of the session. Photos are numbered in import order, as in the
slot labels. Hints change nothing on their own: a note's Remove Photo button (or, for a
group, a menu to pick which photo) opens a confirmation, and only Remove Photo in that
alert deletes the photo through `ProjectStore.removePhoto`. The layout then resets to the
default for the new photo count. Like Add Photos, removal waits for a clean draft and
blocks other edits while it runs.

- Near-duplicates come from Vision feature prints (`GenerateImageFeaturePrintRequest`,
  pinned to revision 2) on a 512px downsample. Photos within distance 0.2 are grouped,
  transitively, so a burst A≈B≈C is one note. On the iPhone 12 an edited copy (3% crop,
  brighter, low-quality JPEG) measured 0.018, but two different scenes drawn in the same
  style measured 0.26. The cutoff is kept tight so separate shots of one event are not
  called duplicates; it has not yet been checked against real photo libraries.
- Screenshots and documents use the aesthetics request's `isUtility` flag, shared and
  cached with Suggest Arrangement (`PhotoQualityAnalyzer`).
- Results are cached per photo and dropped if the photo set changed while analysis ran.
  Sixteen camera-sized photos take about 0.36 s for feature prints on the iPhone 12.
- x86 simulators cannot run Vision. In Debug builds only, the launch argument
  `-uiTestTreatPhotosAsScreenshots YES` marks every photo as a screenshot so
  `testScreenshotHintRemovesAPhotoOnlyAfterConfirmation` can cover cancel, the unsaved-
  edits block, removal, renumbering and relaunch. Grouping and wording have unit tests,
  and real distances are measured by a device test.
- Hint text and buttons use the default `.body` font. The iOS 26.3 Dynamic Type audit
  warnings are not caused by `.subheadline`; see the measured-scaling exception below.

## Models and geometry contracts

`CollageProject` is a version-1 JSON manifest with stable UUIDs and project-relative
image basenames, not image bytes or temporary picker URLs. After decoding, call
`validate(catalog:)` before accepting a manifest. It checks the 16-photo limit,
unique photos/files, complete layout assignments, settings and transforms. Empty
projects and imported photos awaiting layout selection are valid. Native manifests
are not the web backup format; interoperability remains separate work.

`CollageGeometry` computes fractional tracks, rectangular spans, gaps, outer
padding and rounded clipping bounds in top-left-origin composition coordinates.
Only the explicit transparent background omits outer padding, matching the web
app. For a different preview/export resolution, use `scaled(by:)` on the same
composition geometry so gaps and radii scale with the photos. It does not choose
an export aspect-ratio or rasterization policy.

`PhotoGeometry` gives the aspect-fill image rectangle, pre-transform content clip
and clockwise rotation/zoom transform. Position values are normalized overflow
fractions (0...1), matching CSS object-position. Renderers must clip to the local
content bounds **before** rotating/zooming, then clip to the destination slot.
Rotation does not enlarge the crop to fill exposed corners. Photo swapping moves
each photo's transform with it to the new slot, as in the web editor.

## Generated layout catalog

`CollageMaker/Resources/layouts.json` contains the 105 web layouts, including IDs,
names, photo counts, fractional tracks, area rows, aspect ratios and platforms.
Do not edit it by hand. With the repository's locked npm dependencies installed
(`npm ci`, using the pinned Node toolchain), run from the repository root:

```sh
node ios/scripts/generate-layouts.mjs
node ios/scripts/generate-layouts.mjs --check
```

The script uses the existing TypeScript package at generation time; the iOS app
does not depend on Node or JavaScript. `--check` fails if the bundled JSON is stale
or missing. Native tests load the actual bundled resource and check coverage for
every photo count from 1 through 16. Geometry tests use independent asymmetric
expected rectangles and transformed points, not the production formulas.

## Local project store

Use one `ProjectStore` actor per root. Production roots come from
`ProjectStore.applicationSupportRootURL()`; tests inject an isolated temporary
root. Every operation names a project UUID, with no global active project. The
UI must guard late activation/results and ask for confirmation before calling
`deleteProject`.

Projects contain `project.json` and an `Originals/` directory. Creation stages a
complete directory before publishing it; imports copy unique originals before
atomically replacing the manifest, rolling back new copies on failure. Saves
cannot change the stored photo list. Imports report actual committed successes
and per-source failures, enforcing 16 photos under overlapping calls. Changing
the photo count resets the layout and transforms, matching the web editor.

`PhotoImportSource` requires a regular local file and its orientation-corrected
pixel dimensions. The importer must validate/decode it and keep the picker file
alive until the store call completes. The store copies original bytes unchanged;
it does not decode or re-encode them. Symlinks, directories and remote URLs are
rejected, so a committed original never depends on a picker file's lifetime.

The library reports damaged manifests separately and counts missing originals;
one damaged project does not hide healthy ones. Application Support data is not
excluded from system backups: backup policy remains undecided, and local-only
does not mean device backups cannot contain photos.

## Inline editing workspace

Opening a project pushes one workspace onto the library's navigation stack. A compact,
aspect-correct composition preview stays above a single scrolling area containing Photos,
visual Layout choices, Style and photo adjustments. Layout and Style remain inline;
there are no editor/style sheets or editing tabs. Tapping a photo in the slot strip
selects its slot and scrolls directly to its crop, rotation, zoom and swap controls;
Layout and Style stay open. System Photos, Files, color and share pickers still use
their native presentations.

Settings and photo adjustments edit an explicit draft. **Save** stays in the workspace
and updates the saved baseline only after persistence succeeds. **Discard** asks for
confirmation and reverts in place. **Projects** asks before leaving a dirty draft;
**Keep Editing** retains it. Save/Discard remain below the scrolling controls while the
draft is dirty. Save failures retain the draft for retry. Photo imports persist as before;
Add Photos and Export are disabled until a dirty draft is saved or discarded, so neither
action implicitly commits or loses edits. Export is a normal navigation destination,
and its Workspace button returns to the editor.

## Project management and native backups

Each library card has a **Project actions** menu: **Rename**, **Duplicate**, **Back Up**
and **Delete**. Names are trimmed and must contain 1–200 characters. Duplicate creates
an independent project named “<name> copy”; long names are shortened to fit. Delete
opens a confirmation sheet, including for unreadable projects. Cancelling either sheet
leaves the saved project unchanged. Pending operations prevent duplicate submissions.

**Back Up → Create Backup** prepares a version-1 native JSON file containing the project
manifest and base64-encoded originals. **Save Backup** uses the system Files picker;
**Share Backup** uses the system share sheet. **Restore Backup** opens Files and always
creates a new project, even when its name matches an existing project. New project/photo
UUIDs and remapped slot references keep duplicates and restored projects independent.
Original bytes, oriented sizes, selected layout, assignments, transforms and settings
are preserved. Missing originals prevent backup/duplication instead of producing an
incomplete copy.

These backups are **not compatible with web backups**. The encoded file limit is
**200 MiB**, enforced on both creation and restoration. Restore rejects invalid versions,
references, settings, transforms, unsupported/undecodable images and mismatched pixel
sizes. It stages the complete project before publishing it with one directory move;
failed restores do not replace existing projects. Store work runs off-main on the
serialized store actor. Large JSON/base64 files can require several hundred MB of
memory; the limit is not a physical-device reliability guarantee.

Backups contain original photos: keep them private and save them somewhere safe before
removing projects or the app. Temporary share files are removed when their backup sheet
closes; a file explicitly saved through Files remains at the destination you chose.
This adds no automatic cloud sync and does not change the system-device-backup policy.

## Import and preview components

`PhotoImportButton` provides an ordered, image-only system PhotosPicker using
current encoding without requesting broad library access. It takes a store,
project UUID, current photo count and completion callback. Completion includes
the originating project UUID; callers must not apply it to a different project.
It disables selection while pending or full, and picker dismissal reports nothing.
System Photos may download iCloud-only selections; the app itself adds no network
storage or photo upload path.

`PhotoImporter` validates JPEG/PNG/HEIC files off-main with bounded thumbnail
decoding, preserves original bytes and oriented dimensions, then asks the store to
commit. Reports retain picker indices across partial validation/store failures.
`PhotoImportItem.loadFile()` transfers ownership of a new temporary copy, never a
durable project original; the importer deletes it on success, failure or cancellation.
The real provider-file transfer and system picker selection/cancellation are
tested on the simulator. The picker journey imports synthetic PNGs, closes the
project, relaunches the app and reopens the same saved collage. HEIC and oriented
JPEGs are covered by importer tests, not this picker journey. Actual library HEIC,
Live Photo delivery and iCloud-only asset behavior still need device testing.

`CollagePreview` is read-only and accepts a project snapshot, layout, local URLs,
composition size and thumbnail bound (1...1600 pixels on the longest side).
ImageIO downsampling runs off-main, sequentially per request; generation checks
reject superseded results. SwiftUI draws shared geometry using an isolated cropped
layer before rotation/zoom and destination clipping. The component shows empty,
loading, missing-photo and invalid states without consulting the store.

A temporary simulator host verified populated, empty and missing-photo rendering.
An asymmetric three-photo composition matched export positions and sampled sRGB
interior colors after normalizing the simulator's Display P3 capture. This is one
representative parity check, not complete editor/export or physical-device coverage.
The temporary host was removed. Both components are now wired into the library.
The visible preview has a single accessible composition label; decorative photos
are not announced separately. Empty statuses use semantic Dynamic Type fonts.

## PNG/JPEG renderer core

`CollageRenderer.render(_:)` accepts an explicit project snapshot, resolved layout,
local original-file URLs, editing `compositionSize`, exact output dimensions and
format. It has no store or active-project lookup and can run off the main actor.
The caller must keep originals alive throughout rendering and handle pending,
cancellation, retry and share-file lifetimes when connecting it to the UI.

Geometry is computed at the editing size, including gaps and radius, then the
whole composition scales to the requested dimensions. A mismatched aspect ratio
stretches the composition rather than recropping photos, preserving the web
contract. Cover crops clip before rotation/zoom and destination-slot clipping.
ImageIO applies orientation, including mirroring, while decoding originals one at
a time. Output is encoded in sRGB without copying source metadata. PNG retains
alpha; JPEG flattens onto white, including outside rounded canvas corners.

Tests decode actual PNG/JPEG bytes and independently check asymmetric slot
origins, top/bottom pan, crop-before-rotation, sub-unit zoom, scaled gaps, aspect
stretch, orientation, transparency, rounded corners and retryable failures.
Dimension validation does not establish 40-megapixel reliability on physical
devices; memory testing and editor-to-export comparisons remain outstanding.

## Project facts

| | |
|---|---|
| Project | `ios/CollageMaker.xcodeproj` (hand-authored, folder-synchronized groups) |
| Shared scheme | `CollageMaker`: builds the app and runs both test targets |
| Targets | `CollageMaker` (app), `CollageMakerTests` (unit, Swift Testing, hosted by the app), `CollageMakerUITests` (XCUITest) |
| Platform | iPhone only, iOS 18.0 minimum |
| Language | Swift 6 language mode (complete concurrency checking) |
| Bundle ID | `com.example.CollageMaker` (placeholder) |
| Dependencies | None. Apple frameworks only, no Swift packages |
| Signing | No team or credentials; simulator builds run unsigned |

New Swift files and resources under `CollageMaker/`, `CollageMakerTests/` and
`CollageMakerUITests/` join their target automatically; you don't need to edit the
project file for them. Don't add an `Info.plist` file: the build generates it from
`INFOPLIST_KEY_*` settings.

`CollageMaker/Resources/PrivacyInfo.xcprivacy` declares no tracking, no tracking
domains and no collected data. The unit tests check this in the built app bundle.
When later work uses a required-reason API (for example `UserDefaults` or file
timestamps), add its entry to `NSPrivacyAccessedAPITypes`.

## Requirements

- macOS with Xcode 26 or later and an installed iOS Simulator runtime.
- No Apple Developer Program membership, signing certificate or provisioning profile.

## Build and test from the command line

Run these from the repository root.

Build for any simulator without signing:

```sh
xcodebuild \
  -project ios/CollageMaker.xcodeproj \
  -scheme CollageMaker \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO \
  build
```

Tests need a specific simulator. List the available iPhone simulators and copy one
UDID:

```sh
xcrun simctl list devices available iPhone
```

The real picker test requires a dedicated simulator with synthetic photos, not
personal media. Add fixtures before the UI tests (this only adds photos and does
not erase anything):

```sh
python3 ios/scripts/seed-simulator-photos.py <SIMULATOR-UDID>
```

The script uses Python's standard library and `simctl`; generated PNG files are
temporary and are not committed. The picker test selects the first two visible
photos through the actual system UI, not injected importer results. It leaves a
saved test collage in the simulator, so repeated runs add projects.

Then run the unit and UI tests, replacing `<SIMULATOR-UDID>`:

```sh
xcodebuild \
  -project ios/CollageMaker.xcodeproj \
  -scheme CollageMaker \
  -destination 'platform=iOS Simulator,id=<SIMULATOR-UDID>' \
  CODE_SIGNING_ALLOWED=NO \
  test
```

Add `-only-testing:CollageMakerTests` or `-only-testing:CollageMakerUITests` to run
one target. The shared test action launches without a debugger so unattended tests
don't require LLDB authorization. Interactive Run in Xcode still supports debugging.
Keep `DerivedData`, `.xcresult` bundles and screenshots out of Git; the local
`.gitignore` covers the usual locations.

## Open in Xcode

Open `ios/CollageMaker.xcodeproj`, choose the `CollageMaker` scheme and an iPhone
simulator, then run. If Xcode asks for a team, leave it unset; simulator runs don't
need one.

## Coverage notes

Simulator runs only cover the simulator runtimes installed on the Mac. They are not
physical-device testing, and they don't prove iOS 18 behaviour unless an iOS 18
runtime is installed and used.

### Inline workspace verification

Three Grok 4.7 subscription-backed threads implemented the inline workspace,
single-stack navigation and updated UI journeys. The coordinator owns integration,
Beads and combined verification. The following is the initial integration checkpoint;
see the sixteen-photo verification above for the latest results.

The unsigned simulator build and **62 core tests in 11 suites pass** on iPhone 17 Pro /
iOS 26.3.1. The largest-text shell test opens and cancels the real Photos picker.
The redesigned project-management journey passes real Files backup/restore, sharing,
rename, duplication, confirmed deletion and retained rotation. Default-size preview,
footer and controls geometry assertions pass while scrolling Layout, Style and Photo;
those screenshots were inspected. The 105-layout drift and Git whitespace checks pass.

**The full UI suite is not green.** The current populated-workspace accessibility
audit reports a layout label as partially unsupported for Dynamic Type. Enlarging
semantic layout text from caption to subheadline moved the report from Top Focus to
Bottom Focus rather than resolving it; the font choice is not a verified cause.
A controlled comparison of the same fully visible Bottom Focus label confirms scaling:
18pt label height at `UICTContentSizeCategoryL`, versus 116.7pt with two lines at
Accessibility XXXL. The normal-size Dynamic Type audit reports no issues; the largest
size still reports four fully visible layout labels as fonts the user cannot change.
This is neither missing growth nor clipping. [Apple DTS documents the same SwiftUI
warning](https://developer.apple.com/forums/thread/828525): the audit checks a UIKit
font-adjustment flag that synthesized SwiftUI accessibility nodes may not expose.
The owner approved a narrow exception with retained scaling checks. The picker/edit
journey now measures all nine two-photo layout labels in the same saved project at explicit Large
and Accessibility XXXL settings. Each label must be hittable, fully contained and grow
by more than 1.5× in height before it can qualify; a fixed 15pt font stays on one line
at either grid width and must fail. The audit policy is limited to iOS 26.3, those nine
labels under their exact layout buttons, the exact SwiftUI font warning, matching
nonempty visible frames, and at most one report per label per audit. Every acceptance
is logged and attached. Other labels, categories, OS versions, element-less reports,
duplicates, clipping/contrast issues and audit timeouts remain failures. The preexisting
system-alert exception is unchanged. The final full run verifies this policy and
still fails one unrelated, unfiltered contrast report described below.

**Measured-scaling exception (current policy).** A controlled probe showed the iOS 26.3
warning is intermittent and font-independent: six back-to-back audits of the unchanged
empty workspace flagged all 14 visible texts (headline, subheadline, body, button and
slider labels) on two audits and none on the other four. The owner approved broadening the
exception from the nine two-photo labels to any text measured scaling in the same screen
state. Debug builds launched with `-uiTestDynamicTypeHook YES` override the SwiftUI
Dynamic Type size when the UI test posts a Darwin notification; release builds contain no
hook. Before each workspace Dynamic Type audit, `auditWorkspace` switches to the other size
and back and records the height of every visible static text, and of each button whose
text SwiftUI folds into the button element. During the audit it accepts the
exact SwiftUI font warning on iOS 26.3 only for a static text whose label and current frame
match a text that grew at least 1.5×. Tiles the lazy layout grid unloads at the other size
are accepted provisionally, then revealed and measured after the audit, and a label that did
not grow fails the test. Fixed-size text, element-less reports, other warnings, categories
and OS versions still fail. Each acceptance is attached to the test result.
Comparison evidence: `.amp/in/artifacts/audit-size.xcresult` and `.amp/in/audit-size.log`.
The temporary diagnostic tests were removed.
The final-source retained pinning test passes on a fresh simulator, including actual
picker import, dirty footer/preview geometry, Save/reopen and largest-text reachability
via the photo-strip shortcut (`workspace-pinning-ordered.xcresult`, 315.8 seconds).
All six final captures were directly inspected. Rotation uses full-width stacked buttons
at accessibility text sizes and keeps its normal horizontal row, eliminating the narrow
columns found in the earlier capture. The largest-text journey visits sections in visual
order; attempt limits and whole-control containment requirements were not weakened.
An earlier post-rotation run failed a backward lookup for an offscreen lazy layout button;
that failed run remains recorded in `workspace-pinning-stacked-rotation.xcresult`.
No category is skipped. Only the approved layout-label policy above is being added.
The old occluded-editor-navigation exceptions are removed; the previously approved
narrow system-discard-alert Dynamic Type exception remains.

The approved policy passed the scaling comparison and accepted exactly four matching
warnings in `workspace-scoped-audit-full.xcresult`; 62 core tests and four other UI
journeys passed. That run's main journey stopped on a 0.0000102pt right-edge difference
in AX preview containment. Its assertion now permits only 0.001pt numerical roundoff.
A subsequent focused run found Zoom's correct 105% label on the Stepper, not a separate
StaticText; those assertions now target the Stepper. The next main run reached an
unfiltered contrast failure on `photoControls` in the disabled-swap audit. The capture
shows that heading above the scroll viewport and readable visible swap/footer content,
but the underlying audit cause is not established. This contrast report is not covered
by the layout exception. The final-source full suite in
`workspace-scoped-audit-final.xcresult` finishes with **66 passed, 1 failed, 0 skipped**:
62 core tests and all four other UI journeys pass. All four Focus labels grow from 18pt
to 116.7pt, and exactly four approved warnings are accepted and attached. The remaining
failure is `photoControls` contrast: reported label frame `(16, 77.7, 47, 20.3)` lies
outside workspaceControls `(0, 326, 402, 390)`. The final normal/large scaling and
disabled-swap captures were inspected. No contrast exception was added. The main
journey stops at that audit, so its subsequent save/relaunch/export assertions have
not completed on this final source; the suite is not green and backlog gates stay open.

A follow-up [standalone scroll-contrast reproduction](Diagnostics/ScrollContrastRepro/README.md)
now reproduces the clipped-out heading report without any collage code, images, storage,
or disabled controls. Visible normal-contrast text passes, while scrolling it behind
pinned content produces the warning. Explicit scroll/content accessibility containment,
clipping, and lazy layout do not fix it; List instead reports a different clipped-out row.
The fixture's final strict run has **1 passing control and 7 unfiltered failures**
(including the deliberately pale visible-text control), not a green application gate.
Production views, audits, and exceptions are unchanged. The reproduction supports a
framework/audit clipping interaction; its private implementation and other OS versions
remain unverified. No Apple report has been submitted.

The owner has accepted the single known Photo-heading contrast failure as non-blocking
for continued native development. It remains visible in test results; this is not an
additional audit exception or acceptance of unrelated failures. Apple feedback is a
non-blocking P3 follow-up in Beads (`collage-ios-later.3`). The original audited journey
is retained, with focused functional verification independent of its early audit failure.

Focused continuation now passes **63 tests, 0 failures, 0 skips** in
`.amp/in/artifacts/native-functional-save-export.xcresult`: all 62 core tests plus
`testSavedEditsReopenDiscardAndExport`. The real-picker journey changes layout,
rotation, zoom, spacing, radius and background; saves without navigating; relaunches
and reopens the same project; discards a reset draft back to the saved transforms;
then creates a 608 × 1080 JPEG, opens the native share sheet, reaches the Photos
add permission prompt (denied), invalidates the prepared export and returns to the
workspace. All six retained screenshots were inspected. The existing core suites
continue to decode real PNG/JPEG output; this UI run checks readiness and sharing,
not a new pixel-by-pixel preview/export comparison.

This focused test is functional coverage, not an accessibility pass: it calls the
shared export helper with `auditAccessibility: false`, while the original audited
journey retains the default full export audits and all its existing checks.
An intervening run exposed a separate **unwaived export-screen Dynamic Type warning**
at the default export audit, before image creation. Evidence is
`native-save-reopen-export-final.xcresult`; investigation is tracked as
`collage-ios-later.4`, not covered by the accepted Photo contrast failure. The full
native accessibility suite has not been rerun or declared green.

Negative control: `layout-scaling-fixed-font-clean.xcresult` fails the new growth guard
for Left Focus at 18pt in both size settings. Semantic typography was restored before
all normal runs. Initial scoped evidence: `workspace-scoped-audit-full.xcresult`.
Earlier workspace evidence: `.amp/in/workspace-validation.log`,
`.amp/in/artifacts/workspace-validation.xcresult` and inspected captures under
`.amp/in/artifacts/workspace-review/`.
An unsigned **arm64 device build also passes** (`.amp/in/workspace-device-build.log`),
but no app was signed or installed on the connected iPhone 12 and no phone settings
were changed. Hardware, iOS 18 and device-memory limits remain unverified.

### Project management verification

The unsigned build and **62 core tests in 11 suites pass** on iPhone 17 Pro /
iOS 26.3.1. A focused UI run passes both the library/About test and the new project
management journey: real photo import, rotation/save, rename, independent duplicate,
confirmed deletion/cancellation, backup through the system Files and share sheets,
restore into a new project, and preserved photos/rotation. Default rename/delete/backup
audits pass without new exceptions. Largest-text rename/delete audits pass; backup
save/share controls remain reachable by scrolling. Final captures were inspected.

**The full UI suite is not green.** The existing import/edit/export journey stops at
its default editor accessibility audit with XCTest error -56, "Audit failed to complete
in time." This recurred in a targeted rerun and after restarting the dedicated simulator;
the cause is not established. No audit was skipped or given a new exception. The
largest-text shell test passed in the broader run. Evidence is under `.amp/in/`:
`management-final.log`, `management-focused.log`, `management-regression.log`,
`management-regression-reboot.log`, their `.xcresult` bundles in `artifacts/`, and
`artifacts/management-review/`. This records the earlier project-management checkpoint;
see the current-state and sixteen-photo sections above for subsequent integration.

The milestone notes below describe earlier runs, not a current all-green suite.

The editor integration was checked on the iOS 26.3 simulator using Xcode 26.3:
the unsigned build and 45 core tests pass. Both existing shell UI tests pass.
The expanded real-picker journey verifies layout selection, asymmetric crop position,
rotation, zoom, swapping, save/relaunch/reopen, reset and Cancel without a functional
assertion failure. A separate read of the persisted manifest confirms the selected
layout, swapped photo IDs and transform. The 105-layout drift check passes.

The complete suite now passes: **45 core tests in eight suites and three UI tests**.
The two normal-size scrolled-editor audits use owner-approved exceptions only on
iOS 26.3 for the current horizontal-position caption and slot-menu StaticText
labels. Both their pre-audit and reported frames must intersect the editor's
navigation bar. Other labels, element types, visible instances, nil-element
issues, other categories and other OS versions are not exempted. Each exception
retains its label and both frames in an xcresult text attachment and the test log.
The final run recorded exactly four exceptions: those two labels in each state.

Contrast runs separately from checks that can temporarily change font sizes;
every audit category still runs. The same journey also asserts that both labels
are fully visible and runs an additional **unfiltered** contrast audit there.
Default editor, largest-text and all other screen audits remain unfiltered.

The disabled Swap button now remains readable instead of fading into its surface,
while retaining its disabled semantics. The journey checks this state before
selecting a swap destination. A non-filtering diagnostic probe confirmed that the
remaining two labels fail while occluded by navigation chrome and pass unchanged
when scrolled fully into view. Another experiment reports a label wholly outside
its scroll viewport. This supports an occlusion-dependent audit problem, not a
confirmed visible text-color defect; the exact XCTest/SwiftUI cause remains
unestablished. The approved exceptions do not assert a known Apple root cause or
justify broad audit exclusions. An independent read-only review reached the same
limited conclusion about the occlusion dependency.

Container, clipping, scroll-edge and full-screen experiments were reverted; the
temporary probe was removed. Beads `collage-ios-editor.2` is verified and closed;
broader editor styling controls remain in the parent task. Final evidence:
`.amp/in/artifacts/native-a11y-scoped-final.xcresult`,
`.amp/in/native-a11y-scoped-final-build.log` and `.amp/in/native-a11y-scoped-final.log`.
The earlier strict failing run remains in `.amp/in/artifacts/native-a11y-final.xcresult`.
Controlled scroll evidence:
`.amp/in/artifacts/native-audit-reversible.xcresult` and its matching log.
Large-text menu/button clipping found during inspection was fixed with flexible,
full-width rows. Save-error UI has not been fault-injected; atomic save failures
remain covered by store tests. Earlier shell runs intermittently failed opening
About at large text; the current run passed that check unchanged.

On this toolchain, command-line system dark
appearance requests were ignored, producing light screenshots even when the API
reported dark. Dark rendering and both accessibility audits were checked separately
with a temporary SwiftUI `.preferredColorScheme(.dark)` override, then that override
was removed. Automatic system appearance switching remains unverified; no forced
appearance or test-only rendering hook is included in the app.

### Style controls verification

Claude implemented the style controls; simulator integration and UI verification
were performed in the coordinator checkout. The final compact sheet replaces
experimental inline swatch grids/rows, which caused excessive scrolling and audit
reports. The native preset menu keeps all ten choices without a long palette grid.
The sheet's Done checkmark follows the existing accessible toolbar-icon pattern.
It edits the same draft; opening a saved custom color does not rewrite its channels.

The unsigned simulator build, **50 core tests in nine suites and all three retained
UI tests pass together** on iPhone 17 Pro/iOS 26.3. The real-picker journey now also
adjusts spacing and radius, selects Lavender, opens/dismisses the system color
picker without changing it, changes real picker opacity to a custom translucent
background, saves/relaunches/reopens, and verifies settings and existing photo
transforms. A discarded black/zero-gap/max-radius draft leaves the saved settings
unchanged. Transparent background persists into the largest-text relaunch.

Default, preset, transparent and largest-text style audits are unfiltered. The
existing four photo-control occlusion exceptions retain their original scope.
Gestures position sliders fully onscreen and stop scrolling when the preview
reaches the top; fixed repeated downward swipes could dismiss the editor sheet.
Largest-text photo controls are checked for reachability and captured, then the
editor is audited in its stable top viewport. The style sheet is audited separately.

A temporary medium-detent presentation check also passed; it was removed after
capturing and inspecting the result. All style controls fit in that default-size
sheet. The parent may show photo controls, not the preview, behind the sheet;
Done returns to the updated preview without saving. Expanded/default, custom,
transparent and largest-text captures were inspected. Large text uses scrolling
and wrapping rather than shrinking text to fit. No scratch UI route remains.

Final evidence: `.amp/in/artifacts/native-style-bounded.xcresult`,
`.amp/in/native-style-bounded.log` and `.amp/in/native-style-bounded-build.log`.
The post-probe-removal build is `.amp/in/native-style-clean-build.log`.
Beads `collage-ios-editor.3` is verified and closed; broader milestone work,
including export/share UI, remains open. Hardware, iOS18 runtime, automatic dark
switching and device-memory limits remain unverified. Unsaved editor drafts still
follow the existing swipe-dismiss/discard behavior; dirty-draft confirmation has
not been added as part of styling.
