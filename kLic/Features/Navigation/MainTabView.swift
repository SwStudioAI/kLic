//
//  MainTabView.swift
//  kLic
//
//  Main navigation with TabView
//

import SwiftUI

enum Tab: Int, CaseIterable {
    case home
    case reels
    case create
    case friends
    case profile
    
    var icon: String {
        switch self {
        case .home: return "house"
        case .reels: return "play.square"
        case .create: return "plus.square"
        case .friends: return "person.2"
        case .profile: return "person"
        }
    }
    
    var selectedIcon: String {
        switch self {
        case .home: return "house.fill"
        case .reels: return "play.square.fill"
        case .create: return "plus.square.fill"
        case .friends: return "person.2.fill"
        case .profile: return "person.fill"
        }
    }
    
    var title: String {
        switch self {
        case .home: return "Home"
        case .reels: return "Reels"
        case .create: return "Create"
        case .friends: return "Friends"
        case .profile: return "Profile"
        }
    }
}

struct MainTabView: View {
    @State private var selectedTab: Tab = .home
    @State private var showCamera = false
    
    // Track if Reels tab is active for UI optimization
    private var isReelsActive: Bool {
        selectedTab == .reels
    }
    
    var body: some View {
        ZStack(alignment: .bottom) {
            // Content
            TabView(selection: $selectedTab) {
                HomeView()
                    .tag(Tab.home)
                
                ReelsView()
                    .tag(Tab.reels)
                
                // Empty view for create tab (handled by sheet)
                Color.clear
                    .tag(Tab.create)
                
                FriendsView()
                    .tag(Tab.friends)
                
                ProfileView()
                    .tag(Tab.profile)
            }
            .tabViewStyle(.automatic)
            .toolbar(.hidden, for: .tabBar)
            
            // Custom Tab Bar
            customTabBar
        }
        .onChange(of: selectedTab) { oldValue, newValue in
            if newValue == .create {
                // Reset to previous tab and show sheet
                selectedTab = oldValue
                showCamera = true
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraView()
        }
    }
    
    // MARK: - Custom Tab Bar
    
    private var customTabBar: some View {
        HStack {
            ForEach(Tab.allCases, id: \.self) { tab in
                Spacer()
                
                tabButton(for: tab)
                
                Spacer()
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(
            Group {
                if isReelsActive {
                    // Transparent gradient for Reels
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.7), .black.opacity(0.9)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                } else {
                    Color(.systemBackground)
                }
            }
        )
    }
    
    @ViewBuilder
    private func tabButton(for tab: Tab) -> some View {
        Button {
            if tab == .create {
                showCamera = true
            } else {
                withAnimation(.easeInOut(duration: 0.2)) {
                    selectedTab = tab
                }
            }
        } label: {
            VStack(spacing: 4) {
                if tab == .create {
                    // Special create button
                    ZStack {
                        RoundedRectangle(cornerRadius: 10)
                            .fill(
                                LinearGradient(
                                    colors: [.pink, .purple],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 48, height: 34)
                        
                        Image(systemName: "plus")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(.white)
                    }
                } else {
                    Image(systemName: selectedTab == tab ? tab.selectedIcon : tab.icon)
                        .font(.system(size: 24))
                        .foregroundColor(tabColor(for: tab))
                        .symbolRenderingMode(.hierarchical)
                }
                
                if tab != .create {
                    Text(tab.title)
                        .font(.system(size: 10, weight: selectedTab == tab ? .semibold : .regular))
                        .foregroundColor(tabColor(for: tab))
                }
            }
            .frame(minWidth: 60)
        }
        .buttonStyle(.plain)
    }
    
    private func tabColor(for tab: Tab) -> Color {
        if isReelsActive {
            return selectedTab == tab ? .white : .white.opacity(0.6)
        }
        return selectedTab == tab ? .primary : .secondary
    }
}
// MARK: - Create Content View

struct CreateContentView: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 30) {
                Text("Create New Content")
                    .font(.title.bold())
                
                VStack(spacing: 16) {
                    createOption(
                        icon: "video.fill",
                        title: "Record Reel",
                        subtitle: "Create a short video",
                        color: .pink
                    )
                    
                    createOption(
                        icon: "photo.fill",
                        title: "Upload Media",
                        subtitle: "Share photos or videos",
                        color: .purple
                    )
                    
                    createOption(
                        icon: "text.bubble.fill",
                        title: "Write Post",
                        subtitle: "Share your thoughts",
                        color: .blue
                    )
                }
                .padding(.horizontal)
                
                Spacer()
            }
            .padding(.top, 40)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .foregroundColor(.primary)
                    }
                }
            }
        }
    }
    
    private func createOption(icon: String, title: String, subtitle: String, color: Color) -> some View {
        Button {
            // TODO: Handle option
        } label: {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.system(size: 24))
                    .foregroundColor(.white)
                    .frame(width: 56, height: 56)
                    .background(color)
                    .cornerRadius(12)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                        .foregroundColor(.primary)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .foregroundColor(.secondary)
            }
            .padding()
            .background(Color(.secondarySystemBackground))
            .cornerRadius(16)
        }
    }
}

// MARK: - Preview

#Preview {
    MainTabView()
}
