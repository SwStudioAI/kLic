//
//  VideoPlayerView.swift
//  kLic
//
//  SwiftUI wrapper for AVPlayer optimized for HLS streaming
//

import SwiftUI
import AVFoundation
import AVKit
import Combine

// MARK: - Video Player View

struct VideoPlayerView: UIViewRepresentable {
    let player: AVPlayer?
    let gravity: AVLayerVideoGravity
    
    init(player: AVPlayer?, gravity: AVLayerVideoGravity = .resizeAspectFill) {
        self.player = player
        self.gravity = gravity
    }
    
    func makeUIView(context: Context) -> PlayerUIView {
        let view = PlayerUIView()
        view.playerLayer.videoGravity = gravity
        view.playerLayer.player = player
        return view
    }
    
    func updateUIView(_ uiView: PlayerUIView, context: Context) {
        uiView.playerLayer.player = player
        uiView.playerLayer.videoGravity = gravity
    }
    
    static func dismantleUIView(_ uiView: PlayerUIView, coordinator: ()) {
        uiView.playerLayer.player = nil
    }
}

// MARK: - Player UI View

class PlayerUIView: UIView {
    override class var layerClass: AnyClass {
        AVPlayerLayer.self
    }
    
    var playerLayer: AVPlayerLayer {
        layer as! AVPlayerLayer
    }
}

// MARK: - Video Player State

enum VideoPlayerState: Equatable {
    case idle
    case loading
    case ready
    case playing
    case paused
    case failed(String)
    case finished
}

// MARK: - Video Player Observer

@MainActor
final class VideoPlayerObserver: ObservableObject {
    @Published private(set) var state: VideoPlayerState = .idle
    @Published private(set) var currentTime: Double = 0
    @Published private(set) var duration: Double = 0
    @Published private(set) var isBuffering: Bool = false
    
    private var player: AVPlayer?
    private var playerItem: AVPlayerItem?
    private var timeObserver: Any?
    private var statusObserver: NSKeyValueObservation?
    private var bufferObserver: NSKeyValueObservation?
    private var playbackObserver: NSKeyValueObservation?
    
    func observe(_ player: AVPlayer) {
        cleanup()
        self.player = player
        
        // Observe time updates
        let interval = CMTime(seconds: 0.5, preferredTimescale: CMTimeScale(NSEC_PER_SEC))
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor [weak self] in
                self?.currentTime = time.seconds
            }
        }
        
        // Observe player item status
        guard let item = player.currentItem else { return }
        self.playerItem = item
        
        statusObserver = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            Task { @MainActor [weak self] in
                switch item.status {
                case .unknown:
                    self?.state = .loading
                case .readyToPlay:
                    self?.state = .ready
                    self?.duration = item.duration.seconds.isNaN ? 0 : item.duration.seconds
                case .failed:
                    self?.state = .failed(item.error?.localizedDescription ?? "Unknown error")
                @unknown default:
                    break
                }
            }
        }
        
        // Observe buffering
        bufferObserver = item.observe(\.isPlaybackBufferEmpty, options: [.new]) { [weak self] item, _ in
            Task { @MainActor [weak self] in
                self?.isBuffering = item.isPlaybackBufferEmpty
            }
        }
        
        // Observe playback
        playbackObserver = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            Task { @MainActor [weak self] in
                switch player.timeControlStatus {
                case .playing:
                    self?.state = .playing
                    self?.isBuffering = false // Reset buffering when actually playing
                case .paused:
                    if self?.state != .finished {
                        self?.state = .paused
                    }
                case .waitingToPlayAtSpecifiedRate:
                    self?.isBuffering = true
                @unknown default:
                    break
                }
            }
        }
        
        // Observe end of playback
        NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.state = .finished
            }
        }
    }
    
    func cleanup() {
        if let observer = timeObserver, let player = player {
            player.removeTimeObserver(observer)
        }
        timeObserver = nil
        statusObserver?.invalidate()
        statusObserver = nil
        bufferObserver?.invalidate()
        bufferObserver = nil
        playbackObserver?.invalidate()
        playbackObserver = nil
        player = nil
        playerItem = nil
        
        NotificationCenter.default.removeObserver(self)
    }
    
    deinit {
        // Note: cleanup() should be called on MainActor, but deinit cannot be @MainActor
        // The observers will be automatically invalidated when the object is deallocated
    }
}
