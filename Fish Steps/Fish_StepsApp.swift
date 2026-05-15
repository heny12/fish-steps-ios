//
//  Fish_StepsApp.swift
//  Fish Steps
//
//  Created by Henry Chipman on 4/6/26.
//

import SwiftUI
import BackgroundTasks
import GoogleMobileAds
import RevenueCat
import FirebaseCore
import AppTrackingTransparency

struct Secrets {
    static func getKey(for name: String) -> String {
        guard let url = Bundle.main.url(forResource: "Secrets", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let dict = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: String] else {
            print("[Secrets] Could not find or read Secrets.plist")
            return ""
        }
        return dict[name] ?? ""
    }
    
    static var revenueCatTestKey: String { getKey(for: "RevenueCatTestKey") }
    static var revenueCatProdKey: String { getKey(for: "RevenueCatProdKey") }
    static var adMobTestKey: String { getKey(for: "AdMobTestKey") }
    static var adMobProdKey: String { getKey(for: "AdMobProdKey") }
}

class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        #if !DEBUG
        FirebaseApp.configure()
        #endif

        #if DEBUG
        Purchases.logLevel = .debug
        #endif
        #if DEBUG
        Purchases.configure(withAPIKey: Secrets.revenueCatTestKey)
        #else
        Purchases.configure(withAPIKey: Secrets.revenueCatProdKey)
        #endif

        // Sync any previously purchased packs (e.g. after reinstall)
        Task { @MainActor in
            if let customerInfo = try? await Purchases.shared.customerInfo() {
                PurchaseManager.shared.syncPurchases(from: customerInfo)
            }
        }

        return true
    }

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        return .portrait
    }
}

@main
struct Fish_StepsApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding = false
    @StateObject private var healthManager: HealthManager
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // For returning users, request permissions immediately on launch.
        // New users will be prompted from the onboarding permissions page instead.
        let alreadyOnboarded = UserDefaults.standard.bool(forKey: "hasSeenOnboarding")
        _healthManager = StateObject(wrappedValue: HealthManager(autoRequestPermissions: alreadyOnboarded))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(healthManager)
                .onAppear {
                    UIDevice.current.setValue(UIInterfaceOrientation.portrait.rawValue, forKey: "orientation")
                }
                .fullScreenCover(isPresented: Binding(
                    get: { !hasSeenOnboarding },
                    set: { if !$0 { hasSeenOnboarding = true } }
                )) {
                    OnboardingView(isPresented: Binding(
                        get: { !hasSeenOnboarding },
                        set: { if !$0 { hasSeenOnboarding = true } }
                    ))
                    .environmentObject(healthManager)
                }
        }
        .onChange(of: hasSeenOnboarding) { completed in
            if completed {
                healthManager.refreshSteps()
                healthManager.startLivePedometer()
            }
        }
        .onChange(of: scenePhase) { phase in
            switch phase {
            case .active:
                if hasSeenOnboarding { 
                    healthManager.startLivePedometer() 
                    
                    ATTrackingManager.requestTrackingAuthorization { _ in
                        MobileAds.shared.start(completionHandler: nil)
                    }
                }
            case .background:
                healthManager.stopLivePedometer()
                scheduleAppRefresh()
            case .inactive:
                healthManager.stopLivePedometer()
                healthManager.persistFillLevel()
            default:
                break
            }
        }
        .backgroundTask(.appRefresh("com.fishsteps.app.refresh")) {
            await withCheckedContinuation { continuation in
                healthManager.performBackgroundRefresh {
                    scheduleAppRefresh()
                    continuation.resume()
                }
            }
        }
    }

    private func scheduleAppRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: "com.fishsteps.app.refresh")
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60) // earliest 15 min from now
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            print("[FishSteps] Background refresh scheduling failed: \(error.localizedDescription)")
        }
    }
}
