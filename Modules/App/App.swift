//
//  App.swift
//  ForPDA
//
//  Created by Ilia Lubianoi on 20.03.2024.
//

import SwiftUI
import ComposableArchitecture
import AppFeature
import CacheClient
import Models
import Security

// MARK: - One-shot identity wipe (QMS diagnosis build)

/// Removes every generic/internet password in the app keychain and resets
/// the app's user-defaults domain exactly once, so the next login creates a
/// brand-new client identity. A keychain marker prevents repeated wipes.
private enum IdentityWipe {
    private static let markerService = "forpda.identityWipe.v1"
    private static let markerAccount = "done"

    static func runIfNeeded() {
        let markerQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: markerService,
            kSecAttrAccount as String: markerAccount
        ]
        var markerItem: CFTypeRef?
        let markerStatus = SecItemCopyMatching(markerQuery as CFDictionary, &markerItem)
        guard markerStatus == errSecItemNotFound else { return }

        for passwordClass in [kSecClassGenericPassword, kSecClassInternetPassword] {
            let query: [String: Any] = [kSecClass as String: passwordClass]
            SecItemDelete(query as CFDictionary)
        }

        if let bundleId = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: bundleId)
        }

        let marker: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: markerService,
            kSecAttrAccount as String: markerAccount,
            kSecAttrLabel as String: "identity-wipe-done",
            kSecValueData as String: Data("1".utf8)
        ]
        SecItemAdd(marker as CFDictionary, nil)
    }
}

// MARK: - Main View

@main
struct ForPDAApp: App {
    
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @Dependency(\.cacheClient) private var cacheClient

    init() {
        IdentityWipe.runIfNeeded()
    }
    
    var body: some Scene {
        WithPerceptionTracking {
            WindowGroup {
                if TestContext.current == nil {
                    AppView(store: appDelegate.store)
                        .onChange(of: scenePhase) { newScenePhase in
                            appDelegate.store.send(.scenePhaseDidChange(from: scenePhase, to: newScenePhase))
                        }
                        .onOpenURL { url in
                            appDelegate.store.send(.deeplink(url))
                        }
                        .tint(Color(.Theme.primary))
                }
            }
            .backgroundTask(.appRefresh(appDelegate.store.notificationsId)) { _ in
                await appDelegate.store.send(.registerBackgroundTask).finish()
                await appDelegate.store.send(.backgroundTaskInvoked).finish()
            }
        }
    }
}

#Preview {
    AppView(store: Store(initialState: AppFeature.State()) { AppFeature() })
}
