import FirebaseAnalytics

enum AnalyticsManager {

    // MARK: - Onboarding

    static func onboardingPageViewed(_ page: Int) {
        #if !DEBUG
        Analytics.logEvent("onboarding_page_view", parameters: ["page_index": page])
        #endif
    }

    static func permissionGranted(type: String) {
        #if !DEBUG
        Analytics.logEvent("permission_granted", parameters: ["permission_type": type])
        #endif
    }

    static func onboardingFishSelected(fishId: String) {
        #if !DEBUG
        Analytics.logEvent("onboarding_fish_selected", parameters: ["fish_id": fishId])
        #endif
    }

    static func onboardingGoalSet() {
        #if !DEBUG
        Analytics.logEvent("onboarding_goal_set", parameters: nil)
        #endif
    }

    static func onboardingCompleted() {
        #if !DEBUG
        Analytics.logEvent("onboarding_complete", parameters: nil)
        #endif
    }

    // MARK: - Screen Views

    static func screenViewed(_ name: String) {
        #if !DEBUG
        Analytics.logEvent(AnalyticsEventScreenView,
                           parameters: [AnalyticsParameterScreenName: name])
        #endif
    }

    // MARK: - Gameplay

    static func tankDied() {
        #if !DEBUG
        Analytics.logEvent("tank_died", parameters: nil)
        #endif
    }

    static func dailyGoalAchieved() {
        #if !DEBUG
        Analytics.logEvent("daily_goal_achieved", parameters: nil)
        #endif
    }

    static func awardUnlocked(awardId: String) {
        #if !DEBUG
        Analytics.logEvent("award_unlocked", parameters: ["award_id": awardId])
        #endif
    }

    // MARK: - Monetization

    static func packPurchased(packId: String) {
        #if !DEBUG
        Analytics.logEvent(AnalyticsEventPurchase, parameters: [
            AnalyticsParameterItemID: "com.fishsteps.\(packId)",
            AnalyticsParameterValue: 0.99,
            AnalyticsParameterCurrency: "USD"
        ])
        #endif
    }

    static func rescuePurchased() {
        #if !DEBUG
        Analytics.logEvent(AnalyticsEventPurchase, parameters: [
            AnalyticsParameterItemID: "com.fishsteps.rescue_tank",
            AnalyticsParameterValue: 0.99,
            AnalyticsParameterCurrency: "USD"
        ])
        #endif
    }

    static func adRewardGranted() {
        #if !DEBUG
        Analytics.logEvent("ad_reward_granted",
                           parameters: ["reward_type": "tank_refill"])
        #endif
    }
}
