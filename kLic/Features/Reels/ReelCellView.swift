//
//  ReelCellView.swift
//  kLic
//
//  Individual reel cell with video player and overlay
//

import SwiftUI
import AVFoundation

struct ReelCellView: View {
    let reel: Reel
    let player: AVPlayer?
    let isActive: Bool
    let onLike: () -> Void
    let onComment: () -> Void
    let onShare: () -> Void
    let onProfile: () -> Void
    
    @StateObject private var playerObserver = VideoPlayerObserver()
    @State private var showThumbnail = true
    @State private var showPauseIcon = false
    @State private var loopObserver: NSObjectProtocol?
    @State private var hasStartedPlaying = false
    @State private var isVideoReady = false
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Background
                Color.black
                
                // Video player - always present but may be behind thumbnail
                if let player = player {
                    VideoPlayerView(player: player, gravity: .resizeAspect)
                        .opacity(isVideoReady ? 1 : 0) // Hide until ready
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2) {
                            // Double tap to like
                            onLike()
                            showLikeAnimation()
                        }
                        .onTapGesture(count: 1) {
                            // Single tap to pause/play
                            togglePlayPause()
                        }
                } else {
                    // No player available - show error or loading
                    VStack {
                        Image(systemName: "video.slash")
                            .font(.system(size: 40))
                            .foregroundColor(.white.opacity(0.5))
                        Text("Video unavailable")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.5))
                    }
                }
                
                // Thumbnail (shown while loading)
                if showThumbnail {
                    thumbnailView
                        .transition(.opacity)
                }
                
                // Loading indicator - show until video is ready
                if !isVideoReady && isActive {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .scaleEffect(1.5)
                }
                
                // Pause icon - only show when user manually pauses
                if showPauseIcon && isVideoReady {
                    Image(systemName: "play.fill")
                        .font(.system(size: 60))
                        .foregroundColor(.white.opacity(0.8))
                        .allowsHitTesting(false)
                }
                
                // Overlay content - needs to be above video but allow its own gestures
                overlayContent
                    .allowsHitTesting(true)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .onChange(of: isActive) { _, active in
            handleActiveChange(active)
        }
        .onAppear {
            setupPlayer()
        }
        .onDisappear {
            cleanupPlayer()
        }
    }
    
    // MARK: - Player Setup
    
    private func setupPlayer() {
        guard let player = player else { return }
        
        print("🎬 [ReelCellView] setupPlayer for: \(reel.postId), isActive: \(isActive)")
        
        // Setup observers
        playerObserver.observe(player)
        setupLoopObserver(for: player)
        
        // Only start if this is the active reel
        if isActive {
            startPlayback()
        }
    }
    
    private func cleanupPlayer() {
        print("🎬 [ReelCellView] cleanupPlayer for: \(reel.postId)")
        playerObserver.cleanup()
        removeLoopObserver()
        player?.pause()
        player?.volume = 0
        hasStartedPlaying = false
        isVideoReady = false
        showThumbnail = true
    }
    
    private func startPlayback() {
        guard let player = player else { return }
        
        print("🎬 [ReelCellView] startPlayback for: \(reel.postId)")
        
        // Reset state
        isVideoReady = false
        showThumbnail = true
        showPauseIcon = false
        
        // Start muted until video is ready
        player.volume = 0
        player.seek(to: .zero)
        player.play()
        
        // Start checking if video is ready
        checkVideoReady(attempts: 0)
    }
    
    private func checkVideoReady(attempts: Int) {
        // Cancel if no longer active or already ready
        guard let player = player, !isVideoReady, isActive else { 
            if !isActive {
                print("🎬 [ReelCellView] checkVideoReady cancelled - not active: \(reel.postId)")
            }
            return 
        }
        
        // Max attempts to avoid infinite loop (5 seconds total)
        guard attempts < 25 else {
            print("🎬 [ReelCellView] checkVideoReady timeout for: \(reel.postId)")
            // Show video anyway after timeout
            onVideoReady()
            return
        }
        
        let item = player.currentItem
        let status = item?.status
        let timeControlStatus = player.timeControlStatus
        let currentTime = player.currentTime().seconds
        let isBufferEmpty = item?.isPlaybackBufferEmpty ?? true
        let isLikelyToKeepUp = item?.isPlaybackLikelyToKeepUp ?? false
        
        // Only log every few attempts to reduce noise
        if attempts % 2 == 0 {
            print("🎬 [ReelCellView] checkVideoReady #\(attempts) - status: \(status?.rawValue ?? -1), timeControl: \(timeControlStatus.rawValue), time: \(String(format: "%.2f", currentTime)), likelyToKeepUp: \(isLikelyToKeepUp) for: \(reel.postId)")
        }
        
        // Video is ready when:
        // 1. Item is ready to play
        // 2. Either playing OR has buffer ready
        // 3. Current time has advanced OR buffer is ready
        let isReady = status == .readyToPlay && 
                      (timeControlStatus == .playing || isLikelyToKeepUp) &&
                      (currentTime > 0.05 || isLikelyToKeepUp)
        
        if isReady {
            print("🎬 [ReelCellView] Video READY for: \(reel.postId)")
            onVideoReady()
        } else {
            // Check again shortly - capture what we need
            let nextAttempt = attempts + 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                checkVideoReady(attempts: nextAttempt)
            }
        }
    }
    
    private func onVideoReady() {
        guard !isVideoReady, isActive else { return }
        
        print("🎬 [ReelCellView] onVideoReady - showing video for: \(reel.postId)")
        
        isVideoReady = true
        hasStartedPlaying = true
        
        // Fade in video and fade out thumbnail
        withAnimation(.easeOut(duration: 0.2)) {
            showThumbnail = false
        }
        
        // IMPORTANT: Ensure video is playing and has sound
        if let player = player {
            player.volume = 1.0
            if player.timeControlStatus != .playing {
                print("🎬 [ReelCellView] Forcing play for: \(reel.postId)")
                player.play()
            }
        }
    }
    
    // MARK: - Subviews
    
    @ViewBuilder
    private var thumbnailView: some View {
        if let url = reel.thumbnail {
            CachedAsyncImage(url: url) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } placeholder: {
                Color.black
            }
        } else {
            Color.black
        }
    }
    
    private var overlayContent: some View {
        VStack {
            Spacer()
            
            HStack(alignment: .bottom, spacing: 12) {
                // Left side: Author info and caption - doesn't need hit testing
                VStack(alignment: .leading, spacing: 8) {
                    // Author username
                    Button(action: onProfile) {
                        HStack(spacing: 6) {
                            Text("@\(reel.author.username)")
                                .font(.system(size: 16, weight: .bold))
                            
                            if reel.author.isVerified {
                                Image(systemName: "checkmark.seal.fill")
                                    .font(.system(size: 14))
                                    .foregroundColor(.blue)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(.white)
                    
                    // Caption - no interaction needed
                    if let caption = reel.caption, !caption.isEmpty {
                        Text(caption)
                            .font(.system(size: 14))
                            .foregroundColor(.white)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .allowsHitTesting(false)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 16)
                
                // Right side: Avatar + Action buttons
                VStack(spacing: 16) {
                    // Profile avatar with follow button
                    Button(action: onProfile) {
                        ZStack(alignment: .bottom) {
                            // Avatar
                            if let avatarURL = reel.author.avatar {
                                CachedAsyncImage(url: avatarURL) { image in
                                    image
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                } placeholder: {
                                    Circle()
                                        .fill(Color.gray.opacity(0.3))
                                }
                                .frame(width: 48, height: 48)
                                .clipShape(Circle())
                                .overlay(
                                    Circle()
                                        .stroke(Color.white, lineWidth: 2)
                                )
                            } else {
                                Circle()
                                    .fill(Color.gray.opacity(0.3))
                                    .frame(width: 48, height: 48)
                                    .overlay(
                                        Image(systemName: "person.fill")
                                            .foregroundColor(.white)
                                    )
                                    .overlay(
                                        Circle()
                                            .stroke(Color.white, lineWidth: 2)
                                    )
                            }
                            
                            // Follow button (if not following)
                            if !reel.author.isFollowing {
                                Circle()
                                    .fill(Color.pink)
                                    .frame(width: 20, height: 20)
                                    .overlay(
                                        Image(systemName: "plus")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundColor(.white)
                                    )
                                    .offset(y: 10)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    
                    // Action buttons
                    actionButtons
                }
                .padding(.trailing, 12)
            }
            .padding(.bottom, 100) // Extra padding for tab bar
        }
        .allowsHitTesting(true)
    }
    
    private var actionButtons: some View {
        VStack(spacing: 24) {
            // Like
            ActionButton(
                icon: reel.viewerState.liked ? "heart.fill" : "heart",
                text: reel.stats.formattedLikes,
                color: reel.viewerState.liked ? .red : .white,
                action: onLike
            )
            
            // Comments
            ActionButton(
                icon: "bubble.right",
                text: reel.stats.formattedComments,
                action: onComment
            )
            
            // Share
            ActionButton(
                icon: "arrowshape.turn.up.right",
                text: reel.stats.formattedShares,
                action: onShare
            )
            
            // Bookmark
            ActionButton(
                icon: reel.viewerState.saved ? "bookmark.fill" : "bookmark",
                text: "",
                color: reel.viewerState.saved ? .yellow : .white,
                action: {}
            )
        }
    }
    
    // MARK: - Actions
    
    private func togglePlayPause() {
        guard let player = player, isVideoReady else { return }
        
        if player.timeControlStatus == .playing {
            player.pause()
            showPauseIcon = true
        } else {
            player.play()
            showPauseIcon = false
        }
    }
    
    private func handleActiveChange(_ active: Bool) {
        guard let player = player else { return }
        
        if active {
            print("🎬 [ReelCellView] ACTIVATING: \(reel.postId)")
            startPlayback()
        } else {
            print("🎬 [ReelCellView] DEACTIVATING: \(reel.postId)")
            player.pause()
            player.volume = 0
            showPauseIcon = false
            isVideoReady = false
            hasStartedPlaying = false
            showThumbnail = true
        }
    }
    
    private func setupLoopObserver(for player: AVPlayer) {
        removeLoopObserver() // Clean up any existing observer
        
        loopObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: player.currentItem,
            queue: .main
        ) { [weak player] _ in
            // Loop the video
            player?.seek(to: .zero)
            player?.play()
        }
    }
    
    private func removeLoopObserver() {
        if let observer = loopObserver {
            NotificationCenter.default.removeObserver(observer)
            loopObserver = nil
        }
    }
    
    private func showLikeAnimation() {
        // TODO: Add heart animation
    }
}

// MARK: - Action Button

private struct ActionButton: View {
    let icon: String
    let text: String
    var color: Color = .white
    let action: () -> Void
    
    var body: some View {
        Button {
            action()
        } label: {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 28))
                    .foregroundColor(color)
                
                if !text.isEmpty {
                    Text(text)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white)
                }
            }
            .frame(width: 50, height: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Preview

#Preview {
    ReelCellView(
        reel: Reel(
            postId: "1",
            author: ReelAuthor(
                id: "1",
                username: "johndoe",
                displayName: "John Doe",
                avatarUrl: nil,
                isVerified: true,
                isFollowing: false
            ),
            video: ReelVideo(
                masterPlaylistUrl: "https://example.com/video.m3u8",
                thumbnailUrl: nil,
                durationSeconds: 30,
                width: 1080,
                height: 1920,
                lowQualityUrl: nil,
                previewGifUrl: nil
            ),
            caption: "Check out this awesome video! #trending #viral",
            stats: ReelStats(
                likesCount: 12500,
                commentsCount: 350,
                sharesCount: 120
            ),
            viewerState: ReelViewerState(liked: false, saved: false),
            createdAt: Date()
        ),
        player: nil,
        isActive: false,
        onLike: {},
        onComment: {},
        onShare: {},
        onProfile: {}
    )
    .frame(width: 390, height: 844)
    .background(Color.black)
}
