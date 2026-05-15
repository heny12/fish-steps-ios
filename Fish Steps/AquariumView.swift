import SwiftUI

// Reference type so Canvas can update food position at 60fps without triggering SwiftUI redraws
final class FoodState {
    var position: CGPoint? = nil
}

struct AquariumView: View {
    @EnvironmentObject private var healthManager: HealthManager
    @StateObject private var motionManager = MotionManager()
    @State private var waterSim = WaterSimulation(count: 60, baseHeight: 300)
    @State private var showSettings = false
    @AppStorage("notificationsEnabled") private var notificationsEnabled = true
    @ObservedObject private var awardsManager = AwardsManager.shared
    @ObservedObject private var inventoryManager = InventoryManager.shared
    @ObservedObject private var adManager = AdManager.shared
    @ObservedObject private var purchaseManager = PurchaseManager.shared
    @State private var fishSims: [FishSimulation] = []
    @State private var showAdRefillPrompt = false
    @State private var showStepHistory = false
    @State private var celebrationAward: Award? = nil
    @Environment(\.scenePhase) private var scenePhase
    @State private var food = FoodState()
    @State private var shakeOffset: CGFloat = 0
    
    // Onboarding Overrides (optional)
    var onboardingPage: Int? = nil
    var onboardingSelectedFishId: String? = nil
    var onboardingSelectedGoal: Double? = nil
    var onboardingMotionStart: Bool = false
    
    // Internal state for onboarding animations
    @State private var hasDroppedFish = false
    @State private var lastOnboardingPage: Int? = nil
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if geometry.size.width > 0 && geometry.size.height > 0 {
                    ZStack {
                        // --- 1. Main Aquarium Layer (Blurred when settings open) ---
                        aquariumLayer(size: geometry.size)
                            .scaleEffect(x: 1.02, anchor: .center)
                            .blur(radius: showSettings ? 8 : 0)
                            .offset(x: shakeOffset)
                        
                        // --- 2. HUD & Overlays ---
                        if onboardingPage == nil {
                            #if DEBUG
                            if !healthManager.debugHideHUD { hudLayer }
                            #else
                            hudLayer
                            #endif
                        }
                        
                        bottomOverlayLayer
                        
                        // --- 3. Floating Settings (Unblurred) ---
                        if showSettings {
                            SettingsOverlayView(
                                healthManager: healthManager,
                                awardsManager: awardsManager,
                                inventoryManager: inventoryManager,
                                notificationsEnabled: $notificationsEnabled,
                                showSettings: $showSettings
                            )
                            .transition(.opacity.combined(with: .scale(0.95)))
                            .zIndex(100)
                        }

                        // --- 4. Achievement Celebration ---
                        if let award = celebrationAward {
                            CelebrationView(award: award, inventoryManager: inventoryManager) {
                                awardsManager.clearPendingCelebration(id: award.id)
                                withAnimation { celebrationAward = nil }
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                                    checkForPendingCelebrations()
                                }
                            }
                            .transition(.opacity.combined(with: .scale(0.95)))
                            .zIndex(200)
                        }
                    }
                    .animation(.spring(response: 0.4, dampingFraction: 0.8), value: showSettings)
                    .animation(.spring(response: 0.5, dampingFraction: 0.85), value: celebrationAward?.id)
                } else {
                    Color.black
                }
            }
        }
        .ignoresSafeArea()
        .background(onboardingPage == nil ? Color(red: 0.85, green: 0.9, blue: 0.95) : Color.clear)
        .onAppear {
            syncFishes()
            checkForPendingCelebrations()
            if onboardingPage == nil { motionManager.start() }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active { checkForPendingCelebrations() }
        }
        .onChange(of: inventoryManager.equippedFishIds) { _ in
            if onboardingPage == nil { syncFishes() }
        }
        .onChange(of: healthManager.isDead) { dead in
            if dead {
                Haptics.gameOver()
                AnalyticsManager.tankDied()
            }
        }
        .onChange(of: onboardingPage) { newPage in
            handlePageChange(newPage)
        }
        .onChange(of: onboardingMotionStart) { started in
            if started { motionManager.start() }
        }
        .onChange(of: onboardingSelectedFishId) { newFishId in
            handleFishSelection(newFishId)
        }
        .sheet(isPresented: $showAdRefillPrompt) {
            AdRefillView(adManager: adManager, healthManager: healthManager)
                .presentationDetents([.medium])
        }
        .sheet(isPresented: $showStepHistory) {
            NavigationStack { StepProgressView(healthManager: healthManager) }
        }
    }
    
    // MARK: - Sub-Views for Compiler Performance
    
    private func aquariumLayer(size: CGSize) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
            Canvas { context, drawingSize in
                let currentHour: Double = {
                    #if DEBUG
                    if healthManager.debugModeEnabled { return healthManager.debugHourOverride }
                    #endif
                    let calendar = Calendar.current
                    let components = calendar.dateComponents([.hour, .minute], from: Date())
                    return Double(components.hour ?? 0) + (Double(components.minute ?? 0) / 60.0)
                }()
                
                let lighting = getLighting(for: currentHour)
                
                for fishSim in fishSims { fishSim.isDead = healthManager.isDead }
                
                let fill: Double = {
                    if let page = onboardingPage {
                        // Page 0: fill to 100% (slowly, from empty)
                        // Page 1: step down 80% (Steps=Water)
                        // Page 2: step down 55% (Don't Let It Drain)
                        // Page 3+: refill to 100% and hold
                        switch page {
                        case 0: return 1.0
                        case 1: return 0.80
                        case 2: return 0.55
                        default: return 1.0
                        }
                    }
                    return healthManager.fillPercentage
                }()

                let isLeaking: Bool = {
                    if onboardingPage != nil { return false }
                    return true
                }()

                let slowFill: Bool = {
                    if let page = onboardingPage { return page == 0 }
                    return false
                }()

                waterSim.update(gravityX: motionManager.gravityX, gravityY: motionManager.gravityY, width: drawingSize.width, height: drawingSize.height, fillPercentage: fill, isLeaking: isLeaking, slowFill: slowFill)

                for (index, decorId) in inventoryManager.equippedDecorIds.enumerated() {
                    if let decor = inventoryManager.allDecors.first(where: { $0.id == decorId }),
                       decor.bubbleEmissionRate > 0 {
                        let slotX: Double = index == 0 ? drawingSize.width * 0.2 : index == 1 ? drawingSize.width * 0.5 : drawingSize.width * 0.8
                        waterSim.spawnDecorBubble(at: slotX, rate: decor.bubbleEmissionRate)
                    }
                }

                let getWaterHeight: (CGFloat) -> CGFloat = { x in
                    let normalizedX = max(0, min(1, x / drawingSize.width))
                    let floatIndex = normalizedX * CGFloat(waterSim.columns.count - 1)
                    let index = Int(floatIndex)
                    let remainder = floatIndex - CGFloat(index)
                    if index >= waterSim.columns.count - 1 { return CGFloat(waterSim.columns.last!.height) }
                    let h1 = CGFloat(waterSim.columns[index].height); let h2 = CGFloat(waterSim.columns[index + 1].height)
                    return h1 + (h2 - h1) * remainder
                }
                
                // Food sinks slowly through the water column
                if let foodPos = food.position {
                    let sunkY = foodPos.y + 0.4  // ~24px/sec at 60fps
                    let substrate = drawingSize.height - 55  // rest just above the gravel
                    food.position = CGPoint(x: foodPos.x, y: min(sunkY, substrate))
                }

                for fishSim in fishSims { fishSim.update(bounds: CGRect(origin: .zero, size: drawingSize), waterLevelFromBottom: getWaterHeight, gravityX: motionManager.gravityX, foodPosition: food.position) }

                // Eating detection — fish can eat when within 55pt (food floats ~40pt above fish bounds)
                if let foodPos = food.position {
                    for fishSim in fishSims where !fishSim.isDead {
                        if fishSim.position.distance(to: foodPos) < 55 {
                            food.position = nil
                            Haptics.fishEat()
                            break
                        }
                    }
                }
                
                context.fill(Path(CGRect(origin: .zero, size: drawingSize)), with: .color(lighting.background))
                
                let time = timeline.date.timeIntervalSinceReferenceDate
                let algaeMix = fill < 0.75 ? (0.75 - fill) * (1.33) : 0.0
                
                let backCol = multiplyColors(lighting.backWater, algaeMix: algaeMix).opacity(0.4)
                let frontCol = multiplyColors(lighting.frontWater, algaeMix: algaeMix).opacity(0.6)
                
                drawWaterWave(in: context, size: drawingSize, columns: waterSim.columns, color: backCol, time: time, phaseShift: 0)
                drawAirBubbles(in: &context, size: drawingSize, bubbles: waterSim.bubbles, foreground: false)
                
                // Caustic light rays — intensity driven by time-of-day and water clarity
                let dayIntensity: Double = {
                    if currentHour < 7.0 { return 0.0 }
                    else if currentHour < 7.5 { return (currentHour - 7.0) / 0.5 }
                    else if currentHour < 20.5 { return 1.0 }
                    else if currentHour < 21.0 { return 1.0 - (currentHour - 20.5) / 0.5 }
                    else { return 0.0 }
                }()
                let causticIntensity = dayIntensity * (1.0 - algaeMix * 0.8)
                drawCausticLightRays(in: &context, size: drawingSize, columns: waterSim.columns, time: time, intensity: causticIntensity)
                drawFloatingMotes(in: &context, size: drawingSize, motes: waterSim.motes, foreground: false)
                
                // Draw background fish (normal, jelly, eel) - respect onboardingPage
                let visibleFishSims = (onboardingPage != nil && onboardingPage! < 3) ? [] : fishSims
                for fishSim in visibleFishSims where fishSim.behavior != .crawler { 
                    if let fishSymbol = context.resolveSymbol(id: "fish_\(fishSim.id)") { 
                        drawFish(in: context, fishSymbol: fishSymbol, time: time, fishSim: fishSim) 
                    } 
                }

                drawAirBubbles(in: &context, size: drawingSize, bubbles: waterSim.bubbles, foreground: true)
                drawFloatingMotes(in: &context, size: drawingSize, motes: waterSim.motes, foreground: true)
                drawSubstrate(in: &context, size: drawingSize)
                
                for (index, decorId) in inventoryManager.equippedDecorIds.enumerated() {
                    if let symbol = context.resolveSymbol(id: "decor_\(decorId)") {
                        let decorModel = inventoryManager.allDecors.first(where: { $0.id == decorId })
                        let baseScale = decorModel?.baseScale ?? 1.0
                        let slotX: CGFloat = index == 0 ? drawingSize.width * 0.2 : index == 1 ? drawingSize.width * 0.5 : drawingSize.width * 0.8
                        // Preserve natural image aspect ratio
                        let naturalSize = symbol.size
                        let aspect = (naturalSize.height > 0 && naturalSize.width > 0) ? naturalSize.width / naturalSize.height : 1.0
                        // Clamp both height and width so wide items don't overflow their slot
                        let maxH: CGFloat = min(drawingSize.width * 0.30, 130)
                        let maxW: CGFloat = drawingSize.width * 0.38
                        let rawH: CGFloat = 90 * CGFloat(baseScale)
                        let rawW: CGFloat = rawH * aspect
                        let clampScale = min(1.0, maxH / rawH, maxW / rawW)
                        let h = rawH * clampScale
                        let w = rawW * clampScale
                        // Overlap into substrate; substrateDepth sinks the item further down
                        let yBottom = drawingSize.height - 30 + CGFloat(decorModel?.substrateDepth ?? 0)
                        context.drawLayer { ctx in
                            ctx.translateBy(x: slotX, y: yBottom)
                            ctx.draw(symbol, in: CGRect(x: -w / 2, y: -h, width: w, height: h))
                        }
                    }
                }
                
                // Draw crawler fish in front of substrate and decor
                for fishSim in visibleFishSims where fishSim.behavior == .crawler { 
                    if let fishSymbol = context.resolveSymbol(id: "fish_\(fishSim.id)") { 
                        drawFish(in: context, fishSymbol: fishSymbol, time: time, fishSim: fishSim) 
                    } 
                }
                
                let buoyGoal = (onboardingPage != nil) ? (onboardingSelectedGoal ?? healthManager.currentStepGoal) : healthManager.currentStepGoal
                let buoySteps: Double = {
                    #if DEBUG
                    if healthManager.debugStepOverrideEnabled { return healthManager.debugStepOverride }
                    #endif
                    return healthManager.todaySteps
                }()
                drawFloatingBuoy(in: &context, size: drawingSize, columns: waterSim.columns, todaySteps: buoySteps, stepGoal: buoyGoal, time: timeline.date.timeIntervalSinceReferenceDate, gravityX: motionManager.gravityX, gravityY: motionManager.gravityY)
                drawWaterWave(in: context, size: drawingSize, columns: waterSim.columns, color: frontCol, time: time, phaseShift: .pi * 0.5)
                // Draw fish food pellet floating at the surface
                if let foodPos = food.position {
                    let pelletRect = CGRect(x: foodPos.x - 5, y: foodPos.y - 5, width: 10, height: 10)
                    context.fill(Path(ellipseIn: pelletRect), with: .color(Color(red: 0.55, green: 0.32, blue: 0.08)))
                    context.stroke(Path(ellipseIn: pelletRect), with: .color(Color(red: 0.82, green: 0.55, blue: 0.22).opacity(0.9)), lineWidth: 1.5)
                }

                if let page = onboardingPage {
                    if page == 1 || page == 2 { drawGlassCracks(in: &context, size: drawingSize) }
                } else {
                    drawGlassCracks(in: &context, size: drawingSize)
                }
                drawSplashParticles(in: &context, size: drawingSize, particles: waterSim.particles)
                
                let surfaceGrad = Gradient(colors: [lighting.surfaceLight.opacity(0.3), .clear])
                context.fill(Path(CGRect(origin: .zero, size: drawingSize)), with: .linearGradient(surfaceGrad, startPoint: .zero, endPoint: CGPoint(x: 0, y: drawingSize.height * 0.4)))
                
                drawGlassReflection(in: &context, size: drawingSize)
            } symbols: {
                let fishIdsToResolve: Set<String> = {
                    var ids = Set(inventoryManager.equippedFishIds)
                    if let onboardingId = onboardingSelectedFishId { ids.insert(onboardingId) }
                    return ids
                }()
                
                ForEach(Array(fishIdsToResolve), id: \.self) { id in
                    if let imageName = inventoryManager.getFishImage(for: id) {
                        Image(imageName).renderingMode(.original).resizable().scaledToFit().tag("fish_\(id)")
                    }
                }
                ForEach(inventoryManager.equippedDecorIds, id: \.self) { id in
                    if let imageName = inventoryManager.getDecorImage(for: id) {
                        Image(imageName).resizable().scaledToFit().tag("decor_\(id)")
                    }
                }
            }
            .gesture(
                // minimumDistance: 0 captures taps; onEnded fires once and we guard on travel distance
                DragGesture(minimumDistance: 0)
                    .onEnded { value in
                        let travel = hypot(value.translation.width, value.translation.height)
                        guard travel < 10 else { return }  // ignore drags, only act on taps
                        handleTap(at: value.location, size: size)
                    }
            )
        }
    }
    
    private var hudLayer: some View {
        VStack {
            HStack(spacing: 10) {
                // Settings
                Button(action: { Haptics.menuToggle(); withAnimation { showSettings = true }; AnalyticsManager.screenViewed("Settings") }) {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 54, height: 54)
                        .background(Color.black.opacity(0.45))
                        .clipShape(Circle())
                }

                // Streak badge — always visible, taps into step history
                Button(action: { showStepHistory = true; AnalyticsManager.screenViewed("StepHistory") }) {
                    VStack(spacing: 0) {
                        Text("🔥")
                            .font(.system(size: 14))
                        Text("\(healthManager.currentStreak)")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                    }
                    .foregroundColor(.white)
                    .frame(width: 54, height: 54)
                    .background(Color.black.opacity(0.45))
                    .clipShape(Circle())
                }
                .animation(.spring(), value: healthManager.currentStreak)

                // Ad refill — only shown when tank is below 50%
                if healthManager.fillPercentage < 0.5 && !healthManager.isDead {
                    Button(action: { Haptics.menuToggle(); showAdRefillPrompt = true; AnalyticsManager.screenViewed("AdRefill") }) {
                        Image(systemName: "drop.fill")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(.cyan)
                            .frame(width: 54, height: 54)
                            .background(Color.black.opacity(0.45))
                            .clipShape(Circle())
                    }
                    .transition(.scale.combined(with: .opacity))
                }

                Spacer()
            }
            .padding(.top, 60)
            .padding(.horizontal, 20)

            Spacer()
        }
    }
    
    private var bottomOverlayLayer: some View {
        ZStack {
            VStack {
                Spacer()
                // (bottom overlay reserved for future elements)
            }
            
            // --- Death / Game Over Screen ---
            if healthManager.isDead {
                ZStack {
                    Color.black.opacity(0.92).ignoresSafeArea()
                    VStack(spacing: 28) {
                        ZStack {
                            Circle()
                                .fill(Color.red.opacity(0.15))
                                .frame(width: 130, height: 130)
                            Image(systemName: "fish.fill")
                                .font(.system(size: 58))
                                .foregroundColor(.red)
                                .rotationEffect(.degrees(180))
                        }

                        VStack(spacing: 12) {
                            Text("Your tank has dried up.")
                                .font(.system(size: 30, weight: .black, design: .rounded))
                                .foregroundColor(.white)
                                .multilineTextAlignment(.center)

                            Text("Your fish didn't make it. Rescue your tank to keep your progress, or start fresh.")
                                .font(.system(size: 16))
                                .foregroundColor(.white.opacity(0.65))
                                .multilineTextAlignment(.center)
                                .lineSpacing(4)
                                .padding(.horizontal, 36)
                        }

                        VStack(spacing: 12) {
                            // Rescue button — keeps all progress
                            Button(action: {
                                Task {
                                    let success = await purchaseManager.purchaseRescue()
                                    if success {
                                        healthManager.rescueTank()
                                        Haptics.tankRefill()
                                    }
                                }
                            }) {
                                Group {
                                    if purchaseManager.isLoading {
                                        ProgressView().tint(.black)
                                    } else {
                                        VStack(spacing: 4) {
                                            Text("Rescue My Tank")
                                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                            Text("Keep your fish & progress · $0.99")
                                                .font(.system(size: 12, weight: .medium))
                                                .opacity(0.7)
                                        }
                                    }
                                }
                                .foregroundColor(.black)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .background(Color.cyan)
                                .clipShape(Capsule())
                            }
                            .disabled(purchaseManager.isLoading)

                            if let error = purchaseManager.purchaseError {
                                Text(error)
                                    .font(.caption)
                                    .foregroundColor(.red.opacity(0.85))
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 8)
                            }

                            Button(action: { Haptics.gameOver(); healthManager.fullReset() }) {
                                Text("Start Over")
                                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 16)
                                    .background(Color.white.opacity(0.12))
                                    .clipShape(Capsule())
                            }
                        }
                        .padding(.horizontal, 40)
                        .padding(.top, 4)
                    }
                    .padding(.horizontal, 24)
                }
                .transition(.opacity)
            }
            
            if adManager.isAdPlaying {
                AdOverlayView(adManager: adManager)
                    .transition(.opacity)
            }
        }
    }
    
    private func handleTap(at location: CGPoint, size: CGSize) {
        let x = location.x
        let y = location.y
        let normalizedX = max(0, min(1, x / size.width))
        let index = Int(normalizedX * CGFloat(waterSim.columns.count - 1))

        guard index >= 0 && index < waterSim.columns.count else { return }
        let waterLevelY = size.height - CGFloat(waterSim.columns[index].height)
        guard y >= waterLevelY else { return }  // tap must be inside the water

        // Gentle single splash at tap point
        waterSim.splash(at: index, force: 6, x: x)

        // Scare nearby fish
        let helperFunc: (CGFloat) -> CGFloat = { targetX in
            let nX = max(0, min(1, targetX / size.width))
            let idx = Int(nX * CGFloat(waterSim.columns.count - 1))
            if idx >= 0 && idx < waterSim.columns.count { return size.height - CGFloat(waterSim.columns[idx].height) }
            return 0
        }
        for fishSim in fishSims {
            if location.distance(to: fishSim.position) < 130 {
                fishSim.scare(awayFrom: location, bounds: CGRect(origin: .zero, size: size), waterLevelFromBottom: helperFunc)
            }
        }

        // Drop food at tap depth (only one at a time)
        let droppedFood = food.position == nil
        if droppedFood {
            food.position = CGPoint(x: x, y: y)
        }

        // Haptic feedback — glass knock + fish scare
        Haptics.glassTap()

        // Delayed fish scare haptic if any fish were close enough to scatter
        let scaredAny = fishSims.contains(where: { location.distance(to: $0.position) < 130 })
        if scaredAny {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) {
                Haptics.fishScare()
            }
        }

        // Food drop haptic
        if droppedFood {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                Haptics.foodDrop()
            }
        }

        // Glass shake
        triggerShake()
    }

    private func triggerShake() {
        withAnimation(.easeOut(duration: 0.05)) { shakeOffset = 2.5 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            withAnimation(.easeInOut(duration: 0.06)) { shakeOffset = -1.5 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.11) {
            withAnimation(.easeInOut(duration: 0.06)) { shakeOffset = 1 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.17) {
            withAnimation(.spring(response: 0.2, dampingFraction: 0.6)) { shakeOffset = 0 }
        }
    }

    private func checkForPendingCelebrations() {
        guard celebrationAward == nil,
              let nextId = awardsManager.pendingCelebrationIds.first,
              let award = awardsManager.allAwards.first(where: { $0.id == nextId })
        else { return }
        withAnimation { celebrationAward = award }
        Haptics.achievementUnlocked()
    }

    private func syncFishes(page: Int? = nil, selectedFishIdOverride: String? = nil) {
        let targetIds: [String]
        let evaluationPage = page ?? onboardingPage
        
        if let page = evaluationPage {
            if page < 3 { targetIds = [] }
            else if let selected = selectedFishIdOverride ?? onboardingSelectedFishId { targetIds = [selected] }
            else { targetIds = [] }
        } else {
            targetIds = inventoryManager.equippedFishIds
        }
        
        var newFishes: [FishSimulation] = []
        for id in targetIds {
            if let existing = fishSims.first(where: { $0.id == id }) {
                newFishes.append(existing)
            } else {
                if let fishModel = inventoryManager.allFishes.first(where: { $0.id == id }) {
                    let newSim = FishSimulation(id: fishModel.id, imageName: fishModel.imageName, speedModifier: fishModel.speedModifier, scale: fishModel.baseScale)
                    // During onboarding, spawn the fish in the mid water column (well below the 75% fill surface)
        let evalPage = page ?? onboardingPage
        if evalPage != nil {
                        newSim.position = CGPoint(x: CGFloat.random(in: 100...300), y: CGFloat.random(in: 380...500))
                    }
                    newFishes.append(newSim)
                }
            }
        }
        fishSims = newFishes
    }
    
    // MARK: - Onboarding Helpers
    
    private func handlePageChange(_ page: Int?) {
        guard let page = page else { return }

        if page >= 3 {
            syncFishes(page: page)
            if page == 3 && !hasDroppedFish {
                hasDroppedFish = true
                waterSim.splash(at: waterSim.columns.count / 2, force: 12, x: 200)
            }
        }

        lastOnboardingPage = page
    }
    
    private func handleFishSelection(_ fishId: String?) {
        syncFishes(selectedFishIdOverride: fishId)
        if !hasDroppedFish {
            hasDroppedFish = true
            // Initial splash for fish
            waterSim.splash(at: waterSim.columns.count / 2, force: 12, x: 200)
        }
    }
    
    // MARK: - Drawing Extractors
    
    private func drawFloatingBuoy(in context: inout GraphicsContext, size: CGSize, columns: [WaterColumn], todaySteps: Double, stepGoal: Double, time: TimeInterval, gravityX: Double, gravityY: Double, yOverride: CGFloat? = nil) {
        let normalizedX = 0.5 + sin(time * 0.2) * 0.35
        let buoyX = size.width * CGFloat(normalizedX)
        let fIdx = normalizedX * CGFloat(columns.count - 1)
        let idx = Int(fIdx)
        let rem = fIdx - CGFloat(idx)
        var yPos: CGFloat = 0
        if idx >= columns.count - 1 { yPos = size.height - CGFloat(columns.last!.height) }
        else { let h1 = CGFloat(columns[idx].height); let h2 = CGFloat(columns[idx + 1].height); yPos = size.height - (h1 + (h2 - h1) * rem) }
        
        // Use override if provided, otherwise snap to water surface
        let finalY = yOverride ?? (yPos + 10)
        
        // Handle cases where gyroscope/gravity is unavailable or near-zero
        let hasMotion = abs(gravityX) > 0.01 || abs(gravityY) > 0.01
        let combinedAngle = hasMotion ? -atan2(gravityX, -gravityY) : 0.0
        
        // Subtle bobbing animation
        let bobOffset = sin(time * 1.8) * 2.5
        
        // Colors
        let redPaint = Color(red: 0.78, green: 0.18, blue: 0.15)
        let redHighlight = Color(red: 0.92, green: 0.30, blue: 0.22)
        let redShadow = Color(red: 0.52, green: 0.10, blue: 0.08)
        let metalDark = Color(red: 0.12, green: 0.13, blue: 0.16)
        let metalMid = Color(red: 0.22, green: 0.23, blue: 0.28)
        let rustColor = Color(red: 0.55, green: 0.30, blue: 0.12)
        
        context.drawLayer { ctx in
            ctx.translateBy(x: buoyX, y: finalY + bobOffset)
            ctx.rotate(by: Angle(radians: combinedAngle))
            
            // === Underwater keel / ballast weight ===
            var keelPath = Path()
            keelPath.move(to: CGPoint(x: -18, y: 12))
            keelPath.addLine(to: CGPoint(x: 18, y: 12))
            keelPath.addLine(to: CGPoint(x: 10, y: 50))
            keelPath.addLine(to: CGPoint(x: -10, y: 50))
            keelPath.closeSubpath()
            ctx.fill(keelPath, with: .linearGradient(
                Gradient(colors: [metalMid, metalDark]),
                startPoint: CGPoint(x: -18, y: 12), endPoint: CGPoint(x: 18, y: 12)
            ))
            // Keel chain link
            let chainRect = CGRect(x: -3, y: 50, width: 6, height: 10)
            ctx.stroke(Path(roundedRect: chainRect, cornerRadius: 2), with: .color(metalMid.opacity(0.7)), lineWidth: 1.5)
            
            // === Main hull — tapered cylinder shape ===
            var hullPath = Path()
            // Bottom of hull (wider, submerged part)
            hullPath.move(to: CGPoint(x: -38, y: 12))
            // Left side curves inward as it goes up
            hullPath.addCurve(
                to: CGPoint(x: -32, y: -115),
                control1: CGPoint(x: -42, y: -30),
                control2: CGPoint(x: -36, y: -80)
            )
            // Top flat
            hullPath.addLine(to: CGPoint(x: 32, y: -115))
            // Right side
            hullPath.addCurve(
                to: CGPoint(x: 38, y: 12),
                control1: CGPoint(x: 36, y: -80),
                control2: CGPoint(x: 42, y: -30)
            )
            hullPath.closeSubpath()
            
            // Hull base gradient (red with left-to-right lighting)
            ctx.fill(hullPath, with: .linearGradient(
                Gradient(colors: [redHighlight, redPaint, redShadow]),
                startPoint: CGPoint(x: -40, y: 0), endPoint: CGPoint(x: 40, y: 0)
            ))
            
            // === White navigation band ===
            var bandPath = Path()
            // Interpolate hull width at the band's vertical position
            let bandTop: CGFloat = -82
            let bandBottom: CGFloat = -38
            let bandLeftTop: CGFloat = -35
            let bandRightTop: CGFloat = 35
            let bandLeftBot: CGFloat = -37
            let bandRightBot: CGFloat = 37
            bandPath.move(to: CGPoint(x: bandLeftTop, y: bandTop))
            bandPath.addLine(to: CGPoint(x: bandRightTop, y: bandTop))
            bandPath.addLine(to: CGPoint(x: bandRightBot, y: bandBottom))
            bandPath.addLine(to: CGPoint(x: bandLeftBot, y: bandBottom))
            bandPath.closeSubpath()
            
            // White band with subtle cream tint and gradient
            ctx.fill(bandPath, with: .linearGradient(
                Gradient(colors: [
                    Color(red: 0.97, green: 0.96, blue: 0.93),
                    Color(red: 0.92, green: 0.90, blue: 0.86),
                    Color(red: 0.85, green: 0.83, blue: 0.78)
                ]),
                startPoint: CGPoint(x: -37, y: -60), endPoint: CGPoint(x: 37, y: -60)
            ))
            
            // Band edge lines (weathered paint borders)
            ctx.stroke(Path { p in
                p.move(to: CGPoint(x: bandLeftTop, y: bandTop))
                p.addLine(to: CGPoint(x: bandRightTop, y: bandTop))
            }, with: .color(redShadow.opacity(0.5)), lineWidth: 1.5)
            ctx.stroke(Path { p in
                p.move(to: CGPoint(x: bandLeftBot, y: bandBottom))
                p.addLine(to: CGPoint(x: bandRightBot, y: bandBottom))
            }, with: .color(redShadow.opacity(0.5)), lineWidth: 1.5)
            
            // === Waterline staining & rust streaks ===
            // Greenish waterline at the base
            var waterlinePath = Path()
            waterlinePath.move(to: CGPoint(x: -40, y: 5))
            waterlinePath.addCurve(to: CGPoint(x: 40, y: 5), control1: CGPoint(x: -10, y: 0), control2: CGPoint(x: 15, y: 8))
            waterlinePath.addLine(to: CGPoint(x: 40, y: 14))
            waterlinePath.addLine(to: CGPoint(x: -40, y: 14))
            waterlinePath.closeSubpath()
            ctx.fill(waterlinePath, with: .color(Color(red: 0.25, green: 0.35, blue: 0.20).opacity(0.35)))
            
            // Rust drip marks
            for rx in stride(from: -28.0, through: 28.0, by: 14.0) {
                let rustH = CGFloat(8 + Int(abs(rx)) % 12)
                let rustW: CGFloat = 3
                let rustY: CGFloat = -38
                ctx.fill(Path(CGRect(x: rx - rustW/2, y: rustY, width: rustW, height: rustH)),
                         with: .color(rustColor.opacity(0.25)))
            }
            
            // === Rivets along hull ===
            let rivetColor = Color(red: 0.35, green: 0.35, blue: 0.40)
            // Top row of rivets
            for rx in stride(from: -26.0, through: 26.0, by: 13.0) {
                let rivetRect = CGRect(x: rx - 2, y: -114, width: 4, height: 4)
                ctx.fill(Path(ellipseIn: rivetRect), with: .color(rivetColor.opacity(0.6)))
                let rivetHighlight = CGRect(x: rx - 1.2, y: -113.5, width: 2, height: 1.5)
                ctx.fill(Path(ellipseIn: rivetHighlight), with: .color(.white.opacity(0.25)))
            }
            // Bottom row of rivets
            for rx in stride(from: -30.0, through: 30.0, by: 12.0) {
                let rivetRect = CGRect(x: rx - 2, y: 6, width: 4, height: 4)
                ctx.fill(Path(ellipseIn: rivetRect), with: .color(rivetColor.opacity(0.5)))
            }
            
            // === Hull edge highlight (left cylindrical shine) ===
            var shinePath = Path()
            shinePath.move(to: CGPoint(x: -30, y: -110))
            shinePath.addCurve(to: CGPoint(x: -34, y: 8), control1: CGPoint(x: -33, y: -70), control2: CGPoint(x: -37, y: -20))
            ctx.stroke(shinePath, with: .color(.white.opacity(0.18)), lineWidth: 3)
            
            // === Dome cap on top ===
            var domePath = Path()
            domePath.move(to: CGPoint(x: -32, y: -115))
            domePath.addQuadCurve(to: CGPoint(x: 32, y: -115), control: CGPoint(x: 0, y: -148))
            domePath.closeSubpath()
            ctx.fill(domePath, with: .linearGradient(
                Gradient(colors: [redHighlight, redPaint, redShadow]),
                startPoint: CGPoint(x: -30, y: -145), endPoint: CGPoint(x: 30, y: -115)
            ))
            // Dome highlight
            var domeShine = Path()
            domeShine.move(to: CGPoint(x: -18, y: -130))
            domeShine.addQuadCurve(to: CGPoint(x: 8, y: -138), control: CGPoint(x: -6, y: -142))
            ctx.stroke(domeShine, with: .color(.white.opacity(0.3)), lineWidth: 2)
            
            // === Lantern cage structure ===
            let cageBottom: CGFloat = -126
            let cageTop: CGFloat = -151
            let cageW: CGFloat = 14
            
            // Vertical cage bars
            for bx in [-cageW, -cageW/3, cageW/3, cageW] {
                ctx.stroke(Path { p in
                    p.move(to: CGPoint(x: bx, y: cageBottom))
                    p.addLine(to: CGPoint(x: bx * 0.7, y: cageTop))
                }, with: .color(metalDark), lineWidth: 2)
            }
            // Horizontal cage ring
            ctx.stroke(Path { p in
                p.move(to: CGPoint(x: -cageW, y: (cageBottom + cageTop) / 2))
                p.addLine(to: CGPoint(x: cageW, y: (cageBottom + cageTop) / 2))
            }, with: .color(metalDark), lineWidth: 1.5)
            
            // Cage top cap
            var cageCapPath = Path()
            cageCapPath.move(to: CGPoint(x: -cageW * 0.7, y: cageTop))
            cageCapPath.addQuadCurve(to: CGPoint(x: cageW * 0.7, y: cageTop), control: CGPoint(x: 0, y: cageTop - 10))
            ctx.stroke(cageCapPath, with: .color(metalDark), lineWidth: 2.5)
            
            // === Lantern light with animated glow ===
            let lightPulse = 0.7 + sin(time * 3.0) * 0.3
            let cageMidY = (cageBottom + cageTop) / 2
            
            // Outer glow
            let glowRect = CGRect(x: -12, y: cageMidY - 12, width: 24, height: 24)
            ctx.fill(Path(ellipseIn: glowRect), with: .color(Color.yellow.opacity(0.15 * lightPulse)))
            let glowRect2 = CGRect(x: -8, y: cageMidY - 8, width: 16, height: 16)
            ctx.fill(Path(ellipseIn: glowRect2), with: .color(Color.yellow.opacity(0.3 * lightPulse)))
            // Core light
            let lightCore = CGRect(x: -5, y: cageMidY - 5, width: 10, height: 10)
            ctx.fill(Path(ellipseIn: lightCore), with: .linearGradient(
                Gradient(colors: [Color(red: 1.0, green: 0.95, blue: 0.7), Color(red: 1.0, green: 0.82, blue: 0.3)]),
                startPoint: CGPoint(x: -5, y: cageMidY - 5), endPoint: CGPoint(x: 5, y: cageMidY + 5)
            ))
            // Bright center dot
            let brightDot = CGRect(x: -2, y: cageMidY - 2, width: 4, height: 4)
            ctx.fill(Path(ellipseIn: brightDot), with: .color(.white.opacity(0.9 * lightPulse)))
            
            // === Text on white band ===
            let titleText = Text("Daily Steps")
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundColor(Color(red: 0.3, green: 0.3, blue: 0.35))
            ctx.draw(titleText, at: CGPoint(x: 0, y: -72))
            
            let stepText = Text(Int(todaySteps).formatted())
                .font(.system(size: 18, weight: .black, design: .rounded))
                .foregroundColor(Color(red: 0.15, green: 0.15, blue: 0.2))
            ctx.draw(stepText, at: CGPoint(x: 0, y: -57))
            
            let targetText = Text("/ \(Int(stepGoal).formatted())")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundColor(Color(red: 0.45, green: 0.43, blue: 0.40))
            ctx.draw(targetText, at: CGPoint(x: 0, y: -43))
        }
    }
    
    private func drawAirBubbles(in context: inout GraphicsContext, size: CGSize, bubbles: [AirBubble], foreground: Bool) {
        for b in bubbles where b.isForeground == foreground {
            let wobbleX = b.x + sin(b.phase) * 3.0
            let visualY = size.height - CGFloat(b.y)
            let scaleMultiplier = foreground ? 1.0 : 0.8
            let drawRect = CGRect(x: wobbleX - (b.radius * scaleMultiplier), y: visualY - (b.radius * scaleMultiplier), width: b.radius * 2 * scaleMultiplier, height: b.radius * 2 * scaleMultiplier)
            context.stroke(Path(ellipseIn: drawRect), with: .color(.white.opacity(0.6)), lineWidth: 1)
            context.fill(Path(ellipseIn: drawRect), with: .color(.white.opacity(0.3)))
        }
    }
    
    private func drawFloatingMotes(in context: inout GraphicsContext, size: CGSize, motes: [FloatingMote], foreground: Bool) {
        for m in motes where m.isForeground == foreground {
            let visualY = size.height - CGFloat(m.y)
            
            // Fade in during first 15% of life, fade out during last 25%
            let lifeFraction = m.life / m.maxLife
            let fadeAlpha: Double
            if lifeFraction > 0.85 {
                fadeAlpha = (1.0 - lifeFraction) / 0.15  // fade in
            } else if lifeFraction < 0.25 {
                fadeAlpha = lifeFraction / 0.25           // fade out
            } else {
                fadeAlpha = 1.0
            }
            
            // Gentle size pulse
            let pulse = 1.0 + sin(m.phase * 2.0) * 0.15
            let drawSize = m.size * pulse
            let scaleMul = foreground ? 1.0 : 0.7  // parallax: back motes are smaller
            let r = drawSize * scaleMul
            
            let alpha = m.opacity * fadeAlpha * (foreground ? 1.0 : 0.6)
            
            // Bright white for visibility against blue water
            let moteColor = Color.white
            let rect = CGRect(x: CGFloat(m.x) - r, y: visualY - r, width: r * 2, height: r * 2)
            context.fill(Path(ellipseIn: rect), with: .color(moteColor.opacity(alpha)))
            
            // Tiny bright core for the larger motes (catches the light)
            if m.size > 2.0 {
                let coreR = r * 0.4
                let coreRect = CGRect(x: CGFloat(m.x) - coreR, y: visualY - coreR, width: coreR * 2, height: coreR * 2)
                context.fill(Path(ellipseIn: coreRect), with: .color(Color.white.opacity(alpha * 0.5)))
            }
        }
    }
    
    private func drawCausticLightRays(in context: inout GraphicsContext, size: CGSize, columns: [WaterColumn], time: TimeInterval, intensity: Double) {
        guard intensity > 0.05 else { return }
        
        context.drawLayer { ctx in
            ctx.blendMode = .plusLighter
            
            // ── Volumetric Light Shafts ──
            // 5 beams of sunlight refracting through the water surface
            let shaftConfigs: [(baseX: Double, widthScale: Double, speed: Double, angleBias: Double)] = [
                (0.10, 0.75, 1.0,  -0.08),
                (0.28, 1.15, 0.7,  -0.04),
                (0.48, 1.0,  0.85,  0.0),
                (0.68, 0.9,  1.1,   0.05),
                (0.90, 1.05, 0.75,  0.07),
            ]
            
            for (i, cfg) in shaftConfigs.enumerated() {
                let phase = Double(i) * 1.618  // golden ratio offsets
                
                // Sample local water surface height at this beam's x position
                let surfX = cfg.baseX * Double(size.width)
                let normX = max(0, min(1, surfX / Double(size.width)))
                let colIdx = min(Int(normX * Double(columns.count - 1)), columns.count - 1)
                let localSurfaceY = Double(size.height) - columns[colIdx].height
                
                // Horizontal sway driven by time
                let swayX = sin(time * 0.12 * cfg.speed + phase) * Double(size.width) * 0.05
                let topCenterX = surfX + swayX
                
                // Slight angular drift — beam bottom shifts relative to top
                let angleDrift = cfg.angleBias + sin(time * 0.08 + phase) * 0.03
                let shaftHeight = Double(size.height) - localSurfaceY - 65  // stop above substrate
                guard shaftHeight > 40 else { continue }
                let bottomCenterX = topCenterX + angleDrift * shaftHeight
                
                // Beam dimensions — narrow at surface, fans out with depth
                let topHalf = 8.0 * cfg.widthScale
                let bottomHalf = topHalf * (3.5 + sin(time * 0.18 + phase) * 0.8)
                
                let shaftTop = localSurfaceY + 5
                let shaftBot = Double(size.height) - 65
                
                // Build the beam trapezoid
                var path = Path()
                path.move(to: CGPoint(x: topCenterX - topHalf, y: shaftTop))
                path.addLine(to: CGPoint(x: topCenterX + topHalf, y: shaftTop))
                path.addLine(to: CGPoint(x: bottomCenterX + bottomHalf, y: shaftBot))
                path.addLine(to: CGPoint(x: bottomCenterX - bottomHalf, y: shaftBot))
                path.closeSubpath()
                
                // Gradient: bright near surface, fading to nothing at depth
                let alpha = 0.18 * intensity * cfg.widthScale
                let beamColor = Color(red: 0.65, green: 0.85, blue: 1.0)
                ctx.fill(path, with: .linearGradient(
                    Gradient(colors: [
                        beamColor.opacity(alpha),
                        beamColor.opacity(alpha * 0.55),
                        beamColor.opacity(alpha * 0.15),
                        Color.clear,
                    ]),
                    startPoint: CGPoint(x: topCenterX, y: shaftTop),
                    endPoint: CGPoint(x: bottomCenterX, y: shaftBot)
                ))
            }
            
            // ── Floor Caustics ──
            // Animated diamond-shaped light patterns near the substrate,
            // created by overlapping sine waves to mimic refracted sunlight.
            let causticBaseY = Double(size.height) - 72
            let floorAlpha = 0.10 * intensity
            
            for x in stride(from: 0.0, through: Double(size.width), by: 14.0) {
                // Three overlapping waves at different frequencies/speeds
                let w1 = sin(x * 0.055 + time * 0.7)
                let w2 = cos(x * 0.085 - time * 0.45 + 2.1)
                let w3 = sin(x * 0.038 + time * 0.28 + 4.3)
                let combined = (w1 + w2 + w3) / 3.0
                
                guard combined > 0.12 else { continue }
                let brightness = (combined - 0.12) / 0.88  // normalize to 0..1
                
                let pw = 10.0 + brightness * 28.0
                let ph = 5.0 + brightness * 12.0
                let yOff = sin(x * 0.032 + time * 0.35) * 10
                
                let rect = CGRect(
                    x: x - pw / 2,
                    y: causticBaseY + yOff - ph / 2,
                    width: pw,
                    height: ph
                )
                ctx.fill(
                    Path(ellipseIn: rect),
                    with: .color(Color(red: 0.7, green: 0.9, blue: 1.0).opacity(floorAlpha * brightness))
                )
            }
        }
    }
    
    private func drawSubstrate(in context: inout GraphicsContext, size: CGSize) {
        let depth: CGFloat = 52
        let getSubstrateY: (CGFloat) -> CGFloat = { x in
            let slope = sin(x * 0.008) * 4.0
            let noise = sin(x * 0.32) * 2.0 + cos(x * 0.58) * 1.5
            return size.height - depth + slope + noise
        }

        // --- Base fill ---
        var substratePath = Path()
        substratePath.move(to: CGPoint(x: 0, y: size.height))
        for x in stride(from: 0, through: size.width, by: 3) { substratePath.addLine(to: CGPoint(x: x, y: getSubstrateY(x))) }
        substratePath.addLine(to: CGPoint(x: size.width, y: size.height))
        substratePath.closeSubpath()

        context.fill(substratePath, with: .linearGradient(
            Gradient(colors: [
                Color(red: 0.80, green: 0.73, blue: 0.58),   // warm sand surface
                Color(red: 0.63, green: 0.56, blue: 0.43),   // mid gravel
                Color(red: 0.40, green: 0.34, blue: 0.25),   // deep substrate
            ]),
            startPoint: CGPoint(x: 0, y: size.height - depth),
            endPoint: CGPoint(x: 0, y: size.height)
        ))

        // --- Gravel pebble texture ---
        let pebbleColors: [Color] = [
            Color(red: 0.92, green: 0.86, blue: 0.72),
            Color(red: 0.78, green: 0.71, blue: 0.57),
            Color(red: 0.62, green: 0.56, blue: 0.44),
            Color(red: 0.88, green: 0.80, blue: 0.64),
            Color(red: 0.55, green: 0.49, blue: 0.38),
            Color(red: 0.72, green: 0.68, blue: 0.58),
        ]
        var i = 0
        var px: CGFloat = 5
        while px < size.width - 4 {
            let surfaceY = getSubstrateY(px)
            for row in 0..<5 {
                let py = surfaceY + CGFloat(row) * 9.0 + 3.0 + sin(px * 0.6 + CGFloat(row) * 1.3) * 2.5
                guard py < size.height - 2 else { continue }
                let pw = CGFloat(3 + (i % 3))
                let ph = pw * CGFloat(0.55 + (Double(i % 3)) * 0.1)
                let angle = sin(px * 0.4 + CGFloat(row)) * 0.4
                let colorIdx = (i &+ row &* 3) % pebbleColors.count
                context.drawLayer { ctx in
                    ctx.translateBy(x: px, y: py)
                    ctx.rotate(by: .radians(angle))
                    ctx.fill(Path(ellipseIn: CGRect(x: -pw/2, y: -ph/2, width: pw, height: ph)),
                             with: .color(pebbleColors[colorIdx].opacity(0.75)))
                }
            }
            px += CGFloat(4 + (i % 5))
            i &+= 1
        }

        // --- Surface highlight line ---
        var highlightPath = Path()
        highlightPath.move(to: CGPoint(x: 0, y: getSubstrateY(0)))
        for x in stride(from: 3, through: size.width, by: 3) { highlightPath.addLine(to: CGPoint(x: x, y: getSubstrateY(x))) }
        context.stroke(highlightPath, with: .color(.white.opacity(0.18)), lineWidth: 1.5)
    }
    
    private func drawSplashParticles(in context: inout GraphicsContext, size: CGSize, particles: [SplashParticle]) {
        for p in particles {
            let visualY = size.height - CGFloat(p.y)
            let rect = CGRect(x: CGFloat(p.x) - 3, y: visualY - 3, width: 6, height: 6)
            context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(Double(p.life / p.maxLife) * 0.8)))
        }
    }
    
    private func drawGlassCracks(in context: inout GraphicsContext, size: CGSize) {
        let startX = 10.0; let startY = size.height - 45
        var crackPath = Path()
        
        // Main branch
        crackPath.move(to: CGPoint(x: startX, y: startY))
        crackPath.addLine(to: CGPoint(x: startX + 25, y: startY - 45))
        crackPath.addLine(to: CGPoint(x: startX + 15, y: startY - 80))
        crackPath.addLine(to: CGPoint(x: startX + 60, y: startY - 120))
        
        // Secondary branches for drama
        crackPath.move(to: CGPoint(x: startX + 25, y: startY - 45))
        crackPath.addLine(to: CGPoint(x: startX + 50, y: startY - 35))
        
        crackPath.move(to: CGPoint(x: startX + 15, y: startY - 80))
        crackPath.addLine(to: CGPoint(x: startX - 5, y: startY - 100))
        
        context.stroke(crackPath, with: .color(.white.opacity(0.6)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        
        // Subtle outer glow/shatter effect
        context.stroke(crackPath, with: .color(.white.opacity(0.2)), style: StrokeStyle(lineWidth: 6.0, lineCap: .round, lineJoin: .round))
    }
    
    private func drawGlassReflection(in context: inout GraphicsContext, size: CGSize) {
        let topY = size.height * 0.2; let bottomY = size.height * 0.9
        for i in 0...10 {
            let pct = Double(i) / 10.0; let y = bottomY - CGFloat(pct) * (bottomY - topY)
            var tickPath = Path(); let isMajor = (i % 5 == 0); let tickLength: CGFloat = isMajor ? 20 : 10; let startX = size.width - 15 - tickLength
            tickPath.move(to: CGPoint(x: startX, y: y)); tickPath.addLine(to: CGPoint(x: size.width - 15, y: y))
            context.stroke(tickPath, with: .color(.white.opacity(0.5)), lineWidth: 2)
            if isMajor { let pctText = Text("\(i * 10)%").font(.system(size: 12, weight: .bold, design: .rounded)).foregroundColor(.white.opacity(0.6)); context.draw(pctText, at: CGPoint(x: startX - 25, y: y)) }
        }
    }
    
    private func drawFish(in context: GraphicsContext, fishSymbol: GraphicsContext.ResolvedSymbol, time: TimeInterval, fishSim: FishSimulation) {
        context.drawLayer { ctx in
            ctx.translateBy(x: fishSim.position.x, y: fishSim.position.y)
            ctx.rotate(by: Angle(radians: fishSim.rotation))
            if fishSim.isFlipped { ctx.scaleBy(x: 1, y: -1) }
            // Eels get an additional body-tilt wobble layered on top of path rotation
            if fishSim.behavior == .eel {
                ctx.rotate(by: Angle(radians: fishSim.bodyWobble))
            }
            ctx.scaleBy(x: fishSim.scale, y: fishSim.scale)
            let naturalSize = fishSymbol.size
            let aspect = (naturalSize.height > 0) ? naturalSize.width / naturalSize.height : 4.0 / 3.0
            let h: CGFloat = 90
            let w = h * aspect
            let rect = CGRect(x: -w / 2, y: -h / 2, width: w, height: h)
            ctx.draw(fishSymbol, in: rect)
        }
    }
    
    private func drawWaterWave(in context: GraphicsContext, size: CGSize, columns: [WaterColumn], color: Color, time: TimeInterval, phaseShift: Double) {
        var path = Path(); let stepX = size.width / CGFloat(columns.count - 1)
        path.move(to: CGPoint(x: 0, y: size.height))
        for i in 0..<columns.count { let x = CGFloat(i) * stepX; let undulation = sin(time * 2.5 + Double(i) * 0.15 + phaseShift) * 6.0; let y = size.height - (CGFloat(columns[i].height) + CGFloat(undulation)); path.addLine(to: CGPoint(x: x, y: y)) }
        path.addLine(to: CGPoint(x: size.width, y: size.height)); path.closeSubpath()
        context.fill(path, with: .linearGradient(Gradient(colors: [color, color.opacity(0.6), color.opacity(0.2)]), startPoint: CGPoint(x: 0, y: size.height - 400), endPoint: CGPoint(x: 0, y: size.height)))
    }
    
    // MARK: - Dynamic Lighting Logic
    struct LightingConfig { let background: Color; let backWater: Color; let frontWater: Color; let surfaceLight: Color }
    private func getLighting(for hour: Double) -> LightingConfig {
        // Deep night: dark navy sky, deep blue water
        let kfNight = LightingConfig(
            background: Color(red: 0.01, green: 0.02, blue: 0.1),
            backWater: Color(red: 0.03, green: 0.06, blue: 0.22),
            frontWater: Color(red: 0.06, green: 0.1, blue: 0.3),
            surfaceLight: Color(red: 0.1, green: 0.15, blue: 0.5)
        )
        // Daytime: clear blue sky, rich blue water
        let kfDay = LightingConfig(
            background: Color(red: 0.7, green: 0.86, blue: 0.97),
            backWater: Color(red: 0.05, green: 0.48, blue: 0.82),
            frontWater: Color(red: 0.1, green: 0.42, blue: 0.75),
            surfaceLight: .white
        )

        // Night:  00:00 – 07:00 (stable)
        // Dawn:   07:00 – 07:30 (30 min transition)
        // Day:    07:30 – 20:30 (stable)
        // Dusk:   20:30 – 21:00 (30 min transition)
        // Night:  21:00 – 24:00 (stable)
        if hour < 7.0 {
            return kfNight
        } else if hour < 7.5 {
            return interpolate(kfNight, kfDay, t: (hour - 7.0) / 0.5)
        } else if hour < 20.5 {
            return kfDay
        } else if hour < 21.0 {
            return interpolate(kfDay, kfNight, t: (hour - 20.5) / 0.5)
        } else {
            return kfNight
        }
    }
    private func interpolate(_ c1: LightingConfig, _ c2: LightingConfig, t: Double) -> LightingConfig {
        return LightingConfig(background: mix(c1.background, c2.background, t: t), backWater: mix(c1.backWater, c2.backWater, t: t), frontWater: mix(c1.frontWater, c2.frontWater, t: t), surfaceLight: mix(c1.surfaceLight, c2.surfaceLight, t: t))
    }
    private func mix(_ c1: Color, _ c2: Color, t: Double) -> Color {
        let ui1 = UIColor(c1); let ui2 = UIColor(c2)
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        ui1.getRed(&r1, green: &g1, blue: &b1, alpha: &a1); ui2.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return Color(red: Double(r1 + (r2 - r1) * CGFloat(t)), green: Double(g1 + (g2 - g1) * CGFloat(t)), blue: Double(b1 + (b2 - b1) * CGFloat(t))).opacity(Double(a1 + (a2 - a1) * CGFloat(t)))
    }
    private func multiplyColors(_ c1: Color, algaeMix: Double) -> Color {
        let ui1 = UIColor(c1); var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0; ui1.getRed(&r, green: &g, blue: &b, alpha: &a)
        let algaeR: CGFloat = 0.25; let algaeG: CGFloat = 0.45; let algaeB: CGFloat = 0.15
        return Color(red: Double(r * CGFloat(1.0 - algaeMix) + algaeR * CGFloat(algaeMix)), green: Double(g * CGFloat(1.0 - algaeMix) + algaeG * CGFloat(algaeMix)), blue: Double(b * CGFloat(1.0 - algaeMix) + algaeB * CGFloat(algaeMix)))
    }
}

// --- Appended Views ---
struct SettingsOverlayView: View {
    @ObservedObject var healthManager: HealthManager
    @ObservedObject var awardsManager: AwardsManager
    @ObservedObject var inventoryManager: InventoryManager
    @Binding var notificationsEnabled: Bool
    @Binding var showSettings: Bool

    @State private var showCustomize    = false
    @State private var showAchievements = false
    @State private var showStepHistory  = false
    @State private var showAbout        = false
    @State private var showShop         = false

    var body: some View {
        ZStack(alignment: .top) {
            // Tap-outside-to-dismiss
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture { withAnimation { showSettings = false } }

            VStack(spacing: 0) {
                // Header — sits above the scroll area
                HStack(alignment: .center) {
                    Text("Settings")
                        .font(.system(size: 34, weight: .black, design: .rounded))
                        .foregroundColor(.white)
                    Spacer()
                    Button { Haptics.menuToggle(); withAnimation { showSettings = false } } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 28))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 68)
                .padding(.bottom, 20)

                // Cards
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        AquariumMenuCard(icon: "info.circle.fill", label: "About",        sublabel: "How Fish Steps works", iconColor: .blue)   { showAbout        = true }
                        AquariumMenuCard(icon: "sparkles",         label: "Customize",    sublabel: "Fish & decorations",   iconColor: .purple) { showCustomize    = true }
                        AquariumMenuCard(icon: "trophy.fill",      label: "Achievements", sublabel: "Milestones & unlocks", iconColor: .orange) { showAchievements = true }
                        AquariumMenuCard(icon: "chart.bar.fill",   label: "Step History", sublabel: "Daily goal tracker",   iconColor: .green)  { showStepHistory  = true }
                        AquariumMenuCard(icon: "bag.fill",         label: "Shop",         sublabel: "Aquarium packs",       iconColor: .mint)   { showShop         = true }
                        mechanicsCard
                        #if DEBUG
                        debugCard
                        #endif
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 60)
                }
            }
        }
        // Sub-pages open as sheets — they have their own opaque backgrounds
        .sheet(isPresented: $showCustomize)    { NavigationStack { CustomizeAquariumView(inventoryManager: inventoryManager) } }
        .sheet(isPresented: $showAchievements) { NavigationStack { AchievementsView(awardsManager: awardsManager, healthManager: healthManager) } }
        .sheet(isPresented: $showStepHistory)  { NavigationStack { StepProgressView(healthManager: healthManager) } }
        .sheet(isPresented: $showAbout)        { NavigationStack { AboutView() } }
        .sheet(isPresented: $showShop)         { NavigationStack { ShopView(inventoryManager: inventoryManager) } }
    }

    private var mechanicsCard: some View {
        VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "figure.walk").foregroundColor(.cyan)
                    Text("Daily Step Goal")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                    Spacer()
                    Text(Int(healthManager.currentStepGoal).formatted())
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .foregroundColor(.cyan)
                }
                Slider(
                    value: Binding(get: { healthManager.currentStepGoal }, set: { healthManager.changeGoal(newGoal: $0) }),
                    in: 5000...25000, step: 1000
                )
                .tint(.cyan)
            }

            Divider().background(Color.white.opacity(0.25))

            Toggle(isOn: $notificationsEnabled) {
                HStack(spacing: 10) {
                    Image(systemName: "bell.fill").foregroundColor(.cyan)
                    Text("Push Notifications")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                }
            }
            .tint(.cyan)
        }
        .padding(20)
        .background(Color.white.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color.white.opacity(0.22), lineWidth: 1))
    }

    #if DEBUG
    private var debugCard: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("DEBUG TOOLS")
                .font(.caption).fontWeight(.bold)
                .foregroundColor(.red.opacity(0.8))
                .tracking(2)

            Toggle(isOn: $healthManager.debugModeEnabled) {
                Text("Debug Math").foregroundColor(.white)
            }

            if healthManager.debugModeEnabled {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading) {
                        Text("Time of Day: \(formatHour(healthManager.debugHourOverride))")
                            .font(.caption).foregroundColor(.white.opacity(0.7))
                        Slider(value: $healthManager.debugHourOverride, in: 0...24, step: 0.1).tint(.purple)
                    }
                    VStack(alignment: .leading) {
                        Text("Water Fill Override")
                            .font(.caption).foregroundColor(.white.opacity(0.7))
                        Slider(value: $healthManager.debugFillPercentage, in: 0...1).tint(.red)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle(isOn: $healthManager.debugStepOverrideEnabled) {
                            Text("Override Step Count").foregroundColor(.white.opacity(0.7)).font(.caption)
                        }
                        if healthManager.debugStepOverrideEnabled {
                            Text("Steps: \(Int(healthManager.debugStepOverride))")
                                .font(.caption).foregroundColor(.white.opacity(0.7))
                            Slider(value: $healthManager.debugStepOverride, in: 0...healthManager.currentStepGoal, step: 50).tint(.orange)
                        }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle(isOn: $healthManager.debugStreakOverrideEnabled) {
                            Text("Override Streak Count").foregroundColor(.white.opacity(0.7)).font(.caption)
                        }
                        if healthManager.debugStreakOverrideEnabled {
                            HStack {
                                Text("Streak: \(healthManager.debugStreakOverride)")
                                    .font(.caption).foregroundColor(.white.opacity(0.7))
                                Stepper("", value: $healthManager.debugStreakOverride, in: 0...1000).labelsHidden()
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle(isOn: $healthManager.debugMockHistoryEnabled) {
                            Text("Mock 10-Day Step History").foregroundColor(.white.opacity(0.7)).font(.caption)
                        }
                    }
                }
            }

            Toggle(isOn: $healthManager.debugHideHUD) {
                Text("Hide HUD Buttons").foregroundColor(.white)
            }

            Button("Unlock All Items") {
                for fish in inventoryManager.allFishes { inventoryManager.unlockItem(id: fish.id) }
                for decor in inventoryManager.allDecors { inventoryManager.unlockItem(id: decor.id) }
            }
            .fontWeight(.bold).foregroundColor(.red)

            Button("Complete All Achievements") {
                awardsManager.evaluateMilestones(totalSteps: 2_000_000, currentStreak: 200)
            }
            .fontWeight(.bold).foregroundColor(.red)

            Button("Run Store Video Demo (5% -> 100%)") {
                healthManager.debugHideHUD = true
                withAnimation { showSettings = false }
                healthManager.startAppStoreDemoSequence()
            }
            .fontWeight(.bold).foregroundColor(.cyan)

            Button("Fire Test Notification (5s)") {
                NotificationManager.shared.triggerTestNotification()
            }
            .fontWeight(.bold).foregroundColor(.red)
        }
        .padding(20)
        .background(Color.white.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color.red.opacity(0.4), lineWidth: 1))
    }

    private func formatHour(_ hour: Double) -> String {
        let h = Int(hour); let m = Int((hour - Double(h)) * 60)
        return String(format: "%02d:%02d", h % 24, m)
    }
    #endif
}

struct AquariumMenuCard: View {
    let icon: String
    let label: String
    let sublabel: String
    let iconColor: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(iconColor.opacity(0.25))
                        .frame(width: 54, height: 54)
                    Image(systemName: icon)
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundColor(iconColor)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(label)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    Text(sublabel)
                        .font(.system(size: 13))
                        .foregroundColor(.white.opacity(0.75))
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white.opacity(0.35))
            }
            .padding(16)
            .background(Color.white.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color.white.opacity(0.22), lineWidth: 1))
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// MARK: - Customize Aquarium View
struct CustomizeAquariumView: View {
    @ObservedObject var inventoryManager: InventoryManager
    @State private var selectedTab = 0

    private let navy = Color(red: 0.04, green: 0.1, blue: 0.25)

    private var currentItems: [AnyIdentifiableInventory] {
        if selectedTab == 0 {
            return inventoryManager.allFishes
                .filter { inventoryManager.isUnlocked($0.id) }
                .map { AnyIdentifiableInventory(id: $0.id, name: $0.name, imageName: $0.imageName) }
        } else {
            return inventoryManager.allDecors
                .filter { inventoryManager.isUnlocked($0.id) }
                .map { AnyIdentifiableInventory(id: $0.id, name: $0.name, imageName: $0.imageName) }
        }
    }

    var body: some View {
        ZStack {
            navy.ignoresSafeArea()

            VStack(spacing: 16) {
                HStack(spacing: 0) {
                    ForEach([("Fish", 0), ("Decor", 1)], id: \.1) { label, tag in
                        Button(action: { withAnimation(.easeInOut(duration: 0.18)) { selectedTab = tag } }) {
                            Text(label)
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundColor(selectedTab == tag ? .white : .white.opacity(0.45))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(selectedTab == tag ? Color.white.opacity(0.18) : Color.clear)
                                .clipShape(RoundedRectangle(cornerRadius: 9))
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .padding(4)
                .background(Color.white.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 20)
                .padding(.top, 12)

                Text(selectedTab == 0 ? "Select up to 3 fish companions" : "Select up to 3 decor items")
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.55))

                if currentItems.isEmpty {
                    Spacer()
                    VStack(spacing: 14) {
                        Image(systemName: selectedTab == 0 ? "fish.fill" : "photo.on.rectangle.angled")
                            .font(.system(size: 48))
                            .foregroundColor(.white.opacity(0.18))
                        Text("Nothing unlocked yet")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.55))
                        Text(selectedTab == 0
                             ? "Keep stepping to hit milestones — new fish will appear here as you earn them."
                             : "Earn achievements or grab a shop pack to unlock decorations — they'll show up here.")
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.38))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 36)
                    }
                    Spacer()
                } else {
                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                        ForEach(currentItems) { item in
                            let isEquipped = selectedTab == 0
                                ? inventoryManager.equippedFishIds.contains(item.id)
                                : inventoryManager.equippedDecorIds.contains(item.id)

                            Button(action: {
                                if selectedTab == 0 {
                                    Haptics.itemSelect()
                                    inventoryManager.toggleEquip(fishId: item.id)
                                } else {
                                    Haptics.itemSelect()
                                    inventoryManager.toggleEquipDecor(decorId: item.id)
                                }
                            }) {
                                VStack(spacing: 0) {
                                    ZStack(alignment: .topTrailing) {
                                        Image(item.imageName)
                                            .resizable()
                                            .scaledToFit()
                                            .frame(height: 80)
                                            .padding(20)

                                        if isEquipped {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 22))
                                                .foregroundColor(.cyan)
                                                .background(Circle().fill(navy))
                                                .padding(8)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                                    Text(item.name)
                                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                                        .foregroundColor(isEquipped ? .white : .white.opacity(0.65))
                                        .padding(.bottom, 14)
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 160)
                                .background(Color.white.opacity(isEquipped ? 0.14 : 0.07))
                                .cornerRadius(14)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14)
                                        .stroke(isEquipped ? Color.cyan.opacity(0.7) : Color.white.opacity(0.12), lineWidth: 1.5)
                                )
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                }
                } // end else
            }
        }
        .navigationTitle("Customize")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarBackground(navy, for: .navigationBar)
    }
}

// Wrapper to simplify Grid logic
struct AnyIdentifiableInventory: Identifiable {
    let id: String
    let name: String
    let imageName: String
}

// MARK: - Celebration View
struct CelebrationView: View {
    let award: Award
    @ObservedObject var inventoryManager: InventoryManager
    let onDismiss: () -> Void

    @State private var pulse = false

    private var prizeImageName: String? {
        guard let itemId = award.prizeItemId else { return nil }
        return inventoryManager.allFishes.first { $0.id == itemId }?.imageName
            ?? inventoryManager.allDecors.first { $0.id == itemId }?.imageName
    }

    private var isPrizeEquipped: Bool {
        guard let itemId = award.prizeItemId else { return false }
        return inventoryManager.equippedFishIds.contains(itemId)
            || inventoryManager.equippedDecorIds.contains(itemId)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.92).ignoresSafeArea()

            VStack(spacing: 28) {
                // Pulsing icon
                ZStack {
                    Circle()
                        .fill(Color.yellow.opacity(0.12))
                        .frame(width: pulse ? 160 : 140, height: pulse ? 160 : 140)
                        .animation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true), value: pulse)
                    Image(systemName: award.iconName)
                        .font(.system(size: 64))
                        .foregroundColor(.yellow)
                }
                .onAppear { pulse = true }

                VStack(spacing: 8) {
                    Text("Achievement Unlocked!")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.yellow)
                        .tracking(2)
                        .textCase(.uppercase)

                    Text(award.title)
                        .font(.system(size: 28, weight: .black, design: .rounded))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)

                    Text(award.description)
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.65))
                        .multilineTextAlignment(.center)
                }

                // Prize preview
                if let imageName = prizeImageName {
                    VStack(spacing: 10) {
                        Image(imageName)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 100, height: 80)

                        Text(award.prizeDescription)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.green)

                        if isPrizeEquipped {
                            Text("Added to your tank!")
                                .font(.caption)
                                .foregroundColor(.white.opacity(0.45))
                        } else {
                            Text("Tank is full — add in Customize menu")
                                .font(.caption)
                                .foregroundColor(.orange.opacity(0.8))
                        }
                    }
                    .padding(20)
                    .background(Color.white.opacity(0.07))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                } else {
                    Text(award.prizeDescription)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white.opacity(0.7))
                }

                Button(action: onDismiss) {
                    Text("Continue")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(.black)
                        .padding(.horizontal, 52)
                        .padding(.vertical, 16)
                        .background(Color.yellow)
                        .clipShape(Capsule())
                }
            }
            .padding(32)
        }
    }
}

// MARK: - Achievements View
struct AchievementsView: View {
    @ObservedObject var awardsManager: AwardsManager
    @ObservedObject var healthManager: HealthManager

    private let navy = Color(red: 0.04, green: 0.1, blue: 0.25)
    private let sections: [(title: String, icon: String, type: AchievementType)] = [
        ("Steps",    "figure.walk", .steps),
        ("Distance", "figure.run",  .distance),
        ("Streak",   "flame.fill",  .streak),
    ]

    var body: some View {
        ZStack {
            navy.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 28) {
                    Text("Earn achievements to unlock new fish and decorations for your tank.")
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.55))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 20)
                        .padding(.top, 10)

                    ForEach(sections, id: \.title) { section in
                        let awards = awardsManager.allAwards.filter { $0.achievementType == section.type }.sorted { $0.targetValue < $1.targetValue }
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 6) {
                                Image(systemName: section.icon)
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(.white.opacity(0.4))
                                Text(section.title.uppercased())
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(.white.opacity(0.4))
                                    .tracking(1)
                            }
                            .padding(.horizontal, 20)

                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                                ForEach(awards) { award in
                                    let isUnlocked = awardsManager.unlockedIds.contains(award.id)
                                    let currentValue: Double = {
                                        switch award.achievementType {
                                        case .steps:    return healthManager.totalSteps
                                        case .distance: return healthManager.totalSteps / 2000.0
                                        case .streak:   return Double(healthManager.currentStreak)
                                        }
                                    }()
                                    AchievementCard(award: award, isUnlocked: isUnlocked, currentValue: currentValue, navy: navy)
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                    }
                }
                .padding(.bottom, 32)
            }
        }
        .navigationTitle("Achievements")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarBackground(navy, for: .navigationBar)
        .onAppear { healthManager.refreshSteps() }
    }
}

private struct AchievementCard: View {
    let award: Award
    let isUnlocked: Bool
    let currentValue: Double
    let navy: Color

    private var progress: Double { min(currentValue / award.targetValue, 1.0) }

    private var progressLabel: String {
        switch award.achievementType {
        case .steps:    return "\(Int(currentValue).formatted()) / \(Int(award.targetValue).formatted())"
        case .distance: return String(format: "%.1f / %.1f mi", currentValue, award.targetValue)
        case .streak:   return "\(Int(currentValue)) / \(Int(award.targetValue)) days"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: award.iconName)
                    .font(.system(size: 34))
                    .foregroundColor(isUnlocked ? .yellow : .white.opacity(0.2))
                    .frame(width: 68, height: 68)
                    .background(Circle().fill(isUnlocked ? Color.yellow.opacity(0.12) : Color.white.opacity(0.05)))
                    .padding(.top, 16)

                if isUnlocked {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.cyan)
                        .background(Circle().fill(navy))
                        .padding(6)
                }
            }
            .frame(maxWidth: .infinity)

            Spacer(minLength: 6)

            VStack(spacing: 6) {
                Text(award.title)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor(isUnlocked ? .white : .white.opacity(0.6))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)

                if isUnlocked {
                    Text(award.prizeDescription)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.cyan)
                        .multilineTextAlignment(.center)
                } else {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color.white.opacity(0.1))
                                .frame(height: 4)
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color.cyan.opacity(0.6))
                                .frame(width: geo.size.width * CGFloat(progress), height: 4)
                        }
                    }
                    .frame(height: 4)
                    .padding(.horizontal, 6)

                    Text(progressLabel)
                        .font(.system(size: 9))
                        .foregroundColor(.white.opacity(0.4))
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 178)
        .background(Color.white.opacity(isUnlocked ? 0.1 : 0.06))
        .cornerRadius(14)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(isUnlocked ? Color.cyan.opacity(0.4) : Color.white.opacity(0.1), lineWidth: 1.5)
        )
    }
}

// MARK: - Ad Overlay View
struct AdOverlayView: View {
    @ObservedObject var adManager: AdManager
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            VStack(spacing: 30) {
                Spacer()
                
                if adManager.rewardGranted {
                    Image(systemName: "fish.fill")
                        .font(.system(size: 80))
                        .foregroundColor(.yellow)
                        .transition(.scale)

                    Text("REWARD GRANTED!")
                        .font(.title2)
                        .fontWeight(.black)
                        .foregroundColor(.white)

                    Text("+10% Water Expansion")
                        .foregroundColor(.gray)
                } else {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .scaleEffect(1.5)

                    Text("Loading ad...")
                        .foregroundColor(.white.opacity(0.6))
                        .padding(.top, 8)
                }

                Spacer()
            }
        }
    }
}
// MARK: - Step Goal Progress Bar
struct StepGoalProgressBar: View {
    let currentSteps: Double
    let goal: Double
    
    var body: some View {
        ZStack {
            Circle()
                .stroke(lineWidth: 8)
                .opacity(0.1)
                .foregroundColor(.white)
            
            Circle()
                .trim(from: 0.0, to: CGFloat(min(currentSteps / goal, 1.0)))
                .stroke(style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
                .foregroundColor(.cyan)
                .rotationEffect(Angle(degrees: 270.0))
                .animation(.spring(), value: currentSteps)
        }
        .shadow(color: .cyan.opacity(0.3), radius: 4)
    }
}

// MARK: - Ad Refill Sheet
struct AdRefillView: View {
    @ObservedObject var adManager: AdManager
    @ObservedObject var healthManager: HealthManager
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        VStack(spacing: 25) {
            ZStack {
                Circle()
                    .fill(Color.blue.opacity(0.1))
                    .frame(width: 100, height: 100)
                Image(systemName: "drop.fill")
                    .font(.system(size: 40))
                    .foregroundColor(.blue)
            }
            .padding(.top, 30)
            
            VStack(spacing: 10) {
                Text("Low on Water?")
                    .font(.title2)
                    .fontWeight(.black)
                
                Text("Watch a short sponsored video to refill 10% of your tank instantly.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
            
            Button(action: {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    adManager.showRewardedAd {
                        healthManager.addAdRefill()
                        Haptics.tankRefill()
                    }
                }
            }) {
                HStack {
                    Image(systemName: "play.rectangle.fill")
                    Text("Watch Video Ad")
                }
                .fontWeight(.bold)
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.blue)
                .cornerRadius(15)
            }
            .padding(.horizontal, 40)
            
            Button("Not Now") {
                dismiss()
            }
            .foregroundColor(.secondary)
            .font(.subheadline)
            
            Spacer()
        }
        .presentationBackground(.ultraThinMaterial)
    }
}
