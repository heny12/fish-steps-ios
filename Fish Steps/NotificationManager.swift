import Foundation
import UserNotifications
import os

class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()
    private let logger = Logger(subsystem: "com.fishsteps.app", category: "Notifications")

    // Throttle drain rescheduling to at most once every 5 minutes
    private var lastDrainScheduleTime: Date = .distantPast

    override private init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func requestAuthorization(completion: @escaping (Bool) -> Void) {
        logger.debug("Dispatching UNUserNotificationCenter request...")
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, error in
            if let error = error {
                self.logger.error("Error requesting UNUserNotificationCenter Auth: \(error.localizedDescription)")
            } else {
                self.logger.info("Push Notification flow returned success! granted=\(granted)")
            }
            DispatchQueue.main.async {
                completion(granted)
            }
        }
    }

    // MARK: - Morning Reminder

    /// Schedules (or reschedules) the 8 AM daily reminder with projected tank state at firing time.
    func scheduleMorningReminder(fillPercentage: Double, stepGoal: Double) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["morning_reminder"])

        let isEnabled = UserDefaults.standard.object(forKey: "notificationsEnabled") as? Bool ?? true
        guard isEnabled else { return }

        // Project the water level at the next 8 AM (1%/hour drain, assume no overnight steps).
        let now = Date()
        let cal = Calendar.current
        let hour = cal.component(.hour, from: now)
        let minute = cal.component(.minute, from: now)
        let hoursUntilNext8AM = hour < 8
            ? Double(8 - hour) - Double(minute) / 60.0
            : Double(24 - hour + 8) - Double(minute) / 60.0
        let projectedFill = max(0, fillPercentage - hoursUntilNext8AM * 0.01)

        let percentInt = Int(projectedFill * 100)
        let goalFormatted = Int(stepGoal).formatted()
        let body: String
        switch projectedFill {
        case 0.8...:
            body = "Your tank is \(percentInt)% full — your fish thank you! Hit your \(goalFormatted) step goal to keep your tank filled."
        case 0.5...:
            body = "Your tank is \(percentInt)% full. Walk your \(goalFormatted) steps today to keep your fish happy!"
        case 0.2...:
            body = "Your tank is at \(percentInt)% water level. Get those \(goalFormatted) steps in to fill it back up!"
        default:
            body = "Your tank is critically low at \(percentInt)%! Your fish are counting on you to walk your \(goalFormatted) steps."
        }

        let content = UNMutableNotificationContent()
        content.title = "Good Morning!"
        content.body = body
        content.sound = .default

        var components = DateComponents()
        components.hour = 8
        components.minute = 0
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)

        let request = UNNotificationRequest(identifier: "morning_reminder", content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                self.logger.error("Failed to schedule morning reminder: \(error.localizedDescription)")
            } else {
                self.logger.info("Morning reminder scheduled at 8 AM (tank: \(percentInt)%)")
            }
        }
    }

    // MARK: - Drain Notifications

    func scheduleDrainNotifications(fillPercentage: Double) {
        // Throttle — rescheduling every second is wasteful and fills the notification queue
        let now = Date()
        guard now.timeIntervalSince(lastDrainScheduleTime) >= 300 else { return }
        lastDrainScheduleTime = now

        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: ["tank_50", "tank_20", "tank_5", "tank_empty"]
        )

        let isEnabled = UserDefaults.standard.object(forKey: "notificationsEnabled") as? Bool ?? true
        guard isEnabled else {
            logger.warning("Aborting scheduleDrainNotifications: notifications disabled by user.")
            return
        }

        // Seconds until each water level threshold (based on 1% per hour drain)
        // Percentage delta * 360,000 seconds (100 hours for 100%)
        let rem50 = fillPercentage - 0.5
        let rem20 = fillPercentage - 0.2
        let rem5  = fillPercentage - 0.05
        let rem0  = fillPercentage

        func schedule(identifier: String, title: String, body: String, percentRemaining: Double) {
            guard percentRemaining > 0 else { return }
            let secondsUntil = percentRemaining * 360000.0
            guard secondsUntil > 60 else { return } // skip if already basically there

            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default

            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: secondsUntil, repeats: false)
            let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
            UNUserNotificationCenter.current().add(request)
        }

        schedule(
            identifier: "tank_50",
            title: "Tank Half Empty",
            body: "Your fish tank is at 50% water. Time for a walk to top it up!",
            percentRemaining: rem50
        )
        schedule(
            identifier: "tank_20",
            title: "Fish in Danger!",
            body: "Your fish tank is at 20%. Take a walk to save your fish!",
            percentRemaining: rem20
        )
        schedule(
            identifier: "tank_5",
            title: "Critical Water Level!",
            body: "Your fish tank is almost empty — only 5% left. Walk NOW!",
            percentRemaining: rem5
        )
        schedule(
            identifier: "tank_empty",
            title: "Game Over",
            body: "Your tank just dried up... Your fish didn't make it.",
            percentRemaining: rem0
        )

        logger.debug("Drain notifications rescheduled for level \(Int(fillPercentage * 100))%")
    }


    // MARK: - Goal & Award Notifications

    func triggerGoalNotificationIfNeeded(todaySteps: Double, dailyGoal: Double) {
        let isEnabled = UserDefaults.standard.object(forKey: "notificationsEnabled") as? Bool ?? true
        guard isEnabled else { return }

        guard todaySteps >= dailyGoal else { return }

        // Yield precedence to an Award milestone triggered in the last 60 seconds
        let lastAwardTime = UserDefaults.standard.double(forKey: "lastAwardTriggerTimestamp")
        guard Date().timeIntervalSince1970 - lastAwardTime > 60 else {
            logger.info("Goal notification suppressed — Award milestone took precedence.")
            return
        }

        let hour = Calendar.current.component(.hour, from: Date())
        guard hour >= 8 && hour < 22 else {
            logger.debug("Goal notification suppressed — quiet hours (\(hour):00).")
            return
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let todayString = formatter.string(from: Date())

        let lastDate = UserDefaults.standard.string(forKey: "lastGoalNotificationDate")
        guard lastDate != todayString else { return }
        UserDefaults.standard.set(todayString, forKey: "lastGoalNotificationDate")
        AnalyticsManager.dailyGoalAchieved()

        let content = UNMutableNotificationContent()
        content.title = "Target Reached!"
        content.body = "You hit your \(Int(dailyGoal).formatted()) steps for today! Your fish is thriving."
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let request = UNNotificationRequest(identifier: "goal_reached", content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)

        // Celebratory haptic when step goal is hit
        DispatchQueue.main.async { Haptics.goalReached() }
    }

    func triggerAwardNotification(award: Award) {
        let isEnabled = UserDefaults.standard.object(forKey: "notificationsEnabled") as? Bool ?? true
        guard isEnabled else { return }

        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "lastAwardTriggerTimestamp")

        let progressText: String
        switch award.achievementType {
        case .steps:    progressText = "\(Int(award.targetValue).formatted()) steps"
        case .distance: progressText = String(format: "%.1f miles walked", award.targetValue)
        case .streak:   progressText = "\(Int(award.targetValue))-day streak"
        }

        let content = UNMutableNotificationContent()
        content.title = "Achievement Unlocked: \(award.title)!"
        content.body = "You hit a \(progressText)! \(award.prizeDescription)."
        content.sound = .default

        logger.info("Pushing Award Milestone notification: \(award.title)")
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let request = UNNotificationRequest(identifier: "award_\(award.id)", content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    // MARK: - Debug

    func triggerTestNotification() {
        let content = UNMutableNotificationContent()
        content.title = "Test Notification!"
        content.body = "The notification framework is hooked up and working."
        content.sound = .default

        logger.info("Pushing debug local notification...")
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5.0, repeats: false)
        let request = UNNotificationRequest(identifier: "debug_test", content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    // MARK: - UNUserNotificationCenterDelegate

    // Show notification banners even when the app is in the foreground
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        logger.debug("Foreground notification: \(notification.request.identifier)")
        completionHandler([.banner, .sound, .list])
    }
}
