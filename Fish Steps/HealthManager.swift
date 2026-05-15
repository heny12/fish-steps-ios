import Foundation
import HealthKit
import CoreMotion
import Combine
import WidgetKit
import os

struct StepGoalRecord: Codable {
    let date: Date
    let goal: Double
}

struct DailyStepRecord: Identifiable {
    let id = UUID()
    let date: Date
    let steps: Double
    let goal: Double

    var isToday: Bool {
        Calendar.current.isDateInToday(date)
    }

    var progress: Double {
        guard goal > 0 else { return 0 }
        return min(steps / goal, 1.0)
    }
}

class HealthManager: ObservableObject {
    let healthStore = HKHealthStore()
    private let logger = Logger(subsystem: "com.fishsteps.app", category: "HealthEngine")
    private let pedometer = CMPedometer()
    
    @Published var fillPercentage: Double = 1.0
    @Published var isDead: Bool = false
    @Published var permissionBlocked: Bool = false
    @Published var stepsText: String = "Loading..."
    
    #if DEBUG
    @Published var debugModeEnabled: Bool = false
    @Published var debugFillPercentage: Double = 1.0
    @Published var debugHourOverride: Double = 12.0 // Default to noon
    @Published var debugHideHUD: Bool = false
    @Published var debugStepOverride: Double = 5000.0
    @Published var debugStepOverrideEnabled: Bool = false
    @Published var debugStreakOverride: Int = 0 {
        didSet { if debugModeEnabled && debugStreakOverrideEnabled { calculateStreak() } }
    }
    @Published var debugStreakOverrideEnabled: Bool = false {
        didSet { if debugModeEnabled { calculateStreak() } }
    }
    @Published var debugMockHistoryEnabled: Bool = false
    #endif
    
    @Published var totalSteps: Double = 0
    var todaySteps: Double = 0
    
    @Published var currentStepGoal: Double = 10000.0
    var goalHistory: [StepGoalRecord] = []

    @Published var currentStreak: Int = 0

    // Virtual Refill Buffer (Accumulated water from ads)
    @Published var adWaterLevel: Double = 0
    private var lastAdUpdate: Date = .distantPast
    
    // Checkpoint to avoid UI flicker and skip redundant history processing
    private var waterLevelAtMidnight: Double = 1.0
    private var checkpointWaterLevel: Double = 1.0
    private var checkpointDate: Date = .distantPast

    // Last known fill state — used to project a safe initial level on launch
    private var lastKnownFillLevel: Double = 1.0
    private var lastKnownFillDate: Date = .distantPast
    
    private var timer: AnyCancellable?
    
    init(autoRequestPermissions: Bool = true) {
        if autoRequestPermissions {
            requestAuthorization()
            startTracking()
        }
        loadGoalHistory()
        
        // Load ad water level
        self.adWaterLevel = UserDefaults.standard.double(forKey: "AdWaterLevel")
        self.lastAdUpdate = UserDefaults.standard.object(forKey: "LastAdUpdate") as? Date ?? .distantPast

        // Migration from legacy steps buffer
        if adWaterLevel == 0 && UserDefaults.standard.double(forKey: "AdStepsBuffer") > 0 {
            let oldSteps = UserDefaults.standard.double(forKey: "AdStepsBuffer")
            self.adWaterLevel = min(1.0, oldSteps * (0.25 / 10000.0))
            self.lastAdUpdate = Date()
            UserDefaults.standard.set(0.0, forKey: "AdStepsBuffer")
        }

        // One-time migration for users upgrading from a version without LastFillLevel/LastFillDate.
        // Seeds the new keys from the existing midnight checkpoint so the projection block below
        // fires on first launch after upgrade instead of falling through to the 1.0 default.
        if UserDefaults.standard.object(forKey: "LastFillDate") == nil,
           let checkpointDate = UserDefaults.standard.object(forKey: "CheckpointDate") as? Date {
            let checkpointLevel = UserDefaults.standard.double(forKey: "CheckpointWaterLevel")
            UserDefaults.standard.set(checkpointLevel, forKey: "LastFillLevel")
            UserDefaults.standard.set(checkpointDate, forKey: "LastFillDate")
        }

        // Project a safe initial water level from the last known fill state.
        // This prevents the UI from briefly showing an inflated level (default 1.0)
        // before HealthKit data arrives. runSimulation will overwrite with the accurate value.
        if let savedDate = UserDefaults.standard.object(forKey: "LastFillDate") as? Date,
           UserDefaults.standard.object(forKey: "LastFillLevel") != nil {
            lastKnownFillDate  = savedDate
            lastKnownFillLevel = UserDefaults.standard.double(forKey: "LastFillLevel")

            let hoursSinceSaved = max(0, Date().timeIntervalSince(savedDate) / 3600.0)
            let estimated = max(0.0, lastKnownFillLevel - hoursSinceSaved * 0.01)

            // Back-calculate waterLevelAtMidnight so calculateFillPercentage yields `estimated`
            // (gain = 0 assumed until HealthKit data arrives — conservative underestimate).
            let hoursSinceMidnight = Date().timeIntervalSince(Calendar.current.startOfDay(for: Date())) / 3600.0
            waterLevelAtMidnight = estimated + hoursSinceMidnight * 0.01
        }

        // Load runSimulation checkpoint (used by runSimulation to skip replaying old days)
        if let savedDate = UserDefaults.standard.object(forKey: "CheckpointDate") as? Date {
            self.checkpointDate = savedDate
            self.checkpointWaterLevel = UserDefaults.standard.double(forKey: "CheckpointWaterLevel")
        }

        // Load persisted streak
        self.currentStreak = UserDefaults.standard.integer(forKey: "CurrentStreak")
        
        // Every second, we recalculate the live fill percentage (incorporating the 1%/hour drain)
        timer = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect().sink { [weak self] _ in
            self?.calculateFillPercentage()
        }
    }
    
    private func loadGoalHistory() {
        if let data = UserDefaults.standard.data(forKey: "GoalHistory"),
           let decoded = try? JSONDecoder().decode([StepGoalRecord].self, from: data) {
            goalHistory = decoded
        }
        if goalHistory.isEmpty {
            goalHistory = [StepGoalRecord(date: getStartDate(), goal: 10000.0)]
            saveGoalHistory()
        }
        currentStepGoal = goalHistory.last?.goal ?? 10000.0
    }
    
    private func saveGoalHistory() {
        if let encoded = try? JSONEncoder().encode(goalHistory) {
            UserDefaults.standard.set(encoded, forKey: "GoalHistory")
        }
    }
    
    func changeGoal(newGoal: Double) {
        guard newGoal != currentStepGoal else { return }
        currentStepGoal = newGoal
        goalHistory.append(StepGoalRecord(date: Date(), goal: newGoal))
        saveGoalHistory()
        calculateFillPercentage()
    }
    
    func addAdRefill() {
        // Calculate current ad contribution after its own drain
        let now = Date()
        let elapsed = now.timeIntervalSince(lastAdUpdate) / 3600.0
        let currentAd = max(0, adWaterLevel - elapsed * 0.01)
        
        // Add 10% water level and update timestamp
        adWaterLevel = min(1.0, currentAd + 0.1)
        lastAdUpdate = now
        
        // Persist
        UserDefaults.standard.set(adWaterLevel, forKey: "AdWaterLevel")
        UserDefaults.standard.set(now, forKey: "LastAdUpdate")

        #if DEBUG
        if debugModeEnabled {
            debugFillPercentage = min(1.0, debugFillPercentage + 0.1)
        }
        #endif

        logger.info("Successfully refilled tank with 10% water from Ad!")
        
        // Force calculation
        calculateFillPercentage()
    }
    
    func getStartDate() -> Date {
        if let stored = UserDefaults.standard.object(forKey: "TankStartDate") as? Date {
            return stored
        } else {
            let now = Date()
            UserDefaults.standard.set(now, forKey: "TankStartDate")
            return now
        }
    }
    
    /// Paid rescue: adds 10% water and revives the tank without wiping inventory, awards, or streak.
    func rescueTank() {
        let now = Date()
        let elapsed = now.timeIntervalSince(lastAdUpdate) / 3600.0
        let currentAd = max(0, adWaterLevel - elapsed * 0.01)
        
        adWaterLevel = min(1.0, currentAd + 0.1)
        lastAdUpdate = now
        UserDefaults.standard.set(adWaterLevel, forKey: "AdWaterLevel")
        UserDefaults.standard.set(now, forKey: "LastAdUpdate")

        #if DEBUG
        if debugModeEnabled {
            debugFillPercentage = min(1.0, debugFillPercentage + 0.1)
        }
        #endif

        calculateFillPercentage()
        logger.info("Tank rescued via purchase — added 10% water.")
    }

    func resetGame() {
        let now = Date()
        UserDefaults.standard.set(now, forKey: "TankStartDate")
        totalSteps = 0
        adWaterLevel = 0
        UserDefaults.standard.set(0.0, forKey: "AdWaterLevel")

        #if DEBUG
        if debugModeEnabled {
            debugFillPercentage = 1.0
        }
        #endif

        fetchSteps()
    }

    #if DEBUG
    func startAppStoreDemoSequence() {
        self.debugModeEnabled = true
        self.debugFillPercentage = 0.1
        self.debugStepOverrideEnabled = true
        self.debugStepOverride = 500
        self.calculateFillPercentage()
        
        // Wait 10 seconds, then interpolate to 100% and 10000 steps over 20 seconds
        DispatchQueue.main.asyncAfter(deadline: .now() + 10.0) {
            let duration: TimeInterval = 25.0
            let fps: Int = 60
            let totalFrames = Int(duration * Double(fps))
            let interval = duration / Double(totalFrames)
            var currentFrame = 0
            
            Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { timer in
                currentFrame += 1
                let progress = Double(currentFrame) / Double(totalFrames)
                
                // Ease In-Out interpolation for smoothness
                let easeProgress = progress < 0.5 ? 2 * progress * progress : 1 - pow(-2 * progress + 2, 2) / 2
                
                self.debugFillPercentage = 0.05 + (0.95 * easeProgress)
                self.debugStepOverride = 500 + (9500 * easeProgress)
                self.calculateFillPercentage()
                
                if currentFrame >= totalFrames {
                    timer.invalidate()
                }
            }
        }
    }
    #endif

    /// Wipes all game state and re-triggers onboarding. Called on game over.
    func fullReset() {
        // Reset health/tank state
        let now = Date()
        UserDefaults.standard.set(now, forKey: "TankStartDate")
        totalSteps = 0
        adWaterLevel = 0
        lastAdUpdate = .distantPast
        checkpointWaterLevel = 1.0
        checkpointDate = .distantPast
        currentStreak = 0
        goalHistory = [StepGoalRecord(date: now, goal: 10000.0)]
        currentStepGoal = 10000.0
        saveGoalHistory()
        UserDefaults.standard.set(0.0, forKey: "AdWaterLevel")
        UserDefaults.standard.removeObject(forKey: "LastAdUpdate")
        UserDefaults.standard.set(1.0, forKey: "CheckpointWaterLevel")
        UserDefaults.standard.removeObject(forKey: "CheckpointDate")
        UserDefaults.standard.set(0, forKey: "CurrentStreak")

        // Reset inventory — start with goldfish only, then restore any previously purchased bundles
        let inventory = InventoryManager.shared
        inventory.unlockedItemIds = ["fish_goldfish"]
        inventory.equippedFishIds = ["fish_goldfish"]
        inventory.equippedDecorIds = []
        UserDefaults.standard.set(["fish_goldfish"], forKey: "equippedFishes")
        UserDefaults.standard.set([], forKey: "equippedDecorList")

        // Re-unlock items from previously purchased bundles (purchasedBundleIds is intentionally not cleared)
        for bundleId in inventory.purchasedBundleIds {
            if let bundle = inventory.allBundles.first(where: { $0.id == bundleId }) {
                for itemId in bundle.itemIds { inventory.unlockedItemIds.insert(itemId) }
            }
        }
        UserDefaults.standard.set(Array(inventory.unlockedItemIds), forKey: "unlockedItemIds")

        // Reset awards
        let awards = AwardsManager.shared
        awards.unlockedIds = []
        awards.pendingCelebrationIds = []
        UserDefaults.standard.set([], forKey: "unlockedAwards")
        UserDefaults.standard.set([], forKey: "pendingCelebrations")

        // Re-trigger onboarding
        UserDefaults.standard.set(false, forKey: "hasSeenOnboarding")

        #if DEBUG
        if debugModeEnabled {
            debugFillPercentage = 1.0
        }
        #endif

        fetchSteps()
    }

    func requestAuthorization(completion: ((Bool) -> Void)? = nil) {
        logger.info("Initializing HealthKit authorization...")

        guard HKHealthStore.isHealthDataAvailable() else {
            logger.error("HKHealthStore is NOT available on this device!")
            DispatchQueue.main.async { 
                self.permissionBlocked = true 
                completion?(false)
            }
            return
        }
        
        guard let stepType = HKObjectType.quantityType(forIdentifier: .stepCount) else { 
            completion?(false)
            return 
        }
        
        healthStore.requestAuthorization(toShare: [], read: [stepType]) { success, error in
            DispatchQueue.main.async {
                if let error = error {
                    self.logger.error("Error heavily requesting HKAuth: \(error.localizedDescription)")
                }
                
                if success {
                    self.logger.info("HKAuth flow successful!")
                } else {
                    self.logger.warning("HKAuth flow returned false! Blocking permission.")
                    self.permissionBlocked = true
                }
                completion?(success)
            }
        }
    }
    
    private func startTracking() {
        // HealthKit intentionally hides read authorization status to protect user privacy —
        // we cannot check whether the user granted or denied read access. We proceed and let
        // fetchSteps return 0 if access was denied; the tank will drain naturally.
        DispatchQueue.main.async { self.permissionBlocked = false }
        
        fetchSteps()
        
        // Setup observer query for background updates
        logger.debug("Executing persistent HKObserverQuery and Background Delivery setup...")
        guard let stepType = HKObjectType.quantityType(forIdentifier: .stepCount) else { return }
        let query = HKObserverQuery(sampleType: stepType, predicate: nil) { [weak self] _, completionHandler, error in
            guard let self = self else { 
                completionHandler()
                return 
            }
            if let error = error {
                self.logger.error("HKObserverQuery error: \(error.localizedDescription)")
                completionHandler()
            } else {
                self.logger.info("Background step update hook triggered by HealthKit!")
                self.performBackgroundRefresh {
                    completionHandler()
                }
            }
        }
        healthStore.execute(query)
        healthStore.enableBackgroundDelivery(for: stepType, frequency: .hourly) { _, _ in }
    }
    
    func refreshSteps() { fetchSteps() }

    private func fetchSteps() {
        guard let stepType = HKObjectType.quantityType(forIdentifier: .stepCount) else { return }
        
        // We still fetch full history periodically to ensure self-correction and streak accuracy.
        // However, runSimulation will use our checkpoint to speed up processing.
        fetchDailyStepHistory { [weak self] records in
            guard let self = self else { return }
            self.runSimulation(records: records)
            
            // Fetch today's steps specifically for the live UI
            let calendar = Calendar.current
            let startOfDay = calendar.startOfDay(for: Date())
            let todayPredicate = HKQuery.predicateForSamples(withStart: startOfDay, end: Date(), options: .strictStartDate)
            
            let todayQuery = HKStatisticsQuery(quantityType: stepType, quantitySamplePredicate: todayPredicate, options: .cumulativeSum) { _, result, error in
                if let error = error {
                    self.logger.error("HealthKit today steps fetch failed: \(error.localizedDescription)")
                    return
                }
                let stepsToday = result?.sumQuantity()?.doubleValue(for: HKUnit.count()) ?? 0
                
                DispatchQueue.main.async {
                    self.logger.debug("Successfully tracked exactly \(Int(stepsToday)) steps for today.")
                    self.todaySteps = stepsToday
                    NotificationManager.shared.triggerGoalNotificationIfNeeded(todaySteps: stepsToday, dailyGoal: self.currentStepGoal)
                    self.calculateFillPercentage()
                    self.calculateStreak()
                    NotificationManager.shared.scheduleMorningReminder(fillPercentage: self.fillPercentage, stepGoal: self.currentStepGoal)
                    self.persistFillLevel()
                }
            }
            self.healthStore.execute(todayQuery)
        }
    }
    
    // MARK: - Widget Data

    private var activityManager: CMMotionActivityManager?
    private var lastWidgetReload: Date = .distantPast

    func persistFillLevel() {
        guard fillPercentage > 0 else { return }
        UserDefaults.standard.set(fillPercentage, forKey: "LastFillLevel")
        UserDefaults.standard.set(Date(),          forKey: "LastFillDate")
    }

    private func writeWidgetData() {
        let defaults = UserDefaults(suiteName: "group.com.henrychipman.Fish-Steps")
        defaults?.set(fillPercentage,  forKey: "widget_fillPercentage")
        defaults?.set(todaySteps,      forKey: "widget_todaySteps")
        defaults?.set(currentStepGoal, forKey: "widget_stepGoal")
        defaults?.set(currentStreak,   forKey: "widget_streak")
        defaults?.set(isDead,          forKey: "widget_isDead")

        // Throttle timeline reloads to at most once per minute
        if Date().timeIntervalSince(lastWidgetReload) > 60 {
            lastWidgetReload = Date()
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    private func calculateFillPercentage() {
        #if DEBUG
        if debugModeEnabled {
            fillPercentage = debugFillPercentage
            isDead = (fillPercentage <= 0.0)
            let percentInt = Int(fillPercentage * 100)
            self.stepsText = "Water Level: \(percentInt)%\nToday: \(Int(todaySteps)) / \(Int(currentStepGoal)) [DEBUG]"
            NotificationManager.shared.scheduleDrainNotifications(fillPercentage: fillPercentage)
            writeWidgetData()
            return
        }
        #endif
        
        let now = Date()
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: now)
        let hoursPassed = now.timeIntervalSince(startOfToday) / 3600.0
        
        // 1. Calculate main tank drain/gain
        let drain = hoursPassed * 0.01
        let gain = (todaySteps / currentStepGoal) * 0.25
        
        // 2. Calculate ad buffer contribution (drains at 1% per hour too)
        let adElapsed = now.timeIntervalSince(lastAdUpdate) / 3600.0
        let adContribution = max(0, adWaterLevel - adElapsed * 0.01)
        
        // 3. Final Level
        let dailyLevel = waterLevelAtMidnight - drain + gain + adContribution
        fillPercentage = max(0, min(1.0, dailyLevel))
        isDead = (fillPercentage <= 0.0)
        
        // Update display labels 
        let percentInt = Int(fillPercentage * 100)
        self.stepsText = "Water Level: \(percentInt)%\nToday: \(Int(todaySteps)) / \(Int(currentStepGoal))"

        writeWidgetData()
        NotificationManager.shared.scheduleDrainNotifications(fillPercentage: fillPercentage)
    }

    private func runSimulation(records: [DailyStepRecord]) {
        // Start from checkpoint if valid and within range
        var currentWater: Double = 1.0
        var simulationStartDate = getStartDate()

        if checkpointDate > .distantPast && checkpointDate >= simulationStartDate {
            currentWater = checkpointWaterLevel
            simulationStartDate = checkpointDate
        }

        // Sort chronologically (oldest first)
        let sorted = records.sorted { $0.date < $1.date }
        
        for record in sorted {
            // Skip days already accounted for in the checkpoint
            if record.date < simulationStartDate { continue }
            // Skip today; it's handled live in calculateFillPercentage
            if Calendar.current.isDateInToday(record.date) { continue }
            
            let gain = (record.steps / record.goal) * 0.25
            let drain = 0.24 // 24 hours * 1%
            
            currentWater = max(0, min(1.0, currentWater - drain + gain))
        }
        
        self.waterLevelAtMidnight = currentWater
        
        // Save new checkpoint (Level at START of today)
        let startOfToday = Calendar.current.startOfDay(for: Date())
        self.checkpointWaterLevel = currentWater
        self.checkpointDate = startOfToday
        
        UserDefaults.standard.set(currentWater, forKey: "CheckpointWaterLevel")
        UserDefaults.standard.set(startOfToday, forKey: "CheckpointDate")
        
        self.logger.info("Simulation complete. Water at midnight: \(Int(currentWater * 100))%")
        
        // Update all-time total steps for awards (summed from records)
        let total = records.reduce(0.0) { $0 + $1.steps }
        DispatchQueue.main.async {
            self.totalSteps = total
            AwardsManager.shared.evaluateMilestones(totalSteps: total, currentStreak: self.currentStreak)
        }
    }

    // MARK: - Live Step Counting (CMPedometer)

    func requestMotionAuthorization(completion: @escaping (Bool) -> Void) {
        if CMMotionActivityManager.isActivityAvailable() {
            // Prefer CMMotionActivityManager — triggers the permission dialog and fires the
            // callback only after the user responds (or immediately if already decided).
            activityManager = CMMotionActivityManager()
            let today = Date()
            activityManager?.queryActivityStarting(from: today, to: today, to: OperationQueue.main) { [weak self] _, error in
                if let error = error {
                    self?.logger.error("Motion query failed: \(error.localizedDescription)")
                }
                DispatchQueue.main.async { completion(CMMotionActivityManager.authorizationStatus() == .authorized) }
            }
        } else if CMPedometer.isStepCountingAvailable() {
            // Fallback for devices where CMMotionActivityManager isn't available.
            let end = Date()
            let start = Calendar.current.startOfDay(for: end)
            pedometer.queryPedometerData(from: start, to: end) { [weak self] _, error in
                if let error = error {
                    self?.logger.error("Pedometer query failed: \(error.localizedDescription)")
                }
                DispatchQueue.main.async { completion(CMPedometer.authorizationStatus() == .authorized) }
            }
        } else {
            completion(false)
        }
    }

    func startLivePedometer() {
        guard CMPedometer.isStepCountingAvailable() else { return }
        let startOfDay = Calendar.current.startOfDay(for: Date())
        pedometer.startUpdates(from: startOfDay) { [weak self] data, error in
            guard let self = self, let data = data, error == nil else { return }
            DispatchQueue.main.async {
                self.todaySteps = data.numberOfSteps.doubleValue
                NotificationManager.shared.triggerGoalNotificationIfNeeded(
                    todaySteps: self.todaySteps,
                    dailyGoal: self.currentStepGoal
                )
                self.calculateFillPercentage()
            }
        }
        logger.info("CMPedometer live step tracking started.")
    }

    func stopLivePedometer() {
        pedometer.stopUpdates()
        logger.info("CMPedometer live step tracking stopped.")
    }

    // MARK: - Background Refresh (BGTaskScheduler)

    func performBackgroundRefresh(completion: @escaping () -> Void) {
        guard HKObjectType.quantityType(forIdentifier: .stepCount) != nil else {
            completion(); return
        }

        let group = DispatchGroup()

        // Fetch history to run simulation
        group.enter()
        fetchDailyStepHistory { [weak self] records in
            self?.runSimulation(records: records)
            group.leave()
        }

        // Fetch today's steps specifically
        group.enter()
        guard let stepType = HKObjectType.quantityType(forIdentifier: .stepCount) else { group.leave(); completion(); return }
        let startOfDay = Calendar.current.startOfDay(for: Date())
        let todayPredicate = HKQuery.predicateForSamples(withStart: startOfDay, end: Date(), options: .strictStartDate)
        let todayQuery = HKStatisticsQuery(quantityType: stepType, quantitySamplePredicate: todayPredicate, options: .cumulativeSum) { _, result, error in
            if let error = error {
                self.logger.error("BG HealthKit today steps fetch failed: \(error.localizedDescription)")
                group.leave()
                return
            }
            let steps = result?.sumQuantity()?.doubleValue(for: .count()) ?? 0
            DispatchQueue.main.async {
                self.todaySteps = steps
                NotificationManager.shared.triggerGoalNotificationIfNeeded(todaySteps: steps, dailyGoal: self.currentStepGoal)
                group.leave()
            }
        }
        healthStore.execute(todayQuery)

        group.notify(queue: .main) {
            self.calculateFillPercentage()
            self.calculateStreak()
            NotificationManager.shared.scheduleMorningReminder(fillPercentage: self.fillPercentage, stepGoal: self.currentStepGoal)
            self.logger.info("Background refresh complete. Tank: \(Int(self.fillPercentage * 100))%")
            completion()
        }
    }

    // MARK: - Streak Calculation

    private func calculateStreak() {
        fetchDailyStepHistory { [weak self] records in
            guard let self = self else { return }
            let calendar = Calendar.current
            var streak = 0
            var expectedDate = calendar.startOfDay(for: Date())

            for record in records {
                let recordDate = calendar.startOfDay(for: record.date)

                // Days must be consecutive (no gaps)
                if recordDate != expectedDate { break }

                // Day must have met its goal
                if record.steps < record.goal {
                    if calendar.isDateInToday(recordDate) {
                        // Today's goal isn't met yet, but it doesn't break yesterday's streak.
                        expectedDate = calendar.date(byAdding: .day, value: -1, to: expectedDate)!
                        continue
                    } else {
                        break
                    }
                }

                streak += 1
                expectedDate = calendar.date(byAdding: .day, value: -1, to: expectedDate)!
            }

            #if DEBUG
            if self.debugModeEnabled && self.debugStreakOverrideEnabled {
                streak = self.debugStreakOverride
            }
            #endif

            self.currentStreak = streak
            UserDefaults.standard.set(streak, forKey: "CurrentStreak")
            AwardsManager.shared.evaluateMilestones(totalSteps: self.totalSteps, currentStreak: streak)
            self.logger.debug("Streak recalculated: \(streak) day(s)")
        }
    }

    // MARK: - Daily Step History (for Step Progress View)

    func fetchDailyStepHistory(completion: @escaping ([DailyStepRecord]) -> Void) {
        #if DEBUG
        if debugModeEnabled && debugMockHistoryEnabled {
            var mockRecords: [DailyStepRecord] = []
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: Date())
            let goal = currentStepGoal
            
            for i in 0..<10 {
                let date = calendar.date(byAdding: .day, value: -i, to: today)!
                let steps: Double
                switch i {
                case 0: steps = goal * 0.85 // Today (still tracking)
                case 1: steps = goal * 1.15
                case 2: steps = goal * 1.02
                case 3: steps = goal * 1.25
                case 4: steps = goal * 1.50
                case 5: steps = goal * 1.05 // Barely made it
                case 6: steps = goal * 1.10
                case 7: steps = goal * 1.35
                case 8: steps = goal * 1.00 // Exactly on goal
                case 9: steps = goal * 1.20
                default: steps = goal * 1.10
                }
                mockRecords.append(DailyStepRecord(date: date, steps: steps, goal: goal))
            }
            DispatchQueue.main.async { completion(mockRecords) }
            return
        }
        #endif

        guard let stepType = HKObjectType.quantityType(forIdentifier: .stepCount) else {
            completion([]); return
        }

        let calendar = Calendar.current
        let startDate = calendar.startOfDay(for: getStartDate())
        let endDate = Date()
        let interval = DateComponents(day: 1)

        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate, options: .strictStartDate)
        
        let query = HKStatisticsCollectionQuery(
            quantityType: stepType,
            quantitySamplePredicate: predicate,
            options: .cumulativeSum,
            anchorDate: startDate,
            intervalComponents: interval
        )

        query.initialResultsHandler = { [weak self] _, results, error in
            guard let self = self, let results = results, error == nil else {
                DispatchQueue.main.async { completion([]) }
                return
            }

            var records: [DailyStepRecord] = []
            results.enumerateStatistics(from: startDate, to: endDate) { stats, _ in
                let steps = stats.sumQuantity()?.doubleValue(for: .count()) ?? 0
                let goal = self.goalForDate(stats.startDate)
                records.append(DailyStepRecord(date: stats.startDate, steps: steps, goal: goal))
            }

            DispatchQueue.main.async { completion(records.reversed()) }
        }

        healthStore.execute(query)
    }

    private func goalForDate(_ date: Date) -> Double {
        let sorted = goalHistory.sorted { $0.date < $1.date }
        var active = goalHistory.first?.goal ?? 10000.0
        for record in sorted where record.date <= date {
            active = record.goal
        }
        return active
    }
}
