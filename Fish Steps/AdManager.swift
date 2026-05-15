import SwiftUI
import Combine
import GoogleMobileAds

class AdManager: NSObject, ObservableObject {
    static let shared = AdManager()

    #if DEBUG
    private let adUnitID = Secrets.adMobTestKey  // Google test rewarded ad
    #else
    private let adUnitID = Secrets.adMobProdKey
    #endif

    @Published var isAdPlaying: Bool = false
    @Published var rewardGranted: Bool = false

    private var rewardedAd: RewardedAd?
    private var onReward: (() -> Void)?
    private var presentationTimeout: DispatchWorkItem?

    private override init() {
        super.init()
        loadAd()
    }

    // MARK: - Load

    private func loadAd() {
        let request = Request()
        RewardedAd.load(with: adUnitID, request: request) { [weak self] ad, error in
            DispatchQueue.main.async {
                if let error {
                    print("[AdManager] Failed to load rewarded ad: \(error.localizedDescription)")
                    return
                }
                self?.rewardedAd = ad
                self?.rewardedAd?.fullScreenContentDelegate = self
                print("[AdManager] Rewarded ad loaded and ready.")
            }
        }
    }

    // MARK: - Show

    func showRewardedAd(onReward: @escaping () -> Void) {
        guard !isAdPlaying else { return }
        self.onReward = onReward
        self.rewardGranted = false

        guard let ad = rewardedAd else {
            print("[AdManager] Ad not ready — granting reward as fallback.")
            grantReward()
            return
        }

        isAdPlaying = true
        schedulePresentationTimeout()

        // Defer presentation so any in-flight SwiftUI sheet/overlay animations finish
        // before we try to present on top — otherwise the hosting VC's view may still
        // be mid-transition and not yet attached to the window.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self else { return }
            guard let rootVC = self.topMostViewController() else {
                self.cancelPresentationTimeout()
                self.isAdPlaying = false
                self.grantReward()
                return
            }
            ad.present(from: rootVC) { [weak self] in
                self?.cancelPresentationTimeout()
                DispatchQueue.main.async { self?.grantReward() }
            }
        }
    }

    // MARK: - Timeout

    private func schedulePresentationTimeout() {
        cancelPresentationTimeout()
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.isAdPlaying else { return }
            print("[AdManager] Ad presentation timed out — granting reward as fallback.")
            self.isAdPlaying = false
            self.rewardedAd = nil
            self.loadAd()
            self.grantReward()
        }
        presentationTimeout = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: item)
    }

    private func cancelPresentationTimeout() {
        presentationTimeout?.cancel()
        presentationTimeout = nil
    }

    // MARK: - Helpers

    private func grantReward() {
        rewardGranted = true
        AnalyticsManager.adRewardGranted()
        onReward?()
        onReward = nil
    }

    private func topMostViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes
        guard let windowScene = (scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first) as? UIWindowScene,
              let window = windowScene.windows.first(where: { $0.isKeyWindow }),
              let root = window.rootViewController else {
            return nil
        }

        // Walk the presented VC chain, but only step into VCs whose views
        // are actually attached to the window — SwiftUI hosting controllers
        // can exist in the chain while their views are still transitioning.
        var top = root
        while let next = top.presentedViewController,
              next.isViewLoaded,
              next.view.window != nil {
            top = next
        }

        // Final safety: if even `top` lost its window attachment, fall back to root.
        guard top.isViewLoaded, top.view.window != nil else {
            return root
        }
        return top
    }
}

// MARK: - FullScreenContentDelegate

extension AdManager: FullScreenContentDelegate {
    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        cancelPresentationTimeout()
        DispatchQueue.main.async {
            self.isAdPlaying = false
            self.rewardedAd = nil
            self.loadAd()
        }
    }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        print("[AdManager] Failed to present ad: \(error.localizedDescription)")
        cancelPresentationTimeout()
        DispatchQueue.main.async {
            self.isAdPlaying = false
            self.rewardedAd = nil
            self.loadAd()
            self.grantReward()
        }
    }
}
