import UIKit

/// The menu shown by touching and holding the app icon: the first favourites,
/// then search and route planning. The system shows four.
@MainActor
enum HomeScreenQuickActions {
    static func update(favourites: [IntentStop]) {
        UIApplication.shared.shortcutItems = items(favourites: favourites)
    }

    static func items(favourites: [IntentStop]) -> [UIApplicationShortcutItem] {
        let stops = favourites.prefix(2).map { favourite in
            item(
                .openStop(id: favourite.stop.id),
                title: favourite.displayName,
                subtitle: favourite.label == nil ? favourite.stop.displaySubtitle : favourite.stop.displayName,
                symbol: "star.fill"
            )
        }
        return stops + [
            item(.openScreen(.search), title: String(localized: "Search"), symbol: "magnifyingglass"),
            item(
                .openScreen(.plan),
                title: String(localized: "Plan Route"),
                symbol: "arrow.triangle.turn.up.right.diamond.fill"
            ),
        ]
    }

    /// Opens what a quick action points at. Returns whether it is one of ours.
    @discardableResult
    static func open(_ item: UIApplicationShortcutItem, store: TransitIntentHandoffStore = .shared) -> Bool {
        guard let handoff = URL(string: item.type).flatMap(TransitIntentHandoff.init(url:)) else { return false }
        TransitIntentHandoff.save(handoff, store: store)
        return true
    }

    /// The deep link doubles as the action's type.
    private static func item(
        _ link: TransitDeepLink,
        title: String,
        subtitle: String? = nil,
        symbol: String
    ) -> UIApplicationShortcutItem {
        UIApplicationShortcutItem(
            type: link.url.absoluteString,
            localizedTitle: title,
            localizedSubtitle: subtitle,
            icon: UIApplicationShortcutIcon(systemImageName: symbol)
        )
    }
}

/// Receives Home Screen quick actions, which SwiftUI has no API for.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _: UIApplication,
        configurationForConnecting session: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        // The quick action that launched the app arrives here.
        if let item = options.shortcutItem {
            HomeScreenQuickActions.open(item)
        }
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(
        _: UIWindowScene,
        performActionFor item: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        completionHandler(HomeScreenQuickActions.open(item))
    }
}
