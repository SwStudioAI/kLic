//
//  kLicApp.swift
//  kLic
//
//  Created by Jorge Moises Pasato Cornejo on 1/27/26.
//

import SwiftUI

@main
struct kLicApp: App {
    // Initialize services on app launch
    init() {
        setupAppearance()
    }
    
    var body: some Scene {
        WindowGroup {
            CoordinatorView()
        }
    }
    
    // MARK: - Setup
    
    private func setupAppearance() {
        // Configure global navigation bar appearance
        let appearance = UINavigationBarAppearance()
        appearance.configureWithDefaultBackground()
        
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().compactAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
        
        // Configure tab bar appearance
        let tabBarAppearance = UITabBarAppearance()
        tabBarAppearance.configureWithDefaultBackground()
        
        UITabBar.appearance().standardAppearance = tabBarAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabBarAppearance
    }
}
