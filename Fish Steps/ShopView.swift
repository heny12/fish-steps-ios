import SwiftUI

struct AquariumPack: Identifiable {
    let id: String
    let name: String
    let emoji: String
    let description: String
    let itemIds: [String]   // exactly 3 item IDs
    let price: String
    let accentColor: Color
    let secondaryColor: Color
    let buttonTextColor: Color

    // NOTE: All packs contain only shop-exclusive items — no overlap with achievement prizes.
    static let all: [AquariumPack] = [
        // ─── Tropics ───────────────────────────────────────────
        AquariumPack(
            id: "pack_tropics",
            name: "Tropics Bundle",
            emoji: "🌺",
            description: "Sun's out, fins out! 🌞 Bring the reef vibes home with a dazzling Yellow Tang, a kaleidoscopic Parrotfish, and a waving Sea Anemone.",
            itemIds: ["fish_yellow_tang", "fish_parrotfish", "decor_anemone"],
            price: "$0.99",
            accentColor: Color(red: 0.0, green: 0.8, blue: 0.75),
            secondaryColor: Color(red: 0.0, green: 0.35, blue: 0.45),
            buttonTextColor: .black
        ),
        // ─── Deep Sea ──────────────────────────────────────────
        AquariumPack(
            id: "pack_deepsea",
            name: "Deep Sea Wonders",
            emoji: "🦑",
            description: "Where the light doesn't reach and the creatures get weird. 🌑 A titanic Squid, a jaw-dropping Gulper Eel, and rocks older than time.",
            itemIds: ["fish_squid", "fish_eel", "decor_rocks"],
            price: "$0.99",
            accentColor: Color(red: 0.45, green: 0.1, blue: 0.85),
            secondaryColor: Color(red: 0.15, green: 0.0, blue: 0.4),
            buttonTextColor: .white
        ),
        // ─── Predator ──────────────────────────────────────────
        AquariumPack(
            id: "pack_predator",
            name: "Predator Pack",
            emoji: "🦈",
            description: "Top of the food chain. 💀 The razor-toothed Barracuda, the bone-headed Hammerhead, and a skull to remind everyone who's boss.",
            itemIds: ["fish_barracuda", "fish_hammerhead", "decor_skull"],
            price: "$0.99",
            accentColor: Color(red: 0.85, green: 0.1, blue: 0.1),
            secondaryColor: Color(red: 0.4, green: 0.0, blue: 0.0),
            buttonTextColor: .white
        ),
        // ─── River ─────────────────────────────────────────────
        AquariumPack(
            id: "pack_river",
            name: "River Wonders",
            emoji: "🌿",
            description: "Slow down and enjoy the current. 🌊 A jewel-like Discus, a whiskered Catfish hanging out on the riverbed, and the coziest piece of driftwood you've ever seen.",
            itemIds: ["fish_discus", "fish_catfish", "decor_log"],
            price: "$0.99",
            accentColor: Color(red: 0.2, green: 0.7, blue: 0.35),
            secondaryColor: Color(red: 0.05, green: 0.3, blue: 0.1),
            buttonTextColor: .white
        ),
        // ─── Salmon ────────────────────────────────────────────
        AquariumPack(
            id: "pack_salmon",
            name: "Salmon Box",
            emoji: "🎣",
            description: "They swim upstream so you don't have to. 🐟 Three legendary salmon — King, Sockeye, and Coho — fresh from the greatest migration on Earth.",
            itemIds: ["fish_salmon_king", "fish_salmon_sockeye", "fish_salmon_coho"],
            price: "$0.99",
            accentColor: Color(red: 0.95, green: 0.45, blue: 0.1),
            secondaryColor: Color(red: 0.5, green: 0.15, blue: 0.0),
            buttonTextColor: .white
        ),
        // ─── Arctic ────────────────────────────────────────────
        AquariumPack(
            id: "pack_arctic",
            name: "Arctic Wonders",
            emoji: "🧊",
            description: "Brrr-illiant! 🥶 A chubby Beluga that smiles back, a vibrant Arctic Char fresh from glacial waters, and an iceberg that's 90% mystery.",
            itemIds: ["fish_beluga", "fish_arctic_char", "decor_iceberg"],
            price: "$0.99",
            accentColor: Color(red: 0.5, green: 0.82, blue: 1.0),
            secondaryColor: Color(red: 0.1, green: 0.3, blue: 0.6),
            buttonTextColor: .black
        ),
        // ─── Aquarium Favorites ────────────────────────────────
        AquariumPack(
            id: "pack_favorites",
            name: "Aquarium Favorites",
            emoji: "🐡",
            description: "The classics never get old. ✨ A dramatic Betta who thinks they're the main character, a graceful Angelfish, and a Bubble Wand for that satisfying fizz.",
            itemIds: ["fish_betta", "fish_angelfish", "decor_bubbler"],
            price: "$0.99",
            accentColor: Color(red: 0.95, green: 0.3, blue: 0.7),
            secondaryColor: Color(red: 0.5, green: 0.05, blue: 0.3),
            buttonTextColor: .white
        ),
        // ─── Reef Hunters ──────────────────────────────────────
        AquariumPack(
            id: "pack_reef_hunters",
            name: "Reef Hunters",
            emoji: "🦁",
            description: "Beautiful but deadly. ⚠️ A Lionfish that looks like a firework wearing spikes, a Moray Eel that never fully comes out of its cave, and a suspiciously dark Rocky Cave.",
            itemIds: ["fish_lionfish", "fish_moray", "decor_cave"],
            price: "$0.99",
            accentColor: Color(red: 0.95, green: 0.6, blue: 0.0),
            secondaryColor: Color(red: 0.5, green: 0.22, blue: 0.0),
            buttonTextColor: .white
        ),
        // ─── Ocean Giants ──────────────────────────────────────
        AquariumPack(
            id: "pack_giants",
            name: "Ocean Giants",
            emoji: "🐋",
            description: "Go BIG or go home. 🌊 A Whale Shark the size of a bus, the actual largest animal on Earth (Blue Whale), and a swaying Kelp Forest to make them feel at home.",
            itemIds: ["fish_whale_shark", "fish_blue_whale", "decor_kelp"],
            price: "$0.99",
            accentColor: Color(red: 0.1, green: 0.5, blue: 0.9),
            secondaryColor: Color(red: 0.02, green: 0.12, blue: 0.45),
            buttonTextColor: .white
        ),
        // ─── Jellyfish Jungle ──────────────────────────────────
        AquariumPack(
            id: "pack_jellyfish",
            name: "Jellyfish Jungle",
            emoji: "🎐",
            description: "Glow in the dark with the majestic Lion's Mane, the transparent Crystal Jelly, and a pulsing Neon Jelly decor item.",
            itemIds: ["fish_jelly_lionsmane", "fish_jelly_crystal", "decor_jelly_neon"],
            price: "$0.99",
            accentColor: Color(red: 1.0, green: 0.2, blue: 0.8),
            secondaryColor: Color(red: 0.3, green: 0.0, blue: 0.4),
            buttonTextColor: .white
        ),
    ]
}

struct ShopView: View {
    @ObservedObject var inventoryManager: InventoryManager
    @ObservedObject private var purchaseManager = PurchaseManager.shared

    @State private var restoreAlertTitle = ""
    @State private var restoreAlertMessage = ""
    @State private var showRestoreAlert = false

    private let navy = Color(red: 0.04, green: 0.1, blue: 0.25)

    var body: some View {
        ZStack {
            navy.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 14) {
                    ForEach(AquariumPack.all) { pack in
                        PackCard(pack: pack, inventoryManager: inventoryManager)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)

                VStack(spacing: 20) {
                    Button {
                        Task {
                            let restored = await purchaseManager.restorePurchases()
                            if let error = purchaseManager.purchaseError {
                                restoreAlertTitle = "Restore Failed"
                                restoreAlertMessage = error
                            } else if restored > 0 {
                                restoreAlertTitle = "Purchases Restored"
                                restoreAlertMessage = "\(restored) pack\(restored == 1 ? "" : "s") restored successfully."
                            } else {
                                restoreAlertTitle = "Nothing to Restore"
                                restoreAlertMessage = "No previous purchases were found for this Apple ID."
                            }
                            showRestoreAlert = true
                        }
                    } label: {
                        Text("Restore Purchases")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.white.opacity(0.4))
                    }
                    .disabled(purchaseManager.isLoading)

                    Link("Terms of Use", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundColor(.white.opacity(0.3))
                        .underline()
                }
                .padding(.vertical, 24)
                .padding(.bottom, 30)
            }
        }
        .navigationTitle("Shop")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarBackground(navy, for: .navigationBar)
        .onAppear { AnalyticsManager.screenViewed("Shop") }
        .alert(restoreAlertTitle, isPresented: $showRestoreAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(restoreAlertMessage)
        }
    }
}

// MARK: - Pack Card

private struct PackCard: View {
    let pack: AquariumPack
    @ObservedObject var inventoryManager: InventoryManager
    @ObservedObject private var purchaseManager = PurchaseManager.shared

    private var isOwned: Bool {
        pack.itemIds.allSatisfy { inventoryManager.isUnlocked($0) }
    }

    private func imageName(for itemId: String) -> String? {
        if let fish = inventoryManager.allFishes.first(where: { $0.id == itemId }) { return fish.imageName }
        if let decor = inventoryManager.allDecors.first(where: { $0.id == itemId }) { return decor.imageName }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {

            // Emoji + price
            HStack(alignment: .top) {
                Text(pack.emoji)
                    .font(.system(size: 30))
                Spacer()
                Text(pack.price)
                    .font(.system(size: 13, weight: .black, design: .rounded))
                    .foregroundColor(pack.accentColor)
            }

            // 3 item thumbnails
            HStack(spacing: 6) {
                ForEach(pack.itemIds, id: \.self) { itemId in
                    if let name = imageName(for: itemId) {
                        Image(name)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 52, height: 52)
                    } else {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.white.opacity(0.07))
                            .frame(width: 52, height: 52)
                            .overlay(
                                Image(systemName: "photo")
                                    .font(.system(size: 14))
                                    .foregroundColor(.white.opacity(0.2))
                            )
                    }
                }
            }

            // Name + description
            VStack(alignment: .leading, spacing: 4) {
                Text(pack.name)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                Text(pack.description)
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(3)
            }

            Spacer(minLength: 0)

            // Buy / Owned
            if isOwned {
                Label("Owned", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.green)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Color.green.opacity(0.15)))
            } else {
                Button {
                    Task {
                        let success = await purchaseManager.purchasePack(packId: pack.id)
                        if success { Haptics.confirmAction() }
                    }
                } label: {
                    Group {
                        if purchaseManager.isLoading {
                            ProgressView()
                                .tint(pack.buttonTextColor)
                        } else {
                            Text("Get Pack")
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundColor(pack.buttonTextColor)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(
                        Capsule().fill(
                            LinearGradient(
                                colors: [pack.accentColor, pack.secondaryColor],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                    )
                }
                .buttonStyle(PlainButtonStyle())
                .disabled(purchaseManager.isLoading)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(
                    LinearGradient(
                        colors: [pack.secondaryColor.opacity(0.35), Color.white.opacity(0.04)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(pack.accentColor.opacity(isOwned ? 0.15 : 0.35), lineWidth: 1.2)
        )
    }
}
