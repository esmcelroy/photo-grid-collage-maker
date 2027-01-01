import SwiftUI

@main
struct CollageMakerApp: App {
    #if DEBUG
    @StateObject private var dynamicTypeHook = UITestDynamicTypeHook.shared
    #endif

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            LibraryView()
                .transformEnvironment(\.dynamicTypeSize) { size in
                    if let override = dynamicTypeHook.override { size = override }
                }
            #else
            LibraryView()
            #endif
        }
    }
}

#if DEBUG
/// UI tests switch Dynamic Type at runtime to measure that the visible text scales before
/// accepting iOS 26.3's false "font size" audit warnings. It listens only when launched with
/// `-uiTestDynamicTypeHook YES`; release builds do not contain it.
@MainActor
final class UITestDynamicTypeHook: ObservableObject {
    static let shared = UITestDynamicTypeHook()
    static let largestNotification = "ca.esmcelroy.CollageMaker.uiTest.dynamicType.largest"
    static let normalNotification = "ca.esmcelroy.CollageMaker.uiTest.dynamicType.normal"
    static let resetNotification = "ca.esmcelroy.CollageMaker.uiTest.dynamicType.reset"

    @Published private(set) var override: DynamicTypeSize?

    private init() {
        guard UserDefaults.standard.bool(forKey: "uiTestDynamicTypeHook") else { return }
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        for name in [Self.largestNotification, Self.normalNotification, Self.resetNotification] {
            CFNotificationCenterAddObserver(center, nil, { _, _, name, _, _ in
                let received = name?.rawValue as String?
                Task { @MainActor in UITestDynamicTypeHook.shared.apply(received) }
            }, name as CFString, nil, .deliverImmediately)
        }
    }

    private func apply(_ name: String?) {
        switch name {
        case Self.largestNotification: override = .accessibility5
        case Self.normalNotification: override = .large
        default: override = nil
        }
    }
}
#endif
