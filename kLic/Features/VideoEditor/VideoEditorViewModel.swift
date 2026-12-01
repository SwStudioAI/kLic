//
//  VideoEditorViewModel.swift
//  kLic
//
//  ViewModel for native video editor
//

import SwiftUI
import AVFoundation
import PhotosUI
import Combine

// MARK: - Editor State

enum VideoEditorState: Equatable {
    case idle
    case loading
    case editing
    case exporting(progress: Double)
    case done(fileURL: URL)
    case failed(error: String)
    
    static func == (lhs: VideoEditorState, rhs: VideoEditorState) -> Bool {
        switch (lhs, rhs) {
        case (.idle, .idle), (.loading, .loading), (.editing, .editing):
            return true
        case (.exporting(let p1), .exporting(let p2)):
            return p1 == p2
        case (.done(let u1), .done(let u2)):
            return u1 == u2
        case (.failed(let e1), .failed(let e2)):
            return e1 == e2
        default:
            return false
        }
    }
}

// MARK: - Crop Preset

enum CropPreset: String, CaseIterable, Identifiable {
    case portrait = "9:16"
    case square = "1:1"
    case landscape = "16:9"
    case original = "Original"
    
    var id: String { rawValue }
    
    var aspectRatio: CGFloat? {
        switch self {
        case .portrait: return 9.0 / 16.0
        case .square: return 1.0
        case .landscape: return 16.0 / 9.0
        case .original: return nil
        }
    }
    
    var icon: String {
        switch self {
        case .portrait: return "rectangle.portrait"
        case .square: return "square"
        case .landscape: return "rectangle"
        case .original: return "photo"
        }
    }
}

// MARK: - Export Quality

enum ExportQuality: String, CaseIterable, Identifiable {
    case hd720p = "720p"
    case hd1080p = "1080p"
    
    var id: String { rawValue }
    
    var preset: String {
        switch self {
        case .hd720p: return AVAssetExportPreset1280x720
        case .hd1080p: return AVAssetExportPreset1920x1080
        }
    }
    
    var resolution: CGSize {
        switch self {
        case .hd720p: return CGSize(width: 1280, height: 720)
        case .hd1080p: return CGSize(width: 1920, height: 1080)
        }
    }
}

// MARK: - ViewModel

@MainActor
final class VideoEditorViewModel: ObservableObject {
    // MARK: - Published Properties
    
    @Published var state: VideoEditorState = .idle
    @Published var selectedItem: PhotosPickerItem?
    @Published var videoURL: URL?
    @Published var player: AVPlayer?
    @Published var duration: Double = 0
    @Published var currentTime: Double = 0
    @Published var isPlaying: Bool = false
    
    // Trim
    @Published var trimStart: Double = 0
    @Published var trimEnd: Double = 0
    
    // Crop
    @Published var selectedCrop: CropPreset = .original
    
    // Cover
    @Published var coverTime: Double = 0
    @Published var coverImage: UIImage?
    
    // Music
    @Published var musicURL: URL?
    @Published var musicName: String?
    @Published var videoVolume: Float = 1.0
    @Published var musicVolume: Float = 0.5
    
    // Export
    @Published var exportQuality: ExportQuality = .hd720p
    @Published var exportedURL: URL?
    
    // MARK: - Private Properties
    
    private var timeObserver: Any?
    private var exportTask: Task<Void, Never>?
    private var coverGenerationTask: Task<Void, Never>?
    private let thumbnailService = ThumbnailService()
    private let exportService = VideoExportService()
    
    // MARK: - Computed Properties
    
    var trimmedDuration: Double {
        trimEnd - trimStart
    }
    
    var canExport: Bool {
        videoURL != nil && trimmedDuration > 0
    }
    
    // MARK: - Initialization
    
    init() {}
    
    
    // MARK: - Video Loading
    
    func loadVideo(from item: PhotosPickerItem) async {
        print("🎬 [VideoEditor] Starting to load video from PhotosPickerItem...")
        let startTime = CFAbsoluteTimeGetCurrent()
        state = .loading
        
        do {
            guard let movie = try await item.loadTransferable(type: VideoTransferable.self) else {
                print("❌ [VideoEditor] Failed to load transferable")
                state = .failed(error: "Failed to load video")
                return
            }
            
            let loadTime = CFAbsoluteTimeGetCurrent() - startTime
            print("🎬 [VideoEditor] Transferable loaded in \(String(format: "%.2f", loadTime))s")
            
            self.videoURL = movie.url
            await setupPlayer(with: movie.url)
            state = .editing
            
        } catch {
            print("❌ [VideoEditor] Error loading video: \(error)")
            state = .failed(error: error.localizedDescription)
        }
    }
    
    /// Load video directly from a URL (e.g., from gallery or recording)
    func loadVideoFromURL(_ url: URL) async {
        print("🎬 [VideoEditor] loadVideoFromURL called with: \(url.lastPathComponent)")
        let startTime = CFAbsoluteTimeGetCurrent()
        state = .loading
        
        guard FileManager.default.fileExists(atPath: url.path) else {
            print("❌ [VideoEditor] Video file not found at path: \(url.path)")
            state = .failed(error: "Video file not found")
            return
        }
        
        print("🎬 [VideoEditor] File exists, setting up player...")
        self.videoURL = url
        await setupPlayer(with: url)
        
        let totalTime = CFAbsoluteTimeGetCurrent() - startTime
        print("🎬 [VideoEditor] Total load time: \(String(format: "%.2f", totalTime))s")
        state = .editing
    }
    
    private func setupPlayer(with url: URL) async {
        print("🎬 [VideoEditor] setupPlayer started...")
        let startTime = CFAbsoluteTimeGetCurrent()
        
        let asset = AVAsset(url: url)
        
        do {
            print("🎬 [VideoEditor] Loading asset duration...")
            let duration = try await asset.load(.duration)
            self.duration = duration.seconds
            self.trimEnd = duration.seconds
            self.coverTime = 0
            print("🎬 [VideoEditor] Duration loaded: \(String(format: "%.2f", duration.seconds))s")
            
            print("🎬 [VideoEditor] Creating player...")
            let playerItem = AVPlayerItem(asset: asset)
            self.player = AVPlayer(playerItem: playerItem)
            self.player?.volume = videoVolume
            
            setupTimeObserver()
            
            print("🎬 [VideoEditor] Generating cover image...")
            let coverStartTime = CFAbsoluteTimeGetCurrent()
            await generateCoverImage()
            let coverTime = CFAbsoluteTimeGetCurrent() - coverStartTime
            print("🎬 [VideoEditor] Cover image generated in \(String(format: "%.2f", coverTime))s")
            
            let setupTime = CFAbsoluteTimeGetCurrent() - startTime
            print("🎬 [VideoEditor] setupPlayer completed in \(String(format: "%.2f", setupTime))s")
            
        } catch {
            print("❌ [VideoEditor] Failed to load video duration: \(error)")
            state = .failed(error: "Failed to load video duration")
        }
    }
    
    // MARK: - Playback Control
    
    func play() {
        player?.play()
        isPlaying = true
    }
    
    func pause() {
        player?.pause()
        isPlaying = false
    }
    
    func togglePlayback() {
        if isPlaying {
            pause()
        } else {
            play()
        }
    }
    
    func seek(to time: Double) {
        let cmTime = CMTime(seconds: time, preferredTimescale: 600)
        player?.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = time
    }
    
    func seekToTrimStart() {
        seek(to: trimStart)
    }
    
    private func setupTimeObserver() {
        removeTimeObserver()
        
        let interval = CMTime(seconds: 0.1, preferredTimescale: 600)
        timeObserver = player?.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            guard let self = self else { return }
            self.currentTime = time.seconds
            
            // Loop within trim range during preview
            if time.seconds >= self.trimEnd {
                self.seek(to: self.trimStart)
            }
        }
    }
    
    private func removeTimeObserver() {
        if let observer = timeObserver {
            player?.removeTimeObserver(observer)
            timeObserver = nil
        }
    }
    
    // MARK: - Trim
    
    func updateTrimStart(_ value: Double) {
        trimStart = max(0, min(value, trimEnd - 1))
        if currentTime < trimStart {
            seek(to: trimStart)
        }
    }
    
    func updateTrimEnd(_ value: Double) {
        trimEnd = max(trimStart + 1, min(value, duration))
        if currentTime > trimEnd {
            seek(to: trimEnd)
        }
    }
    
    // MARK: - Cover Image
    
    func updateCoverTime(_ time: Double) {
        coverTime = max(trimStart, min(time, trimEnd))
        
        // Cancel previous task and debounce
        coverGenerationTask?.cancel()
        coverGenerationTask = Task {
            // Wait 200ms before generating (debounce)
            try? await Task.sleep(nanoseconds: 200_000_000)
            
            // Check if task was cancelled
            if Task.isCancelled { return }
            
            await generateCoverImage()
        }
    }
    
    func generateCoverImage() async {
        guard let url = videoURL else { return }
        
        if let image = await thumbnailService.generateThumbnail(from: url, at: coverTime) {
            self.coverImage = image
        }
    }
    
    // MARK: - Music
    
    func setMusic(url: URL, name: String) {
        self.musicURL = url
        self.musicName = name
    }
    
    func removeMusic() {
        musicURL = nil
        musicName = nil
    }
    
    func updateVideoVolume(_ volume: Float) {
        videoVolume = volume
        player?.volume = volume
    }
    
    func updateMusicVolume(_ volume: Float) {
        musicVolume = volume
    }
    
    // MARK: - Export
    
    func startExport() {
        guard let videoURL = videoURL else { return }
        
        exportTask = Task {
            do {
                let config = VideoExportConfig(
                    sourceURL: videoURL,
                    trimRange: trimStart...trimEnd,
                    cropPreset: selectedCrop,
                    musicURL: musicURL,
                    videoVolume: videoVolume,
                    musicVolume: musicVolume,
                    quality: exportQuality
                )
                
                // Update state with progress
                for await progress in exportService.export(config: config) {
                    switch progress {
                    case .progress(let value):
                        state = .exporting(progress: value)
                    case .completed(let url):
                        exportedURL = url
                        state = .done(fileURL: url)
                    case .failed(let error):
                        state = .failed(error: error)
                    case .cancelled:
                        state = .editing
                    }
                }
                
            } catch {
                state = .failed(error: error.localizedDescription)
            }
        }
    }
    
    func cancelExport() {
        exportService.cancelExport()
        exportTask?.cancel()
        exportTask = nil
        state = .editing
    }
    
    // MARK: - Reset
    
    func reset() {
        pause()
        removeTimeObserver()
        
        player = nil
        videoURL = nil
        selectedItem = nil
        duration = 0
        currentTime = 0
        trimStart = 0
        trimEnd = 0
        coverTime = 0
        coverImage = nil
        musicURL = nil
        musicName = nil
        videoVolume = 1.0
        musicVolume = 0.5
        exportedURL = nil
        state = .idle
    }
}

// MARK: - Video Transferable

struct VideoTransferable: Transferable {
    let url: URL
    
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { video in
            SentTransferredFile(video.url)
        } importing: { received in
            print("📦 [VideoTransferable] Starting to copy video file...")
            let startTime = CFAbsoluteTimeGetCurrent()
            
            // Copy to temp directory
            let tempURL = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension("mov")
            
            // Get source file size for logging
            if let attributes = try? FileManager.default.attributesOfItem(atPath: received.file.path),
               let fileSize = attributes[.size] as? Int64 {
                let sizeMB = Double(fileSize) / (1024 * 1024)
                print("📦 [VideoTransferable] Source file size: \(String(format: "%.2f", sizeMB)) MB")
            }
            
            try FileManager.default.copyItem(at: received.file, to: tempURL)
            
            let elapsed = CFAbsoluteTimeGetCurrent() - startTime
            print("📦 [VideoTransferable] File copied in \(String(format: "%.2f", elapsed))s to: \(tempURL.lastPathComponent)")
            
            return Self(url: tempURL)
        }
    }
}
