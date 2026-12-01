//
//  UserCache.swift
//  kLic
//
//  Cache for user profile data to avoid unnecessary reloads
//

import Foundation

// MARK: - Cached User Data

struct CachedUserProfile {
    let profile: UserProfile
    let cachedAt: Date
    let expiresIn: TimeInterval
    
    var isExpired: Bool {
        Date().timeIntervalSince(cachedAt) > expiresIn
    }
}

// MARK: - User Profile Model

struct UserProfile: Codable, Equatable {
    let id: String
    let username: String
    let displayName: String?
    let avatarUrl: String?
    let bio: String?
    let isVerified: Bool
    let followersCount: Int
    let followingCount: Int
    let postsCount: Int
    let reelsCount: Int?
    
    var avatar: URL? {
        guard let urlString = avatarUrl else { return nil }
        return URL(string: urlString)
    }
}

// MARK: - User Stats

struct UserStats: Codable {
    let followersCount: Int
    let followingCount: Int
    let postsCount: Int
    let reelsCount: Int?
    let likesCount: Int?
}

// MARK: - User Cache

@MainActor
final class UserCache {
    static let shared = UserCache()
    
    private var profileCache: [String: CachedUserProfile] = [:]
    private var currentUserProfile: CachedUserProfile?
    
    // Cache duration: 5 minutes for profiles, 1 minute for current user
    private let profileCacheDuration: TimeInterval = 300
    private let currentUserCacheDuration: TimeInterval = 60
    
    private init() {
        // Listen for logout to clear cache
        NotificationCenter.default.addObserver(
            forName: NSNotification.Name("UserDidLogout"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.clearAll()
            }
        }
    }
    
    // MARK: - Current User Profile
    
    /// Get cached current user profile
    func getCurrentUserProfile() -> UserProfile? {
        guard let cached = currentUserProfile, !cached.isExpired else {
            print("👤 [UserCache] Current user profile cache miss or expired")
            return nil
        }
        print("👤 [UserCache] Current user profile cache hit")
        return cached.profile
    }
    
    /// Cache current user profile
    func cacheCurrentUserProfile(_ profile: UserProfile) {
        print("👤 [UserCache] Caching current user profile: \(profile.username)")
        currentUserProfile = CachedUserProfile(
            profile: profile,
            cachedAt: Date(),
            expiresIn: currentUserCacheDuration
        )
    }
    
    /// Invalidate current user profile cache
    func invalidateCurrentUserProfile() {
        print("👤 [UserCache] Invalidating current user profile cache")
        currentUserProfile = nil
    }
    
    // MARK: - User Profiles by ID
    
    /// Get cached user profile by ID
    func getProfile(for userId: String) -> UserProfile? {
        guard let cached = profileCache[userId], !cached.isExpired else {
            print("👤 [UserCache] Profile cache miss for user: \(userId)")
            return nil
        }
        print("👤 [UserCache] Profile cache hit for user: \(userId)")
        return cached.profile
    }
    
    /// Cache user profile
    func cacheProfile(_ profile: UserProfile) {
        print("👤 [UserCache] Caching profile for user: \(profile.username)")
        profileCache[profile.id] = CachedUserProfile(
            profile: profile,
            cachedAt: Date(),
            expiresIn: profileCacheDuration
        )
    }
    
    /// Invalidate specific user profile
    func invalidateProfile(for userId: String) {
        print("👤 [UserCache] Invalidating profile cache for user: \(userId)")
        profileCache.removeValue(forKey: userId)
    }
    
    // MARK: - Cache Management
    
    /// Clear all cached data
    func clearAll() {
        print("👤 [UserCache] Clearing all cache")
        profileCache.removeAll()
        currentUserProfile = nil
    }
    
    /// Clean up expired entries
    func cleanupExpired() {
        let expiredKeys = profileCache.filter { $0.value.isExpired }.map { $0.key }
        for key in expiredKeys {
            profileCache.removeValue(forKey: key)
        }
        
        if let cached = currentUserProfile, cached.isExpired {
            currentUserProfile = nil
        }
        
        print("👤 [UserCache] Cleaned up \(expiredKeys.count) expired entries")
    }
    
    /// Preload user profiles
    func preloadProfiles(_ profiles: [UserProfile]) {
        for profile in profiles {
            if profileCache[profile.id] == nil {
                cacheProfile(profile)
            }
        }
    }
}
