import Foundation
import Combine
import StoreKit
import UIKit

enum AchievementType: String, Codable {
    case steps, distance, streak
}

struct Award: Identifiable, Codable {
    let id: String
    let title: String
    let description: String
    let iconName: String
    let achievementType: AchievementType
    let targetValue: Double     // steps count, miles, or days depending on type
    let prizeDescription: String
    let prizeItemId: String?    // links to InventoryManager item ID; nil = recognition only

    var requirementLabel: String {
        switch achievementType {
        case .steps:    return "\(Int(targetValue).formatted()) steps"
        case .distance: return String(format: "%.1f mi walked", targetValue)
        case .streak:   return "\(Int(targetValue))-day streak"
        }
    }
}

class AwardsManager: ObservableObject {
    static let shared = AwardsManager()

    @Published var unlockedIds: Set<String> = []
    @Published var pendingCelebrationIds: [String] = []

    let allAwards: [Award] = {
        var awards: [Award] = [
        // MARK: Steps
        Award(id: "baby_steps",     title: "Baby Steps",          description: "Take your first 10,000 total steps.",           iconName: "figure.walk",   achievementType: .steps,    targetValue: 10_000,    prizeDescription: "Unlocks: Guppy",        prizeItemId: "fish_guppy"),
        Award(id: "steps_25k",      title: "Puddle Jumper",       description: "Reach 25,000 total steps.",                      iconName: "drop.fill",     achievementType: .steps,    targetValue: 25_000,    prizeDescription: "Unlocks: Cherry Shrimp", prizeItemId: "fish_shrimp"),
        Award(id: "novice_swimmer", title: "Novice Swimmer",       description: "Reach 50,000 total steps.",                     iconName: "fish.fill",     achievementType: .steps,    targetValue: 50_000,    prizeDescription: "Unlocks: Sea Turtle",   prizeItemId: "fish_turtle"),
        Award(id: "steps_75k",      title: "Tide Pool Explorer",   description: "Reach 75,000 total steps.",                     iconName: "water.waves",   achievementType: .steps,    targetValue: 75_000,    prizeDescription: "Unlocks: Cuttlefish",    prizeItemId: "fish_cuttlefish"),
        Award(id: "reef_explorer",  title: "Reef Explorer",        description: "Reach 100,000 total steps.",                    iconName: "star.fill",     achievementType: .steps,    targetValue: 100_000,   prizeDescription: "Unlocks: Clownfish",    prizeItemId: "fish_clownfish"),
        Award(id: "ocean_master",   title: "Ocean Master",         description: "Reach 500,000 total steps.",                    iconName: "water.waves",   achievementType: .steps,    targetValue: 500_000,   prizeDescription: "Unlocks: Blue Tang",    prizeItemId: "fish_tang"),
        Award(id: "poseidon",       title: "Crown of Poseidon",    description: "Walk an incredible 1,000,000 steps.",            iconName: "crown.fill",    achievementType: .steps,    targetValue: 1_000_000, prizeDescription: "Unlocks: Great White",  prizeItemId: "fish_shark"),
        Award(id: "steps_250k",     title: "Jellyfish Journey",    description: "Reach 250,000 total steps.",                    iconName: "bubbles.and.sparkles", achievementType: .steps, targetValue: 250_000, prizeDescription: "Unlocks: Jellyfish", prizeItemId: "fish_jellyfish"),
        Award(id: "steps_2m",       title: "Ocean Emperor",        description: "Walk 2,000,000 total steps.",                   iconName: "crown",         achievementType: .steps,    targetValue: 2_000_000, prizeDescription: "Unlocks: Orca",      prizeItemId: "fish_orca"),
        Award(id: "steps_5m",       title: "Lord of the Abyss",    description: "Reach a massive 5,000,000 steps.",              iconName: "flashlight.on.fill", achievementType: .steps, targetValue: 5_000_000, prizeDescription: "Unlocks: Anglerfish", prizeItemId: "fish_angler"),
        Award(id: "steps_10m",      title: "Eternal Walker",       description: "Achieve legendary status with 10M steps.",      iconName: "star.circle.fill", achievementType: .steps, targetValue: 10_000_000, prizeDescription: "Unlocks: Poseidon's Trident", prizeItemId: "decor_trident"),

        // MARK: Jellyfish Expansion
        Award(id: "steps_750k",     title: "Lunar Drifter",        description: "Reach 750,000 total steps.",                    iconName: "moon.stars.fill", achievementType: .steps,    targetValue: 750_000,   prizeDescription: "Unlocks: Moon Jelly",   prizeItemId: "fish_jelly_moon"),
        Award(id: "steps_1_5m",     title: "Deadly Drifter",       description: "Reach 1,500,000 total steps.",                   iconName: "skull.fill",      achievementType: .steps,    targetValue: 1_500_000, prizeDescription: "Unlocks: Box Jelly",    prizeItemId: "fish_jelly_box"),

        // MARK: Distance
        Award(id: "first_mile",       title: "First Mile",         description: "Walk your very first mile.",                    iconName: "shoeprints.fill",  achievementType: .distance, targetValue: 1.0,   prizeDescription: "Unlocks: Conch Shell",  prizeItemId: "decor_conch"),
        Award(id: "dist_10mi",        title: "Pebble Skipper",     description: "Walk 10 total miles.",                          iconName: "star.circle.fill", achievementType: .distance, targetValue: 10.0,  prizeDescription: "Unlocks: Sea Star",     prizeItemId: "decor_starfish"),
        Award(id: "marathon_walker",  title: "Marathon Walker",    description: "Walk the distance of a full marathon (26.2 mi).", iconName: "figure.run",     achievementType: .distance, targetValue: 26.2,  prizeDescription: "Unlocks: Treasure Chest", prizeItemId: "decor_chest"),
        Award(id: "dist_50mi",        title: "Coastal Cruiser",    description: "Walk 50 total miles.",                          iconName: "drop.circle.fill", achievementType: .distance, targetValue: 50.0,  prizeDescription: "Unlocks: Pleco",        prizeItemId: "fish_pleco"),
        Award(id: "dist_75mi",        title: "Abyss Voyager",      description: "Walk 75 total miles.",                          iconName: "location.circle.fill", achievementType: .distance, targetValue: 75.0,  prizeDescription: "Unlocks: Shipwreck",    prizeItemId: "decor_shipwreck"),
        Award(id: "century_hiker",    title: "Century Hiker",      description: "Walk 100 total miles.",                         iconName: "mountain.2.fill",  achievementType: .distance, targetValue: 100.0, prizeDescription: "Unlocks: Vintage Diver", prizeItemId: "decor_diver"),
        Award(id: "distance_legend",  title: "Distance Legend",    description: "Walk 500 total miles.",                         iconName: "globe.americas.fill", achievementType: .distance, targetValue: 500.0, prizeDescription: "Unlocks: Stone Castle", prizeItemId: "decor_castle"),
        Award(id: "dist_250mi",     title: "Coastal Traveler",     description: "Walk 250 total miles.",                         iconName: "map.fill",      achievementType: .distance, targetValue: 250.0, prizeDescription: "Unlocks: Vibrant Coral", prizeItemId: "decor_corals"),
        Award(id: "dist_1000mi",    title: "The Long Haul",        description: "Walk 1,000 total miles.",                       iconName: "truck.box.fill", achievementType: .distance, targetValue: 1000.0, prizeDescription: "Unlocks: Narwhal",   prizeItemId: "fish_narwhal"),
        Award(id: "dist_2500mi",    title: "Transcontinental",     description: "Walk 2,500 total miles (cross a continent).",  iconName: "airplane",      achievementType: .distance, targetValue: 2500.0, prizeDescription: "Unlocks: Sunken Sub",  prizeItemId: "decor_submarine"),
        Award(id: "dist_5000mi",    title: "Nomad of the Deep",    description: "Walk 5,000 total miles.",                       iconName: "infinity",      achievementType: .distance, targetValue: 5000.0, prizeDescription: "Unlocks: Manta Ray",   prizeItemId: "fish_manta"),

        // MARK: Streak
        Award(id: "streak_2",   title: "Two Step",        description: "Hit your step goal 2 days in a row.",   iconName: "shoe.2",            achievementType: .streak, targetValue: 2,   prizeDescription: "Unlocks: Neon Goby",   prizeItemId: "fish_goby"),
        Award(id: "streak_3",   title: "Hat Trick",       description: "Hit your step goal 3 days in a row.",   iconName: "flame.fill",        achievementType: .streak, targetValue: 3,   prizeDescription: "Unlocks: Hermit Crab", prizeItemId: "fish_hermit_crab"),
        Award(id: "streak_5",   title: "High Five",       description: "Hit your step goal 5 days in a row.",   iconName: "hand.raised.fill",  achievementType: .streak, targetValue: 5,   prizeDescription: "Unlocks: Crab",        prizeItemId: "fish_crab"),
        Award(id: "streak_7",   title: "Week Warrior",    description: "Hit your step goal 7 days in a row.",   iconName: "calendar.badge.checkmark", achievementType: .streak, targetValue: 7,   prizeDescription: "Unlocks: Sunken Wheel", prizeItemId: "decor_wheel"),
        Award(id: "streak_10",  title: "Perfect Ten",     description: "Hit your step goal 10 days in a row.",  iconName: "star.fill",         achievementType: .streak, targetValue: 10,  prizeDescription: "Unlocks: Swordfish",   prizeItemId: "fish_swordfish"),
        Award(id: "streak_20",  title: "Score of Days",   description: "Hit your step goal 20 days in a row.",  iconName: "moon.fill",         achievementType: .streak, targetValue: 20,  prizeDescription: "Unlocks: Pineapple",   prizeItemId: "decor_pineapple"),
        Award(id: "streak_30",  title: "Month of Motion", description: "Hit your step goal 30 days in a row.",  iconName: "bolt.fill",         achievementType: .streak, targetValue: 30,  prizeDescription: "Unlocks: Pufferfish",  prizeItemId: "fish_pufferfish"),
        Award(id: "streak_50",  title: "Habitual Hero",   description: "Hit your step goal 50 days in a row.",  iconName: "h.circle.fill",     achievementType: .streak, targetValue: 50,  prizeDescription: "Unlocks: Rusted Anchor", prizeItemId: "decor_anchor"),
        Award(id: "streak_75",  title: "Diamond Streaker",description: "Hit your step goal 75 days in a row.",  iconName: "diamond.fill",      achievementType: .streak, targetValue: 75,  prizeDescription: "Unlocks: Leafy Seadragon", prizeItemId: "fish_seadragon"),
        Award(id: "streak_100", title: "Century Streaker",description: "Hit your step goal 100 days in a row.", iconName: "trophy.fill",       achievementType: .streak, targetValue: 100, prizeDescription: "Recognition Award",    prizeItemId: nil),
        Award(id: "streak_180", title: "Half-Year Hero",  description: "Hit your step goal 180 days in a row.", iconName: "calendar.badge.clock", achievementType: .streak, targetValue: 180, prizeDescription: "Unlocks: Seahorse Trio", prizeItemId: "fish_seahorses"),
        Award(id: "streak_365", title: "Year of the Ocean", description: "Hit your step goal for a full year!", iconName: "sun.max.fill",      achievementType: .streak, targetValue: 365, prizeDescription: "Unlocks: Ancient Temple", prizeItemId: "decor_temple"),
        ]
        #if DEBUG
        awards.insert(Award(id: "debug_10_steps", title: "Debug Walker", description: "Walk 10 steps (debug only).", iconName: "ant.fill", achievementType: .steps, targetValue: 10, prizeDescription: "Debug Prize", prizeItemId: nil), at: 0)
        #endif
        return awards
    }()

    private init() {
        if let saved = UserDefaults.standard.array(forKey: "unlockedAwards") as? [String] {
            unlockedIds = Set(saved)
        }
        if let pending = UserDefaults.standard.array(forKey: "pendingCelebrations") as? [String] {
            pendingCelebrationIds = pending
        }
    }

    func evaluateMilestones(totalSteps: Double, currentStreak: Int) {
        let distanceMiles = totalSteps / 2000.0
        var newlyUnlocked: [Award] = []

        for award in allAwards {
            guard !unlockedIds.contains(award.id) else { continue }

            let met: Bool
            switch award.achievementType {
            case .steps:    met = totalSteps >= award.targetValue
            case .distance: met = distanceMiles >= award.targetValue
            case .streak:   met = Double(currentStreak) >= award.targetValue
            }

            if met {
                unlockedIds.insert(award.id)
                AnalyticsManager.awardUnlocked(awardId: award.id)
                newlyUnlocked.append(award)
                if let itemId = award.prizeItemId {
                    InventoryManager.shared.unlockItem(id: itemId)
                    InventoryManager.shared.autoEquipIfPossible(id: itemId)
                }
            }
        }

        if !newlyUnlocked.isEmpty {
            UserDefaults.standard.set(Array(unlockedIds), forKey: "unlockedAwards")
            pendingCelebrationIds.append(contentsOf: newlyUnlocked.map(\.id))
            UserDefaults.standard.set(pendingCelebrationIds, forKey: "pendingCelebrations")
            for award in newlyUnlocked {
                NotificationManager.shared.triggerAwardNotification(award: award)
            }

            if !UserDefaults.standard.bool(forKey: "hasRequestedReview") {
                UserDefaults.standard.set(true, forKey: "hasRequestedReview")
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    guard let scene = UIApplication.shared.connectedScenes
                        .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene
                    else { return }
                    SKStoreReviewController.requestReview(in: scene)
                }
            }
        }
    }

    func clearPendingCelebration(id: String) {
        pendingCelebrationIds.removeAll { $0 == id }
        UserDefaults.standard.set(pendingCelebrationIds, forKey: "pendingCelebrations")
    }
}
