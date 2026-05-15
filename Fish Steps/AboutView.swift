import SwiftUI

struct AboutView: View {
    private let sections: [AboutSection] = [
        AboutSection(
            icon: "figure.walk",
            iconColors: [.cyan, .mint],
            title: "Steps = Water",
            description: "Every step you take in the real world is converted into fresh water for your aquarium. Walk more, your tank fills. Stop, and it slowly drains."
        ),
        AboutSection(
            icon: "drop.fill",
            iconColors: [.orange, .red],
            title: "Don't Let It Drain",
            description: "Your tank has a steady leak. Miss your daily step goal and the water turns murky with algae, then dries up entirely. Every day matters."
        ),
        AboutSection(
            icon: "trophy.fill",
            iconColors: [.yellow, .orange],
            title: "Unlock New Fish",
            description: "Reach step milestones to unlock new companions — from tiny guppies to a great white shark. The more you walk, the richer your aquarium."
        )
    ]

    var body: some View {
        ZStack {
            Color(red: 0.04, green: 0.1, blue: 0.25)
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 56) {
                    // Header
                    VStack(spacing: 16) {
                        ZStack {
                            Circle()
                                .fill(LinearGradient(colors: [Color.blue.opacity(0.2), Color.cyan.opacity(0.15)], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 130, height: 130)
                            Image(systemName: "fish.fill")
                                .font(.system(size: 58))
                                .foregroundStyle(LinearGradient(colors: [.blue, .cyan], startPoint: .topLeading, endPoint: .bottomTrailing))
                        }

                        Text("Fish Steps")
                            .font(.system(size: 34, weight: .black, design: .rounded))
                            .foregroundColor(.white)

                        Text("Keep walking. Keep your fish alive.")
                            .font(.system(size: 16))
                            .foregroundColor(.white.opacity(0.55))
                    }
                    .padding(.top, 20)

                    // Sections
                    VStack(spacing: 52) {
                        ForEach(sections) { section in
                            sectionView(section)
                        }
                    }
                    .padding(.horizontal, 32)

                    // Privacy Policy
                    Link(destination: URL(string: "https://gist.github.com/heny12/65a7fdd11f410d60d30b409ecf92e29a")!) {
                        HStack(spacing: 6) {
                            Image(systemName: "hand.raised.fill")
                                .font(.system(size: 13))
                            Text("Privacy Policy")
                                .font(.system(size: 14, weight: .medium))
                        }
                        .foregroundColor(.white.opacity(0.35))
                    }
                    .padding(.top, 8)

                    Spacer().frame(height: 20)
                }
                .padding(.horizontal, 8)
            }
        }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarBackground(Color(red: 0.04, green: 0.1, blue: 0.25), for: .navigationBar)
    }

    private func sectionView(_ section: AboutSection) -> some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .fill(LinearGradient(
                        colors: section.iconColors.map { $0.opacity(0.15) },
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                    .frame(width: 110, height: 110)

                Image(systemName: section.icon)
                    .font(.system(size: 48))
                    .foregroundStyle(LinearGradient(
                        colors: section.iconColors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
            }

            VStack(spacing: 10) {
                Text(section.title)
                    .font(.system(size: 24, weight: .black, design: .rounded))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)

                Text(section.description)
                    .font(.system(size: 16))
                    .foregroundColor(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
            }
        }
    }
}

private struct AboutSection: Identifiable {
    let id = UUID()
    let icon: String
    let iconColors: [Color]
    let title: String
    let description: String
}
