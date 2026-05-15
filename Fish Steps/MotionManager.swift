import Foundation
import CoreMotion
import SwiftUI
import Combine

class MotionManager: ObservableObject {
    private var motionManager: CMMotionManager
    
    @Published var gravityX: Double = 0.0
    @Published var gravityY: Double = 0.0
    @Published var gravityZ: Double = 0.0
    
    init() {
        self.motionManager = CMMotionManager()
        self.motionManager.deviceMotionUpdateInterval = 1.0 / 60.0
    }

    func start() {
        guard motionManager.isDeviceMotionAvailable, !motionManager.isDeviceMotionActive else { return }
        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] (data, error) in
            guard let data = data else { return }

            // Using a simple low-pass filter to smooth the gravity changes
            let filterFactor = 0.1

            if let self = self {
                self.gravityX = (data.gravity.x * filterFactor) + (self.gravityX * (1.0 - filterFactor))
                self.gravityY = (data.gravity.y * filterFactor) + (self.gravityY * (1.0 - filterFactor))
                self.gravityZ = (data.gravity.z * filterFactor) + (self.gravityZ * (1.0 - filterFactor))
            }
        }
    }
    
    deinit {
        self.motionManager.stopDeviceMotionUpdates()
    }
}
