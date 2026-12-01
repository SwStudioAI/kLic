//
//  ReelsViewModel.swift
//  kLic
//
//  ViewModel for Reels feed with preloading and event tracking
//

import Foundation
import SwiftUI
import Combine
import AVFoundation

// MARK: - Reels Cache

@MainActor
final class ReelsCache {
    static let shared = ReelsCache()
    
    private var cachedReels: [Reel] = []
    private var cachedAt: Date?
    private var cursor: String?
    private var hasMore: Bool = true
    private let cacheExpiration: TimeInterval = 120 // 2 minutes
    
    private init() {}
    
    var isCacheValid: Bool {
        guard let cachedAt = cachedAt else { return false }
        return !cachedReels.isEmpty && Date().timeIntervalSince(cachedAt) < cacheExpiration
    }
    
    func getCache() -> (reels: [Reel], cursor: String?, hasMore: Bool)? {
        guard isCacheValid else {
            print("📺 [ReelsCache] Cache miss or expired")
            return nil
        }
        print("📺 [ReelsCache] Cache hit - \(cachedReels.count) reels")
        return (cachedReels, cursor, hasMore)
    }
    
    func updateCache(reels: [Reel], cursor: String?, hasMore: Bool) {
        print("📺 [ReelsCache] Updating cache with \(reels.count) reels")
        self.cachedReels = reels
        self.cursor = cursor
        self.hasMore = hasMore
        self.cachedAt = Date()
    }
    
    func appendToCache(reels: [Reel], cursor: String?, hasMore: Bool) {
        print("📺 [ReelsCache] Appending \(reels.count) reels to cache")
        self.cachedReels.append(contentsOf: reels)
        self.cursor = cursor
        self.hasMore = hasMore
    }
    
    func invalidate() {
        print("📺 [ReelsCache] Invalidating cache")
        cachedReels = []
        cachedAt = nil
        cursor = nil
        hasMore = true
    }
    
    func updateReel(_ reel: Reel) {
        if let index = cachedReels.firstIndex(where: { $0.postId == reel.postId }) {
            cachedReels[index] = reel
        }
    }
}

@MainActor
final class ReelsViewModel: ObservableObject {
    // MARK: - Published Properties
    
    @Published private(set) var reels: [Reel] = []
    @Published private(set) var isLoading = false
    @Published private(set) var error: String?
    @Published private(set) var hasLoaded = false
    @Published var currentIndex: Int = 0 {
        didSet {
            if oldValue != currentIndex {
                handleIndexChange(from: oldValue, to: currentIndex)
            }
        }
    }
    
    // MARK: - Private Properties
    
    private let reelsService = ReelsService.shared
    private let playerPool = VideoPlayerPool.shared
    private let reelsCache = ReelsCache.shared
    
    private var cursor: String?
    private var hasMore = true
    private var isFetchingMore = false
    
    // Event tracking
    private var viewStartTime: [String: Date] = [:]
    private var hasSeenReel: Set<String> = []
    
    // Preload threshold
    private let preloadThreshold = 2
    
    // MARK: - Initialization
    
    init() {
        print("🎬 ReelsViewModel initialized")
    }
    
    // MARK: - Public Methods
    
    /// Load initial reels
    func loadReels() async {
        guard !isLoading else {
            print("🎬 loadReels: Already loading")
            return
        }
        
        // Check cache first
        if let cached = reelsCache.getCache() {
            print("🎬 loadReels: Using cached reels")
            reels = cached.reels
            cursor = cached.cursor
            hasMore = cached.hasMore
            hasLoaded = true
            preloadNextReels()
            return
        }
        
        isLoading = true
        error = nil
        
        print("🎬 loadReels: Starting fetch from production endpoint...")
        
        do {
            // Use production endpoint
            let response = try await reelsService.fetchFeed()
            reels = response.items
            cursor = response.nextCursor
            hasMore = response.hasMore
            hasLoaded = true
            
            // Update cache
            reelsCache.updateCache(reels: reels, cursor: cursor, hasMore: hasMore)
            
            print("✅ Loaded \(reels.count) reels from production")
            
            // Prefetch thumbnails from API response (NOT gifs - too heavy)
            prefetchThumbnails(from: response)
            
            // Preload next video players
            preloadNextReels()
        } catch {
            print("❌ Failed to load reels: \(error)")
            self.error = error.localizedDescription
            hasLoaded = true
        }
        
        isLoading = false
    }
    
    /// Load more reels (pagination)
    func loadMoreIfNeeded(currentReel: Reel) async {
        guard let index = reels.firstIndex(where: { $0.postId == currentReel.postId }) else { return }
        
        // Load more when user is near the end
        if index >= reels.count - preloadThreshold {
            await loadMore()
        }
    }
    
    /// Refresh the feed (force reload)
    func refresh() async {
        print("🎬 refresh: Invalidating cache and reloading")
        reelsCache.invalidate()
        cursor = nil
        hasMore = true
        hasLoaded = false
        reels = []
        await loadReels()
    }
    
    /// Get player for a specific reel (uses low quality URL for fast startup)
    func getPlayer(for reel: Reel) -> AVPlayer? {
        guard let url = reel.playbackURL else { return nil }
        return playerPool.acquirePlayer(for: url)
    }
    
    /// Release player when done
    func releasePlayer(_ player: AVPlayer) {
        playerPool.releasePlayer(player)
    }
    
    // MARK: - Event Tracking
    
    /// Check if this is a mock reel (skip tracking)
    private func isMockReel(_ postId: String) -> Bool {
        postId.hasPrefix("mock-")
    }
    
    /// Called when a reel becomes visible
    func onReelAppear(_ reel: Reel) {
        guard !isMockReel(reel.postId) else { return }
        
        viewStartTime[reel.postId] = Date()
        
        let isReplay = hasSeenReel.contains(reel.postId)
        hasSeenReel.insert(reel.postId)
        
        let eventType: ReelEventType = isReplay ? .replay : .viewStart
        
        Task {
            try? await reelsService.sendEvent(
                postId: reel.postId,
                event: eventType,
                watchMs: 0
            )
        }
    }
    
    /// Called when a reel disappears
    func onReelDisappear(_ reel: Reel, wasSkipped: Bool = false) {
        guard !isMockReel(reel.postId) else { return }
        
        let watchMs = calculateWatchTime(for: reel.postId)
        viewStartTime.removeValue(forKey: reel.postId)
        
        // Consider it a skip if watched less than 2 seconds
        let isSkip = wasSkipped || watchMs < 2000
        let eventType: ReelEventType = isSkip ? .skip : .viewEnd
        
        // Calculate completion percentage
        let completionPercent = reel.video.durationSeconds > 0
            ? min(100, (watchMs / 10) / reel.video.durationSeconds)
            : nil
        
        Task {
            try? await reelsService.sendEvent(
                postId: reel.postId,
                event: eventType,
                watchMs: watchMs,
                completionPercent: completionPercent
            )
        }
    }
    
    /// Toggle like for a reel
    func toggleLike(for reel: Reel) async {
        guard !isMockReel(reel.postId) else { return }
        do {
            if reel.viewerState.liked {
                try await reelsService.unlikeReel(postId: reel.postId)
            } else {
                try await reelsService.likeReel(postId: reel.postId)
            }
        } catch {
            self.error = "Failed to update like"
        }
    }
    
    /// Toggle save/bookmark for a reel
    func toggleSave(for reel: Reel) async {
        guard !isMockReel(reel.postId) else { return }
        do {
            if reel.viewerState.saved {
                try await reelsService.unsaveReel(postId: reel.postId)
            } else {
                try await reelsService.saveReel(postId: reel.postId)
            }
        } catch {
            self.error = "Failed to update bookmark"
        }
    }
    
    // MARK: - Private Methods
    
    private func loadMore() async {
        guard !isFetchingMore, hasMore else { return }
        
        isFetchingMore = true
        print("🎬 loadMore: Fetching more reels with cursor: \(cursor ?? "nil")")
        
        do {
            let response = try await reelsService.fetchFeed(cursor: cursor)
            reels.append(contentsOf: response.items)
            cursor = response.nextCursor
            hasMore = response.hasMore
            
            // Update cache with new data
            reelsCache.appendToCache(reels: response.items, cursor: cursor, hasMore: hasMore)
            
            print("✅ Loaded \(response.items.count) more reels, total: \(reels.count)")
            
            // Prefetch thumbnails
            prefetchThumbnails(from: response)
            
            preloadNextReels()
        } catch {
            print("❌ Failed to load more reels: \(error)")
            self.error = error.localizedDescription
        }
        
        isFetchingMore = false
    }
    
    /// Prefetch thumbnails from API response (NOT gifs - too heavy at 4MB)
    private func prefetchThumbnails(from response: ReelsFeedResponse) {
        let urlsToPreload = response.urlsToPreload
        
        guard !urlsToPreload.isEmpty else {
            print("📥 [Prefetch] No URLs to prefetch")
            return
        }
        
        print("📥 [Prefetch] Prefetching \(urlsToPreload.count) thumbnails...")
        
        for url in urlsToPreload {
            // Only prefetch thumbnails, skip gifs (they're too heavy)
            guard !url.absoluteString.contains(".gif") else {
                print("📥 [Prefetch] Skipping GIF: \(url.lastPathComponent)")
                continue
            }
            
            // Use URLSession to prefetch
            URLSession.shared.dataTask(with: url) { data, response, error in
                if let error = error {
                    print("📥 [Prefetch] Failed: \(url.lastPathComponent) - \(error.localizedDescription)")
                } else if let data = data {
                    print("📥 [Prefetch] Success: \(url.lastPathComponent) (\(data.count / 1024)KB)")
                    // Cache the image
                    Task { @MainActor in
                        ImageCache.shared.cache(data, for: url)
                    }
                }
            }.resume()
        }
    }
    
    private func handleIndexChange(from oldIndex: Int, to newIndex: Int) {
        // Track disappearing reel
        if oldIndex >= 0 && oldIndex < reels.count {
            let wasSkipped = abs(newIndex - oldIndex) > 1
            onReelDisappear(reels[oldIndex], wasSkipped: wasSkipped)
        }
        
        // Track appearing reel
        if newIndex >= 0 && newIndex < reels.count {
            onReelAppear(reels[newIndex])
        }
        
        // Preload adjacent videos
        preloadNextReels()
    }
    
    private func preloadNextReels() {
        let preloadIndices = [currentIndex + 1, currentIndex + 2]
        
        for index in preloadIndices {
            guard index >= 0 && index < reels.count,
                  let url = reels[index].playbackURL else { continue }
            playerPool.preload(url: url)
        }
        
        // Clean up old preloaded items
        let relevantURLs = reels
            .dropFirst(max(0, currentIndex - 1))
            .prefix(5)
            .compactMap { $0.playbackURL }
        playerPool.cleanupPreloaded(keeping: relevantURLs)
    }
    
    private func calculateWatchTime(for postId: String) -> Int {
        guard let startTime = viewStartTime[postId] else { return 0 }
        let elapsed = Date().timeIntervalSince(startTime)
        return Int(elapsed * 1000) // Convert to milliseconds
    }
}