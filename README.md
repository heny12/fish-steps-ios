# 🐟 Fish Steps

[![Download on the App Store](https://tools.applemediaservices.com/api/badges/download-on-the-app-store/black/en-us?size=250x83&releaseDate=1712448000)](https://apps.apple.com/us/app/fish-steps/id6762403772)

**Fish Steps** is a gamified iOS pedometer application that transforms your daily movement into a thriving virtual aquarium. Built natively in Swift and SwiftUI, it leverages Apple's HealthKit to seamlessly sync your real-world steps to virtual water levels, rewarding you with new fish, decorations, and achievements along the way.

---

## 📱 Features
*   **HealthKit Integration:** Automatically syncs background step data to calculate progress seamlessly.
*   **Dynamic Aquarium Simulation:** A custom 2D physics engine that handles water levels, complex fish schooling behaviors, and specialized pathfinding.
*   **Progression System:** Users earn daily streak rewards and unlock rare items through a robust inventory and awards management system.
*   **Monetization:** Fully integrated with RevenueCat for seamless in-app purchases and AdMob for opt-in rewarded video ads.

## 🛠️ Architecture & Tech Stack
This application was built with a focus on clean, scalable architecture and performant background processing.

*   **UI Framework:** 100% SwiftUI with a responsive, interactive layout.
*   **Core Logic:** Modular state management using the `ObservableObject` pattern (`HealthManager`, `AwardsManager`, `InventoryManager`, `AdManager`) to cleanly separate business logic from view layers.
*   **Simulation Engine:** 
    *   `FishSimulation`: Implements boids-style flocking mechanics and perimeter-based pathfinding (ensuring bottom-feeders like crabs and plecos realistically stick to the tank floor and glass).
    *   `WaterSimulation`: An iterative, checkpoint-based algorithm that calculates water draining (1% per hour) over long offline periods, guaranteeing precision without relying on infinite loops.
*   **Background Tasks:** Robust `BGAppRefreshTask` implementation to keep the simulation alive and accurately mapped to the user's historical HealthKit data even when the app is suspended.

## 🔒 Note on this Showcase Repository
This repository serves as a **public portfolio showcase** of the application's architecture and code quality for professional review. 

*   **Intellectual Property:** All custom 2D graphical assets (`.imageset`) have been intentionally `.gitignore`d to protect proprietary Henhouse Labs art. 
*   **Security:** Production API keys (RevenueCat, AdMob) have been abstracted out of the tracked codebase into a local, ignored `Secrets.plist` file. 

*(If you clone this repo locally, it will compile, but you will need to supply your own `Secrets.plist` and placeholder images in the asset catalog for it to function fully).*

---
*Designed & Developed by Henhouse Labs LLC.*
