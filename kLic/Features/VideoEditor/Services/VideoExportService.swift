//
//  VideoExportService.swift
//  kLic
//
//  Service for exporting edited video to MP4
//

import AVFoundation
import UIKit

// MARK: - Export Config

struct VideoExportConfig {
    let sourceURL: URL
    let trimRange: ClosedRange<Double>
    let cropPreset: CropPreset
    let musicURL: URL?
    let videoVolume: Float
    let musicVolume: Float
    let quality: ExportQuality
    
    var outputSize: CGSize {
        switch cropPreset {
        case .portrait:
            // 9:16 aspect ratio
            return quality == .hd1080p 
                ? CGSize(width: 1080, height: 1920)
                : CGSize(width: 720, height: 1280)
        case .square:
            // 1:1 aspect ratio
            return quality == .hd1080p
                ? CGSize(width: 1080, height: 1080)
                : CGSize(width: 720, height: 720)
        case .landscape:
            // 16:9 aspect ratio
            return quality == .hd1080p
                ? CGSize(width: 1920, height: 1080)
                : CGSize(width: 1280, height: 720)
        case .original:
            return quality.resolution
        }
    }
}

// MARK: - Export Progress

enum ExportProgress {
    case progress(Double)
    case completed(URL)
    case failed(String)
    case cancelled
}

// MARK: - Export Service

final class VideoExportService {
    
    private var exportSession: AVAssetExportSession?
    private var progressTimer: Timer?
    private var isCancelled = false
    
    // MARK: - Export
    
    func export(config: VideoExportConfig) -> AsyncStream<ExportProgress> {
        AsyncStream { continuation in
            Task {
                await performExport(config: config, continuation: continuation)
            }
        }
    }
    
    private func performExport(config: VideoExportConfig, continuation: AsyncStream<ExportProgress>.Continuation) async {
        isCancelled = false
        
        // Create composition
        let compositionConfig = VideoCompositionConfig(
            sourceURL: config.sourceURL,
            trimRange: config.trimRange,
            cropPreset: config.cropPreset,
            musicURL: config.musicURL,
            videoVolume: config.videoVolume,
            musicVolume: config.musicVolume,
            outputSize: config.outputSize
        )
        
        let composer = VideoComposer(config: compositionConfig)
        
        do {
            let (composition, videoComposition) = try await composer.createComposition()
            
            // Generate output URL
            let outputURL = generateOutputURL()
            
            // Create export session
            guard let session = AVAssetExportSession(
                asset: composition,
                presetName: config.quality.preset
            ) else {
                continuation.yield(.failed("Failed to create export session"))
                continuation.finish()
                return
            }
            
            self.exportSession = session
            
            session.outputURL = outputURL
            session.outputFileType = .mp4
            session.shouldOptimizeForNetworkUse = true
            
            if let videoComposition = videoComposition {
                session.videoComposition = videoComposition
            }
            
            // Audio mix for volume control
            session.audioMix = composer.createAudioMix(for: composition)
            
            // Start progress monitoring
            await startProgressMonitoring(session: session, continuation: continuation)
            
            // Export
            await session.export()
            
            // Stop progress monitoring
            stopProgressMonitoring()
            
            // Handle result
            if isCancelled {
                cleanup(url: outputURL)
                continuation.yield(.cancelled)
            } else {
                switch session.status {
                case .completed:
                    print("✅ Video exported to: \(outputURL)")
                    continuation.yield(.completed(outputURL))
                case .failed:
                    let error = session.error?.localizedDescription ?? "Unknown error"
                    print("❌ Export failed: \(error)")
                    cleanup(url: outputURL)
                    continuation.yield(.failed(error))
                case .cancelled:
                    cleanup(url: outputURL)
                    continuation.yield(.cancelled)
                default:
                    cleanup(url: outputURL)
                    continuation.yield(.failed("Export ended with unexpected status"))
                }
            }
            
            continuation.finish()
            
        } catch {
            continuation.yield(.failed(error.localizedDescription))
            continuation.finish()
        }
    }
    
    // MARK: - Cancel
    
    func cancelExport() {
        isCancelled = true
        exportSession?.cancelExport()
        stopProgressMonitoring()
    }
    
    // MARK: - Private Methods
    
    private func generateOutputURL() -> URL {
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let fileName = "kLic_\(UUID().uuidString).mp4"
        return documentsPath.appendingPathComponent(fileName)
    }
    
    @MainActor
    private func startProgressMonitoring(session: AVAssetExportSession, continuation: AsyncStream<ExportProgress>.Continuation) {
        progressTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self = self, !self.isCancelled else { return }
            let progress = Double(session.progress)
            continuation.yield(.progress(progress))
        }
    }
    
    private func stopProgressMonitoring() {
        progressTimer?.invalidate()
        progressTimer = nil
    }
    
    private func cleanup(url: URL) {
        try? FileManager.default.removeItem(at: url)
    }
}

// MARK: - Export Presets Helper

extension VideoExportService {
    
    /// Check if a preset is compatible with the device
    static func isPresetCompatible(_ preset: String, for asset: AVAsset) async -> Bool {
        let compatiblePresets = AVAssetExportSession.exportPresets(compatibleWith: asset)
        return compatiblePresets.contains(preset)
    }
    
    /// Get best available preset
    static func bestAvailablePreset(for asset: AVAsset, preferredQuality: ExportQuality) async -> String {
        let preferredPreset = preferredQuality.preset
        
        if await isPresetCompatible(preferredPreset, for: asset) {
            return preferredPreset
        }
        
        // Fallback to lower quality
        if preferredQuality == .hd1080p {
            if await isPresetCompatible(AVAssetExportPreset1280x720, for: asset) {
                return AVAssetExportPreset1280x720
            }
        }
        
        // Final fallback
        return AVAssetExportPresetMediumQuality
    }
}
