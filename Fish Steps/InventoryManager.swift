import Foundation
import Combine

struct FishItem: Identifiable, Codable {
    let id: String
    let name: String
    let imageName: String
    let speedModifier: Double
    let baseScale: Double
}

struct DecorItem: Identifiable, Codable {
    let id: String
    let name: String
    let imageName: String
    let baseScale: Double
    var substrateDepth: Double = 0      // extra px to sink into substrate (positive = lower)
    var bubbleEmissionRate: Double = 0  // probability per frame of emitting a bubble (0 = none)
}

struct ShopBundle: Identifiable, Codable {
    let id: String
    let name: String
    let description: String
    let itemIds: [String]
    let priceInSteps: Int
}

class InventoryManager: ObservableObject {
    static let shared = InventoryManager()

    // Total Inventory Defaults
    let allFishes: [FishItem] = [
        FishItem(id: "fish_goldfish",  name: "Goldfish",    imageName: "goldfish",  speedModifier: 1.0, baseScale: 0.7),
        FishItem(id: "fish_neon_tetra",  name: "Neon Tetra",  imageName: "neon_tetra",  speedModifier: 1.4, baseScale: 0.45),
        FishItem(id: "fish_zebra_danio", name: "Zebrafish", imageName: "zebra_danio", speedModifier: 1.3, baseScale: 0.45),
        FishItem(id: "fish_guppy",     name: "Guppy",       imageName: "guppy",     speedModifier: 1.5, baseScale: 0.6),
        FishItem(id: "fish_clownfish", name: "Clownfish",   imageName: "clownfish", speedModifier: 1.2, baseScale: 0.7),
        FishItem(id: "fish_tang",      name: "Blue Tang",   imageName: "tang",      speedModifier: 1.1, baseScale: 1.1),
        FishItem(id: "fish_shark",     name: "Great White", imageName: "shark",     speedModifier: 0.8, baseScale: 2.2),
        FishItem(id: "fish_jellyfish",  name: "Jellyfish",   imageName: "jellyfish", speedModifier: 0.6, baseScale: 0.8),
        FishItem(id: "fish_orca",       name: "Orca",        imageName: "orca",      speedModifier: 1.1, baseScale: 2.5),
        FishItem(id: "fish_angler",     name: "Anglerfish",  imageName: "angler",    speedModifier: 0.7, baseScale: 1.2),
        FishItem(id: "fish_narwhal",    name: "Narwhal",     imageName: "narwhal",   speedModifier: 1.0, baseScale: 1.8),
        FishItem(id: "fish_manta",      name: "Manta Ray",   imageName: "manta",     speedModifier: 1.3, baseScale: 1.5),
        FishItem(id: "fish_seahorses",  name: "Seahorse Trio", imageName: "seahorses", speedModifier: 1.4, baseScale: 0.8),
        // Tropics
        FishItem(id: "fish_yellow_tang", name: "Yellow Tang", imageName: "yellow_tang", speedModifier: 1.2, baseScale: 0.9),
        FishItem(id: "fish_parrotfish", name: "Parrotfish", imageName: "parrotfish", speedModifier: 0.9, baseScale: 1.1),
        // Deep Sea
        FishItem(id: "fish_squid", name: "Giant Squid", imageName: "squid", speedModifier: 0.6, baseScale: 2.8),
        FishItem(id: "fish_eel", name: "Gulper Eel", imageName: "eel", speedModifier: 0.8, baseScale: 1.1),
        // Predator
        FishItem(id: "fish_barracuda", name: "Barracuda", imageName: "barracuda", speedModifier: 2.2, baseScale: 0.8),
        FishItem(id: "fish_hammerhead", name: "Hammerhead", imageName: "hammerhead", speedModifier: 1.4, baseScale: 2.0),
        // River
        FishItem(id: "fish_discus", name: "Discus Fish", imageName: "discus", speedModifier: 0.7, baseScale: 0.9),
        FishItem(id: "fish_catfish", name: "Wood Catfish", imageName: "catfish", speedModifier: 0.5, baseScale: 1.1),
        // Salmon
        FishItem(id: "fish_salmon_king", name: "King Salmon", imageName: "salmon_king", speedModifier: 1.5, baseScale: 1.0),
        FishItem(id: "fish_salmon_sockeye", name: "Sockeye Salmon", imageName: "salmon_sockeye", speedModifier: 1.6, baseScale: 1.0),
        FishItem(id: "fish_salmon_coho", name: "Coho Salmon", imageName: "salmon_coho", speedModifier: 1.7, baseScale: 1.0),
        // Arctic
        FishItem(id: "fish_beluga", name: "Beluga Whale", imageName: "beluga", speedModifier: 0.8, baseScale: 2.4),
        FishItem(id: "fish_arctic_char", name: "Arctic Char", imageName: "arctic_char", speedModifier: 1.3, baseScale: 0.85),
        // Aquarium Favorites
        FishItem(id: "fish_betta", name: "Betta Fish", imageName: "betta", speedModifier: 1.0, baseScale: 0.6),
        FishItem(id: "fish_angelfish", name: "Angelfish", imageName: "angelfish", speedModifier: 0.8, baseScale: 0.9),
        // Achievement Rewards
        FishItem(id: "fish_shrimp", name: "Cherry Shrimp", imageName: "shrimp", speedModifier: 0.5, baseScale: 0.7),
        FishItem(id: "fish_turtle", name: "Sea Turtle", imageName: "turtle", speedModifier: 0.7, baseScale: 0.9),
        FishItem(id: "fish_cuttlefish", name: "Cuttlefish", imageName: "cuttlefish", speedModifier: 0.8, baseScale: 0.8),
        FishItem(id: "fish_pleco", name: "Plecostomus", imageName: "pleco", speedModifier: 0.6, baseScale: 1.2),
        FishItem(id: "fish_pufferfish", name: "Pufferfish", imageName: "pufferfish", speedModifier: 0.6, baseScale: 0.7),
        FishItem(id: "fish_hermit_crab", name: "Hermit Crab", imageName: "hermit_crab", speedModifier: 0.4, baseScale: 0.8),
        FishItem(id: "fish_crab", name: "Crab", imageName: "crab", speedModifier: 0.5, baseScale: 0.8),
        FishItem(id: "fish_swordfish", name: "Swordfish", imageName: "swordfish", speedModifier: 1.8, baseScale: 1.8),
        FishItem(id: "fish_goby", name: "Neon Goby", imageName: "goby", speedModifier: 1.6, baseScale: 0.5),
        FishItem(id: "fish_seadragon", name: "Leafy Seadragon", imageName: "seadragon", speedModifier: 0.9, baseScale: 1.3),
        // Reef Hunters
        FishItem(id: "fish_lionfish", name: "Lionfish", imageName: "lionfish", speedModifier: 0.6, baseScale: 1.0),
        FishItem(id: "fish_moray", name: "Moray Eel", imageName: "moray", speedModifier: 0.9, baseScale: 0.7),
        // Ocean Giants
        FishItem(id: "fish_whale_shark", name: "Whale Shark", imageName: "whale_shark", speedModifier: 0.7, baseScale: 3.0),
        FishItem(id: "fish_blue_whale", name: "Blue Whale", imageName: "blue_whale", speedModifier: 0.5, baseScale: 3.5),
        // Jellyfish Expansion
        FishItem(id: "fish_jelly_moon", name: "Moon Jellyfish", imageName: "jelly_moon", speedModifier: 0.5, baseScale: 0.7),
        FishItem(id: "fish_jelly_box", name: "Box Jellyfish", imageName: "jelly_box", speedModifier: 0.8, baseScale: 1.0),
        FishItem(id: "fish_jelly_lionsmane", name: "Lion's Mane", imageName: "jelly_lionsmane", speedModifier: 0.4, baseScale: 1.5),
        FishItem(id: "fish_jelly_crystal", name: "Crystal Jelly", imageName: "jelly_crystal", speedModifier: 0.7, baseScale: 0.8),
    ]

    let allDecors: [DecorItem] = [
        DecorItem(id: "decor_castle",    name: "Stone Castle",        imageName: "castle",    baseScale: 2.5, bubbleEmissionRate: 0.01),
        DecorItem(id: "decor_diver",     name: "Vintage Diver",       imageName: "diver",     baseScale: 1.8),
        DecorItem(id: "decor_conch",     name: "Conch Shell",         imageName: "conch",     baseScale: 1.2,  substrateDepth: 15),
        DecorItem(id: "decor_chest",     name: "Treasure Chest",      imageName: "chest",     baseScale: 1.3,  substrateDepth: 12, bubbleEmissionRate: 0.01),
        DecorItem(id: "decor_wheel",     name: "Sunken Wheel",        imageName: "wheel",     baseScale: 1.5,  substrateDepth: 15),
        DecorItem(id: "decor_corals",    name: "Vibrant Coral",       imageName: "corals",    baseScale: 2.3),
        DecorItem(id: "decor_submarine", name: "Sunken Sub",          imageName: "submarine", baseScale: 3.0,  substrateDepth: 20, bubbleEmissionRate: 0.03),
        DecorItem(id: "decor_temple",    name: "Ancient Temple",      imageName: "temple",    baseScale: 3.0, bubbleEmissionRate: 0.01),
        DecorItem(id: "decor_anchor",    name: "Rusted Anchor",       imageName: "anchor",    baseScale: 1.6,  substrateDepth: 12),
        DecorItem(id: "decor_trident",   name: "Poseidon's Trident",  imageName: "trident",   baseScale: 2.6),
        // Achievement Rewards
        DecorItem(id: "decor_starfish",  name: "Sea Star",            imageName: "starfish",  baseScale: 1.0, substrateDepth: 0),
        DecorItem(id: "decor_shipwreck", name: "Sunken Shipwreck",    imageName: "shipwreck", baseScale: 3.5, substrateDepth: 15, bubbleEmissionRate: 0.05),
        DecorItem(id: "decor_pineapple", name: "Pineapple House",     imageName: "pineapple", baseScale: 1.8, substrateDepth: 10, bubbleEmissionRate: 0.02),
        // Shop Pack Decor
        DecorItem(id: "decor_anemone",   name: "Sea Anemone",         imageName: "anemone",   baseScale: 1.0),
        DecorItem(id: "decor_rocks",     name: "River Rocks",         imageName: "rocks",     baseScale: 1.4),
        DecorItem(id: "decor_log",       name: "Driftwood Log",       imageName: "log",       baseScale: 0.6),
        DecorItem(id: "decor_skull",     name: "Skull & Bones",       imageName: "skull",     baseScale: 1.1),
        DecorItem(id: "decor_iceberg",   name: "Iceberg",             imageName: "iceberg",   baseScale: 2.5),
        DecorItem(id: "decor_bubbler",   name: "Bubble Wand",         imageName: "bubbler",   baseScale: 1.0, bubbleEmissionRate: 0.05),
        DecorItem(id: "decor_cave",      name: "Rocky Cave",          imageName: "cave",      baseScale: 2.2, bubbleEmissionRate: 0.03),
        DecorItem(id: "decor_kelp",      name: "Kelp Forest",         imageName: "kelp",      baseScale: 2.5),
        DecorItem(id: "decor_jelly_neon", name: "Neon Jelly",         imageName: "jelly_neon", baseScale: 1.2),
    ]

    let allBundles: [ShopBundle] = [
        ShopBundle(id: "bundle_tropics", name: "Tropics Bundle", description: "Vibrant wonders from the coral reef.", itemIds: ["fish_clownfish", "fish_tang", "fish_yellow_tang", "fish_parrotfish", "decor_anemone", "decor_corals"], priceInSteps: 50_000),
        ShopBundle(id: "bundle_deepsea", name: "Deep Sea Wonders", description: "Mysterious creatures from the dark abyss.", itemIds: ["fish_angler", "fish_jellyfish", "fish_squid", "fish_eel", "decor_temple"], priceInSteps: 100_000),
        ShopBundle(id: "bundle_predator", name: "Predator Pack", description: "The ocean's most powerful hunters.", itemIds: ["fish_shark", "fish_orca", "fish_barracuda", "fish_hammerhead", "decor_submarine"], priceInSteps: 150_000),
        ShopBundle(id: "bundle_river", name: "River Wonders", description: "Graceful beauties from freshwater rivers.", itemIds: ["fish_goldfish", "fish_guppy", "fish_discus", "fish_catfish", "decor_log"], priceInSteps: 40_000),
        ShopBundle(id: "bundle_salmon", name: "Salmon Box", description: "Experience the legendary salmon migration.", itemIds: ["fish_salmon_king", "fish_salmon_sockeye", "fish_salmon_coho", "decor_rocks"], priceInSteps: 60_000),
    ]

    // Unlock state — goldfish is free by default
    @Published var unlockedItemIds: Set<String> = ["fish_goldfish"]

    // Equipped state
    @Published var equippedFishIds: [String] = []   // max 3
    @Published var equippedDecorIds: [String] = []  // max 3

    // Bundles the user has purchased with steps — preserved across resets
    @Published var purchasedBundleIds: Set<String> = []

    private init() {
        // Load equipped state
        if let savedFish = UserDefaults.standard.array(forKey: "equippedFishes") as? [String] {
            equippedFishIds = savedFish
        } else {
            equippedFishIds = ["fish_goldfish"]
        }
        if let savedDecor = UserDefaults.standard.array(forKey: "equippedDecorList") as? [String] {
            equippedDecorIds = savedDecor
        }

        // Load purchased bundles
        if let saved = UserDefaults.standard.array(forKey: "purchasedBundleIds") as? [String] {
            purchasedBundleIds = Set(saved)
        }

        // Load unlock state
        if let savedUnlocks = UserDefaults.standard.array(forKey: "unlockedItemIds") as? [String] {
            unlockedItemIds = Set(savedUnlocks)
        } else {
            // Migration: existing users who had everything unlocked keep their equipped items accessible.
            // Seed unlocked set with anything already equipped so nothing disappears on upgrade.
            var migrated: Set<String> = ["fish_goldfish"]
            migrated.formUnion(equippedFishIds)
            migrated.formUnion(equippedDecorIds)
            unlockedItemIds = migrated
            UserDefaults.standard.set(Array(migrated), forKey: "unlockedItemIds")
        }
    }

    // MARK: - Unlock

    func unlockItem(id: String) {
        guard !unlockedItemIds.contains(id) else { return }
        unlockedItemIds.insert(id)
        UserDefaults.standard.set(Array(unlockedItemIds), forKey: "unlockedItemIds")
    }

    func isUnlocked(_ id: String) -> Bool {
        unlockedItemIds.contains(id)
    }

    // MARK: - Bundle Logic

    func purchaseBundle(id: String) {
        guard let bundle = allBundles.first(where: { $0.id == id }) else { return }
        purchasedBundleIds.insert(id)
        UserDefaults.standard.set(Array(purchasedBundleIds), forKey: "purchasedBundleIds")
        for itemId in bundle.itemIds {
            unlockItem(id: itemId)
        }
    }

    // MARK: - Equip

    func toggleEquip(fishId: String) {
        guard isUnlocked(fishId) else { return }
        if equippedFishIds.contains(fishId) {
            equippedFishIds.removeAll { $0 == fishId }
        } else if equippedFishIds.count < 3 {
            equippedFishIds.append(fishId)
        }
        save()
    }

    func toggleEquipDecor(decorId: String) {
        guard isUnlocked(decorId) else { return }
        if equippedDecorIds.contains(decorId) {
            equippedDecorIds.removeAll { $0 == decorId }
        } else if equippedDecorIds.count < 3 {
            equippedDecorIds.append(decorId)
        }
        save()
    }

    private func save() {
        UserDefaults.standard.set(equippedFishIds,  forKey: "equippedFishes")
        UserDefaults.standard.set(equippedDecorIds, forKey: "equippedDecorList")
    }

    /// Equips the item if the appropriate slot has room. Returns true if it was equipped.
    @discardableResult
    func autoEquipIfPossible(id: String) -> Bool {
        if allFishes.contains(where: { $0.id == id }) {
            guard !equippedFishIds.contains(id), equippedFishIds.count < 3 else { return false }
            equippedFishIds.append(id)
            save()
            return true
        } else if allDecors.contains(where: { $0.id == id }) {
            guard !equippedDecorIds.contains(id), equippedDecorIds.count < 3 else { return false }
            equippedDecorIds.append(id)
            save()
            return true
        }
        return false
    }

    func getFishImage(for id: String) -> String? { allFishes.first { $0.id == id }?.imageName }
    func getDecorImage(for id: String) -> String? { allDecors.first { $0.id == id }?.imageName }
}
