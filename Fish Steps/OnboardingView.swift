import SwiftUI
import AppTrackingTransparency
import GoogleMobileAds

struct OnboardingView: View {
    @Binding var isPresented: Bool
    @EnvironmentObject private var healthManager: HealthManager
    @State private var currentPage = 0
    @State private var selectedFishId = "fish_goldfish"
    @State private var selectedGoal: Double = 10000

    // Permissions page state
    @State private var permissionsInitiated = false
    @State private var healthPermissionGranted = false
    @State private var notificationPermissionGranted = false
    @State private var motionPermissionGranted = false
    @State private var permissionFlowCompleted = false

    private let totalPages = 7
    private let goalOptions: [Double] = [5000, 7500, 10000, 12500, 15000]
    private let starterFish: [(id: String, name: String, imageName: String)] = [
        ("fish_goldfish", "Goldfish",  "goldfish"),
        ("fish_neon_tetra", "Neon Tetra", "neon_tetra"),
        ("fish_zebra_danio", "Zebrafish", "zebra_danio"),
    ]

    var body: some View {
        ZStack {
            AquariumView(
                onboardingPage: currentPage,
                onboardingSelectedFishId: selectedFishId,
                onboardingSelectedGoal: selectedGoal,
                onboardingMotionStart: motionPermissionGranted
            )
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.5), value: currentPage)

            VStack(spacing: 0) {
                TabView(selection: $currentPage) {
                    infoPage(
                        icon: "fish.fill", iconColors: [.blue, .cyan],
                        title: "Welcome to Fish Steps",
                        description: "Your steps keep your aquarium alive. Walk more, and your fish thrive. Stop moving, and the water drains away."
                    ).tag(0)

                    infoPage(
                        icon: "figure.walk", iconColors: [.cyan, .mint],
                        title: "Steps = Water",
                        description: "Every step you take fills your tank. Your aquarium has a steady leak — hit your daily step goal to keep the water level high and your fish happy."
                    ).tag(1)

                    infoPage(
                        icon: "drop.fill", iconColors: [.orange, .red],
                        title: "Don't Let It Drain",
                        description: "Miss your goals and the water turns murky with algae, then dries up entirely. If the tank empties, your fish die. Every day matters."
                    ).tag(2)

                    infoPage(
                        icon: "trophy.fill", iconColors: [.yellow, .orange],
                        title: "Unlock New Fish",
                        description: "Walk far enough and you'll unlock new fish companions — from tiny guppies to a great white shark. Set a goal, then beat it."
                    ).tag(3)

                    permissionsPage.tag(4)

                    fishSelectionPage.tag(5)

                    goalSelectionPage.tag(6)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(.easeInOut, value: currentPage)

                // Bottom controls
                VStack(spacing: 20) {
                    // Page dots
                    HStack(spacing: 8) {
                        ForEach(0..<totalPages, id: \.self) { i in
                            Circle()
                                .fill(i == currentPage ? Color.white : Color.white.opacity(0.3))
                                .frame(width: i == currentPage ? 10 : 7, height: i == currentPage ? 10 : 7)
                                .animation(.spring(response: 0.3), value: currentPage)
                        }
                    }

                    let nextBlocked = currentPage == 4 && !permissionFlowCompleted
                    Button(action: { if !nextBlocked { advance() } }) {
                        Text(currentPage == totalPages - 1 ? "Start Walking" : "Next")
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .foregroundColor(nextBlocked ? .black.opacity(0.35) : .black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(nextBlocked ? Color.white.opacity(0.5) : Color.white)
                            .clipShape(Capsule())
                            .shadow(color: .black.opacity(nextBlocked ? 0 : 0.2), radius: 8, y: 4)
                    }
                    .padding(.horizontal, 40)

                    Spacer().frame(height: 20)
                }
                .padding(.bottom, 50)
            }
        }
    }

    // MARK: - Standard Info Page

    private func infoPage(icon: String, iconColors: [Color], title: String, description: String) -> some View {
        VStack(spacing: 32) {
            Spacer()

            ZStack {
                Circle()
                    .fill(LinearGradient(colors: iconColors.map { $0.opacity(0.15) }, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 160, height: 160)

                Image(systemName: icon)
                    .font(.system(size: 72))
                    .foregroundStyle(LinearGradient(colors: iconColors, startPoint: .topLeading, endPoint: .bottomTrailing))
            }

            VStack(spacing: 16) {
                Text(title)
                    .font(.system(size: 30, weight: .black, design: .rounded))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 30)
                    .shadow(color: .black.opacity(0.5), radius: 4, x: 0, y: 2)

                Text(description)
                    .font(.system(size: 17))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
                    .lineSpacing(4)
                    .shadow(color: .black.opacity(0.5), radius: 4, x: 0, y: 2)
            }

            Spacer().frame(height: 24)
        }
    }

    // MARK: - Permissions Page

    private var permissionsPage: some View {
        GeometryReader { geometry in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {
                    Spacer(minLength: 0)



                    VStack(spacing: 12) {
                        Text("A couple of things")
                            .font(.system(size: 30, weight: .black, design: .rounded))
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)
                            .shadow(color: .black.opacity(0.5), radius: 4, x: 0, y: 2)

                        Text("Fish Steps needs a few permissions to work. Notifications are optional.")
                            .font(.system(size: 16))
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 36)
                            .lineSpacing(4)
                            .fixedSize(horizontal: false, vertical: true)
                            .shadow(color: .black.opacity(0.5), radius: 4, x: 0, y: 2)
                    }

                    VStack(spacing: 12) {
                        permissionRow(
                            icon: "figure.walk",
                            iconColor: .cyan,
                            title: "Step Tracking",
                            subtitle: "Reads your daily steps from Apple Health to fill the tank",
                            isGranted: healthPermissionGranted
                        )
                        permissionRow(
                            icon: "bell.fill",
                            iconColor: .orange,
                            title: "Notifications",
                            subtitle: "Optional — get daily reminders to hit your step goal",
                            isGranted: notificationPermissionGranted
                        )
                        permissionRow(
                            icon: "figure.walk.motion",
                            iconColor: .mint,
                            title: "Motion & Fitness",
                            subtitle: "Powers live step updates and the water tilt effect",
                            isGranted: motionPermissionGranted
                        )
                    }
                    .padding(.horizontal, 28)

                    let allRequired = healthPermissionGranted && motionPermissionGranted
                    Button(action: requestAllPermissions) {
                        HStack(spacing: 10) {
                            if allRequired {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 20))
                                Text("Permissions Granted")
                            } else {
                                Text("Continue")
                            }
                        }
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(allRequired ? .white : .black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(allRequired ? Color.green : (permissionsInitiated ? Color.white.opacity(0.5) : Color.white))
                        .clipShape(Capsule())
                        .shadow(color: .black.opacity(allRequired || permissionsInitiated ? 0 : 0.2), radius: 8, y: 4)
                    }
                    .disabled(permissionsInitiated)
                    .padding(.horizontal, 28)
                    .animation(.easeInOut(duration: 0.2), value: allRequired)

                    Spacer(minLength: 24)
                }
                .frame(minHeight: geometry.size.height)
            }
        }
    }

    private func requestAllPermissions() {
        withAnimation { permissionsInitiated = true }

        func requestHealth() {
            if !healthPermissionGranted {
                healthManager.requestAuthorization { success in
                    DispatchQueue.main.async {
                        withAnimation { healthPermissionGranted = success }
                        if success { AnalyticsManager.permissionGranted(type: "health") }
                        requestNotifications()
                    }
                }
            } else {
                requestNotifications()
            }
        }

        func requestNotifications() {
            if !notificationPermissionGranted {
                NotificationManager.shared.requestAuthorization { granted in
                    DispatchQueue.main.async {
                        withAnimation { notificationPermissionGranted = granted }
                        if granted { AnalyticsManager.permissionGranted(type: "notifications") }
                        requestMotion()
                    }
                }
            } else {
                requestMotion()
            }
        }

        func requestMotion() {
            if !motionPermissionGranted {
                healthManager.requestMotionAuthorization { granted in
                    DispatchQueue.main.async {
                        withAnimation { motionPermissionGranted = granted }
                        if granted { AnalyticsManager.permissionGranted(type: "motion") }
                        finishRequests()
                    }
                }
            } else {
                finishRequests()
            }
        }

        func finishRequests() {
            DispatchQueue.main.async {
                withAnimation { 
                    permissionsInitiated = false 
                    permissionFlowCompleted = true
                }
            }
        }

        requestHealth()
    }

    private func permissionRow(icon: String, iconColor: Color, title: String, subtitle: String, isGranted: Bool) -> some View {
        HStack(alignment: .center, spacing: 16) {
            ZStack {
                Circle()
                    .fill(iconColor.opacity(0.18))
                    .frame(width: 48, height: 48)
                Image(systemName: icon)
                    .font(.system(size: 22))
                    .foregroundColor(iconColor)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if isGranted {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 26))
                    .foregroundColor(.green)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(isGranted ? Color.green.opacity(0.5) : Color.white.opacity(0.12), lineWidth: 1.5))
        .animation(.spring(response: 0.3), value: isGranted)
    }

    // MARK: - Fish Selection Page

    private var fishSelectionPage: some View {
        VStack(spacing: 28) {
            Spacer(minLength: 0)

            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Color.blue.opacity(0.15), Color.cyan.opacity(0.15)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 120, height: 120)
                Image(systemName: "fish.fill")
                    .font(.system(size: 54))
                    .foregroundStyle(LinearGradient(colors: [.blue, .cyan], startPoint: .topLeading, endPoint: .bottomTrailing))
            }

            VStack(spacing: 10) {
                Text("Choose Your Fish")
                    .font(.system(size: 30, weight: .black, design: .rounded))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.5), radius: 4, x: 0, y: 2)

                Text("Pick your first companion. You'll unlock more as you walk.")
                    .font(.system(size: 16))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
                    .shadow(color: .black.opacity(0.5), radius: 4, x: 0, y: 2)
            }

            HStack(spacing: 20) {
                ForEach(starterFish, id: \.id) { fish in
                    let isSelected = selectedFishId == fish.id
                    Button(action: { Haptics.itemSelect(); withAnimation(.spring(response: 0.3)) { selectedFishId = fish.id }; AnalyticsManager.onboardingFishSelected(fishId: fish.id) }) {
                        VStack(spacing: 10) {
                            Image(fish.imageName)
                                .resizable()
                                .scaledToFit()
                                .frame(height: 70)
                                .padding(16)

                            Text(fish.name)
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundColor(isSelected ? .white : .white.opacity(0.6))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 18)
                                .fill(isSelected ? Color.white.opacity(0.18) : Color.white.opacity(0.07))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 18)
                                .stroke(isSelected ? Color.cyan : Color.clear, lineWidth: 2)
                        )
                        .scaleEffect(isSelected ? 1.04 : 1.0)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
            .padding(.horizontal, 40)

            Spacer().frame(height: 24)
        }
    }

    // MARK: - Goal Selection Page

    private var goalSelectionPage: some View {
        VStack(spacing: 28) {
            Spacer(minLength: 0)

            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Color.mint.opacity(0.15), Color.green.opacity(0.12)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 120, height: 120)
                Image(systemName: "target")
                    .font(.system(size: 54))
                    .foregroundStyle(LinearGradient(colors: [.mint, .green], startPoint: .topLeading, endPoint: .bottomTrailing))
            }

            VStack(spacing: 10) {
                Text("Set Your Daily Goal")
                    .font(.system(size: 30, weight: .black, design: .rounded))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.5), radius: 4, x: 0, y: 2)

                Text("How many steps will you aim for each day? You can always change this later.")
                    .font(.system(size: 16))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
                    .shadow(color: .black.opacity(0.5), radius: 4, x: 0, y: 2)
            }

            VStack(spacing: 10) {
                ForEach(goalOptions, id: \.self) { goal in
                    let isSelected = selectedGoal == goal
                    Button(action: { withAnimation(.spring(response: 0.3)) { selectedGoal = goal }; AnalyticsManager.onboardingGoalSet() }) {
                        HStack {
                            Text(Int(goal).formatted())
                                .font(.system(size: 18, weight: .bold, design: .rounded))
                                .foregroundColor(isSelected ? .black : .white)
                            Text("steps")
                                .font(.system(size: 15))
                                .foregroundColor(isSelected ? .black.opacity(0.6) : .white.opacity(0.5))
                            Spacer()
                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(.black.opacity(0.6))
                            }
                        }
                        .padding(.horizontal, 24)
                        .padding(.vertical, 14)
                        .background(
                            Capsule().fill(isSelected ? Color.white : Color.white.opacity(0.1))
                        )
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
            .padding(.horizontal, 40)

            Spacer().frame(height: 24)
        }
    }

    // MARK: - Navigation

    private func advance() {
        if currentPage < totalPages - 1 {
            Haptics.menuToggle()
            withAnimation { currentPage += 1 }
            AnalyticsManager.onboardingPageViewed(currentPage)
        } else {
            Haptics.confirmAction()
            AnalyticsManager.onboardingCompleted()
            applyOnboardingSelections()
            isPresented = false

            // Onboarding completely finished, safe to present the App Tracking Transparency system prompt
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                ATTrackingManager.requestTrackingAuthorization { _ in
                    MobileAds.shared.start(completionHandler: nil)
                }
            }
        }
    }

    private func applyOnboardingSelections() {
        // Set inventory to exactly the chosen starter fish, overriding any migration seed
        InventoryManager.shared.unlockedItemIds = [selectedFishId]
        UserDefaults.standard.set([selectedFishId], forKey: "unlockedItemIds")

        // Equip only the selected fish
        InventoryManager.shared.equippedFishIds = [selectedFishId]
        UserDefaults.standard.set([selectedFishId], forKey: "equippedFishes")

        // Apply the chosen step goal
        healthManager.changeGoal(newGoal: selectedGoal)
    }
}
