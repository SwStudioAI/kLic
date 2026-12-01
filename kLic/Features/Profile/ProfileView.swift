//
//  ProfileView.swift
//  kLic
//
//  User profile view
//

import SwiftUI
import Combine

struct ProfileView: View {
    @StateObject private var viewModel = ProfileViewModel()
    @State private var selectedTab: ProfileTab = .reels
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    // Profile header
                    profileHeader
                    
                    // Stats
                    statsSection
                    
                    // Bio
                    if let bio = viewModel.profile?.bio, !bio.isEmpty {
                        Text(bio)
                            .font(.subheadline)
                            .padding(.horizontal)
                            .padding(.top, 12)
                    }
                    
                    // Edit profile button
                    if viewModel.isOwnProfile {
                        Button {
                            // TODO: Edit profile
                        } label: {
                            Text("Edit Profile")
                                .font(.subheadline.bold())
                                .foregroundColor(.primary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(Color.gray.opacity(0.2))
                                .cornerRadius(8)
                        }
                        .padding(.horizontal)
                        .padding(.top, 16)
                    }
                    
                    // Content tabs
                    contentTabs
                    
                    // Content grid
                    contentGrid
                    
                    // Bottom padding for tab bar
                    Color.clear
                        .frame(height: 80)
                }
            }
            .navigationTitle(viewModel.profile?.username ?? "Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button {
                            // TODO: Share profile
                        } label: {
                            Label("Share Profile", systemImage: "square.and.arrow.up")
                        }
                        
                        Button {
                            // TODO: Settings
                        } label: {
                            Label("Settings", systemImage: "gear")
                        }
                        
                        Divider()
                        
                        Button(role: .destructive) {
                            AuthService.shared.logout()
                        } label: {
                            Label("Log Out", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    } label: {
                        Image(systemName: "line.3.horizontal")
                    }
                }
            }
            .refreshable {
                await viewModel.refresh()
            }
        }
        .task {
            await viewModel.loadProfile()
        }
        .onChange(of: selectedTab) { _, newTab in
            Task {
                await viewModel.loadContentForTab(newTab)
            }
        }
    }
    
    // MARK: - Subviews
    
    private var profileHeader: some View {
        VStack(spacing: 12) {
            // Avatar - load from URL
            if let avatarUrlString = viewModel.profile?.avatarUrl,
               let url = URL(string: avatarUrlString) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 100, height: 100)
                            .clipShape(Circle())
                    case .failure:
                        defaultAvatarView
                    case .empty:
                        ProgressView()
                            .frame(width: 100, height: 100)
                    @unknown default:
                        defaultAvatarView
                    }
                }
            } else {
                defaultAvatarView
            }
            
            // Name and username
            VStack(spacing: 4) {
                HStack(spacing: 4) {
                    Text(viewModel.profile?.displayName ?? "Loading...")
                        .font(.title2.bold())
                    
                    if viewModel.profile?.isVerified == true {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundColor(.blue)
                    }
                }
                
                Text("@\(viewModel.profile?.username ?? "")")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.top, 20)
    }
    
    private var defaultAvatarView: some View {
        Circle()
            .fill(Color.gray.opacity(0.3))
            .frame(width: 100, height: 100)
            .overlay(
                Image(systemName: "person.fill")
                    .font(.system(size: 40))
                    .foregroundColor(.gray)
            )
    }
    
    private var statsSection: some View {
        HStack(spacing: 40) {
            statItem(value: viewModel.profile?.postsCount ?? 0, label: "Posts")
            statItem(value: viewModel.profile?.followersCount ?? 0, label: "Followers")
            statItem(value: viewModel.profile?.followingCount ?? 0, label: "Following")
        }
        .padding(.top, 20)
    }
    
    private func statItem(value: Int, label: String) -> some View {
        VStack(spacing: 4) {
            Text(formatNumber(value))
                .font(.headline.bold())
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
    
    private var contentTabs: some View {
        HStack(spacing: 0) {
            ForEach(ProfileTab.allCases, id: \.self) { tab in
                Button {
                    withAnimation {
                        selectedTab = tab
                    }
                } label: {
                    VStack(spacing: 8) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 20))
                        
                        Rectangle()
                            .fill(selectedTab == tab ? Color.primary : Color.clear)
                            .frame(height: 2)
                    }
                    .foregroundColor(selectedTab == tab ? .primary : .secondary)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.top, 24)
    }
    
    private var contentGrid: some View {
        Group {
            if viewModel.isLoadingContent {
                ProgressView()
                    .frame(height: 200)
            } else if viewModel.currentReels.isEmpty {
                emptyStateView
            } else {
                reelsGrid
            }
        }
    }
    
    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Image(systemName: selectedTab.emptyIcon)
                .font(.system(size: 50))
                .foregroundColor(.gray)
            
            Text(selectedTab.emptyMessage)
                .font(.headline)
                .foregroundColor(.gray)
            
            if selectedTab == .reels && viewModel.isOwnProfile {
                Text("Share your first video!")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
        }
        .frame(height: 250)
        .frame(maxWidth: .infinity)
    }
    
    private var reelsGrid: some View {
        LazyVGrid(columns: [
            GridItem(.flexible(), spacing: 2),
            GridItem(.flexible(), spacing: 2),
            GridItem(.flexible(), spacing: 2)
        ], spacing: 2) {
            ForEach(viewModel.currentReels) { reel in
                ReelThumbnailView(reel: reel)
            }
        }
        .padding(.top, 2)
    }
    
    // MARK: - Helpers
    
    private func formatNumber(_ number: Int) -> String {
        if number >= 1_000_000 {
            return String(format: "%.1fM", Double(number) / 1_000_000)
        } else if number >= 1000 {
            return String(format: "%.1fK", Double(number) / 1000)
        }
        return "\(number)"
    }
}

// MARK: - Reel Thumbnail View

struct ReelThumbnailView: View {
    let reel: Reel
    
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottomLeading) {
                // Thumbnail
                if let thumbnailURL = reel.thumbnail {
                    AsyncImage(url: thumbnailURL) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: geometry.size.width, height: geometry.size.width * 1.5)
                                .clipped()
                        case .failure:
                            placeholderView
                        case .empty:
                            ProgressView()
                                .frame(width: geometry.size.width, height: geometry.size.width * 1.5)
                        @unknown default:
                            placeholderView
                        }
                    }
                } else {
                    placeholderView
                }
                
                // Play count overlay
                HStack(spacing: 4) {
                    Image(systemName: "play.fill")
                        .font(.caption2)
                    Text(reel.stats.formattedLikes)
                        .font(.caption2.bold())
                }
                .foregroundColor(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(Color.black.opacity(0.5))
                .cornerRadius(4)
                .padding(6)
            }
        }
        .aspectRatio(2/3, contentMode: .fill)
    }
    
    private var placeholderView: some View {
        Rectangle()
            .fill(Color.gray.opacity(0.3))
            .overlay(
                Image(systemName: "play.rectangle.fill")
                    .font(.title)
                    .foregroundColor(.gray)
            )
    }
}

// MARK: - Profile Tab

enum ProfileTab: CaseIterable {
    case reels
    case saved
    
    var icon: String {
        switch self {
        case .reels: return "play.square.stack"
        case .saved: return "bookmark"
        }
    }
    
    var emptyIcon: String {
        switch self {
        case .reels: return "video.slash"
        case .saved: return "bookmark.slash"
        }
    }
    
    var emptyMessage: String {
        switch self {
        case .reels: return "No videos yet"
        case .saved: return "No saved videos"
        }
    }
}

// MARK: - Profile ViewModel

@MainActor
final class ProfileViewModel: ObservableObject {
    @Published private(set) var profile: User?
    @Published private(set) var isLoading = false
    @Published private(set) var isLoadingContent = false
    @Published private(set) var error: String?
    
    @Published private(set) var myReels: [Reel] = []
    @Published private(set) var savedReels: [Reel] = []
    
    private let apiClient = APIClient.shared
    private let reelsService = ReelsService.shared
    private var username: String?
    private var hasLoadedProfile = false
    
    var isOwnProfile: Bool {
        return username == nil || username == profile?.username
    }
    
    var currentReels: [Reel] {
        // This will be updated based on selected tab
        return myReels
    }
    
    init(username: String? = nil) {
        self.username = username
    }
    
    func loadProfile() async {
        // Check if already loaded
        if hasLoadedProfile && profile != nil {
            print("👤 [ProfileViewModel] Profile already loaded, skipping")
            return
        }
        
        // Check if we already have the profile from AuthService
        if username == nil {
            if let currentUser = AuthService.shared.currentUser {
                print("👤 [ProfileViewModel] Using existing current user from AuthService")
                self.profile = currentUser
                hasLoadedProfile = true
                
                // Load reels in background
                Task {
                    await loadContentForTab(.reels)
                }
                return
            }
        }
        
        isLoading = true
        
        do {
            if let username = username {
                // Load specific user's profile
                print("👤 [ProfileViewModel] Fetching profile for: \(username)")
                let endpoint = APIEndpoint(path: "/api/v1/profile/\(username)")
                profile = try await apiClient.request(endpoint)
            } else {
                // Load own profile
                print("👤 [ProfileViewModel] Fetching current user profile")
                try await AuthService.shared.fetchCurrentUser()
                profile = AuthService.shared.currentUser
            }
            
            hasLoadedProfile = true
            
            // Load reels after profile loads
            await loadContentForTab(.reels)
            
        } catch {
            self.error = error.localizedDescription
        }
        
        isLoading = false
    }
    
    func loadContentForTab(_ tab: ProfileTab) async {
        isLoadingContent = true
        
        do {
            switch tab {
            case .reels:
                if myReels.isEmpty {
                    print("👤 [ProfileViewModel] Loading my reels...")
                    let response = try await reelsService.fetchMyReels()
                    myReels = response.items
                    print("👤 [ProfileViewModel] Loaded \(myReels.count) reels")
                }
            case .saved:
                if savedReels.isEmpty {
                    print("👤 [ProfileViewModel] Loading saved reels...")
                    let response = try await reelsService.fetchSavedReels()
                    savedReels = response.items
                    print("👤 [ProfileViewModel] Loaded \(savedReels.count) saved reels")
                }
            }
        } catch {
            self.error = error.localizedDescription
        }
        
        isLoadingContent = false
    }
    
    func refresh() async {
        print("👤 [ProfileViewModel] Refreshing profile...")
        hasLoadedProfile = false
        profile = nil
        myReels = []
        savedReels = []
        await loadProfile()
    }
}

// MARK: - Preview

#Preview {
    ProfileView()
}
