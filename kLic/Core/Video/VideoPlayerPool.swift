//
//  VideoPlayerPool.swift
//  kLic
//
//  Manages a pool of AVPlayers for efficient video playback
//

import Foundation
import AVFoundation
import UIKit

// MARK: - Pooled Player

final class PooledPlayer {
    let player: AVPlayer
    var currentURL: URL?
    var isInUse: Bool = false
    var lastUsed: Date = Date()
    
    init() {
        self.player = AVPlayer()
        self.player.automaticallyWaitsToMinimizeStalling = true
    }
    
    func prepare(for url: URL) {
        guard currentURL != url else { return }
        
        let item = AVPlayerItem(url: url)
        
        // Configure for HLS streaming
        item.preferredForwardBufferDuration = 5
        
        player.replaceCurrentItem(with: item)
        currentURL = url
    }
    
    func reset() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        currentURL = nil
        isInUse = false
    }
}

// MARK: - Video Player Pool

@MainActor
final class VideoPlayerPool {
    static let shared = VideoPlayerPool()
    
    private let poolSize: Int = 3
    private var players: [PooledPlayer] = []
    private var preloadedItems: [URL: AVPlayerItem] = [:]
    
    private init() {
        setupPool()
        setupAudioSession()
        setupNotifications()
    }
    
    // MARK: - Setup
    
    private func setupPool() {
        for _ in 0..<poolSize {
            players.append(PooledPlayer())
        }
    }
    
    private func setupAudioSession() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            print("⚠️ VideoPlayerPool: Failed to setup audio session - \(error)")
        }
    }
    
    private func setupNotifications() {
        NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pauseAll()
            }
        }
        
        NotificationCenter.default.addObserver(
            forName: UIApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.releaseAll()
            }
        }
    }
    
    // MARK: - Public Methods
    
    /// Acquire a player for a specific URL
    func acquirePlayer(for url: URL) -> AVPlayer {
        // First, check if we have a player already loaded with this URL
        if let existing = players.first(where: { $0.currentURL == url && !$0.isInUse }) {
            existing.isInUse = true
            existing.lastUsed = Date()
            return existing.player
        }
        
        // Find an unused player
        if let available = players.first(where: { !$0.isInUse }) {
            available.prepare(for: url)
            available.isInUse = true
            available.lastUsed = Date()
            return available.player
        }
        
        // All players are in use, recycle the oldest one
        let oldest = players.sorted { $0.lastUsed < $1.lastUsed }.first!
        oldest.reset()
        oldest.prepare(for: url)
        oldest.isInUse = true
        oldest.lastUsed = Date()
        return oldest.player
    }
    
    /// Release a player back to the pool
    func releasePlayer(_ player: AVPlayer) {
        guard let pooled = players.first(where: { $0.player === player }) else { return }
        pooled.isInUse = false
        pooled.player.pause()
    }
    
    /// Preload a URL for faster playback
    func preload(url: URL) {
        guard preloadedItems[url] == nil else { return }
        
        Task {
            let item = AVPlayerItem(url: url)
            item.preferredForwardBufferDuration = 3
            preloadedItems[url] = item
        }
    }
    
    /// Get a preloaded item if available
    func getPreloadedItem(for url: URL) -> AVPlayerItem? {
        return preloadedItems.removeValue(forKey: url)
    }
    
    /// Pause all players
    func pauseAll() {
        for pooled in players {
            pooled.player.pause()
        }
    }
    
    /// Release all players
    func releaseAll() {
        for pooled in players {
            pooled.reset()
        }
        preloadedItems.removeAll()
    }
    
    /// Clean up old preloaded items
    func cleanupPreloaded(keeping urls: [URL]) {
        let urlSet = Set(urls)
        preloadedItems = preloadedItems.filter { urlSet.contains($0.key) }
    }
}
