//
//  VideoComposer.swift
//  kLic
//
//  Handles video composition with AVMutableComposition
//

import AVFoundation
import CoreImage
import UIKit

// MARK: - Composition Config

struct VideoCompositionConfig {
    let sourceURL: URL
    let trimRange: ClosedRange<Double>
    let cropPreset: CropPreset
    let musicURL: URL?
    let videoVolume: Float
    let musicVolume: Float
    let outputSize: CGSize
}

// MARK: - Video Composer

final class VideoComposer {
    
    private let config: VideoCompositionConfig
    
    init(config: VideoCompositionConfig) {
        self.config = config
    }
    
    // MARK: - Create Composition
    
    func createComposition() async throws -> (AVMutableComposition, AVMutableVideoComposition?) {
        let asset = AVAsset(url: config.sourceURL)
        let composition = AVMutableComposition()
        
        // Time range for trimming
        let startTime = CMTime(seconds: config.trimRange.lowerBound, preferredTimescale: 600)
        let endTime = CMTime(seconds: config.trimRange.upperBound, preferredTimescale: 600)
        let timeRange = CMTimeRange(start: startTime, end: endTime)
        
        // Add video track
        guard let videoTrack = try await asset.loadTracks(withMediaType: .video).first,
              let compositionVideoTrack = composition.addMutableTrack(
                withMediaType: .video,
                preferredTrackID: kCMPersistentTrackID_Invalid
              ) else {
            throw VideoComposerError.noVideoTrack
        }
        
        try compositionVideoTrack.insertTimeRange(timeRange, of: videoTrack, at: .zero)
        
        // Add original audio track (if exists)
        if let audioTrack = try? await asset.loadTracks(withMediaType: .audio).first,
           let compositionAudioTrack = composition.addMutableTrack(
            withMediaType: .audio,
            preferredTrackID: kCMPersistentTrackID_Invalid
           ) {
            try compositionAudioTrack.insertTimeRange(timeRange, of: audioTrack, at: .zero)
        }
        
        // Add music track if provided
        if let musicURL = config.musicURL {
            try await addMusicTrack(to: composition, musicURL: musicURL, duration: timeRange.duration)
        }
        
        // Create video composition for transform/crop
        let videoComposition = try await createVideoComposition(
            for: composition,
            sourceTrack: videoTrack,
            compositionTrack: compositionVideoTrack
        )
        
        // Create audio mix for volume control
        let audioMix = createAudioMix(for: composition)
        
        return (composition, videoComposition)
    }
    
    // MARK: - Audio Mix
    
    func createAudioMix(for composition: AVMutableComposition) -> AVMutableAudioMix {
        let audioMix = AVMutableAudioMix()
        var inputParameters: [AVMutableAudioMixInputParameters] = []
        
        let audioTracks = composition.tracks(withMediaType: .audio)
        
        for (index, track) in audioTracks.enumerated() {
            let parameters = AVMutableAudioMixInputParameters(track: track)
            
            // First audio track is video's original audio
            // Second track (if exists) is music
            if index == 0 {
                parameters.setVolume(config.videoVolume, at: .zero)
            } else {
                parameters.setVolume(config.musicVolume, at: .zero)
            }
            
            inputParameters.append(parameters)
        }
        
        audioMix.inputParameters = inputParameters
        return audioMix
    }
    
    // MARK: - Private Methods
    
    private func addMusicTrack(to composition: AVMutableComposition, musicURL: URL, duration: CMTime) async throws {
        let musicAsset = AVAsset(url: musicURL)
        
        guard let musicAudioTrack = try await musicAsset.loadTracks(withMediaType: .audio).first,
              let compositionMusicTrack = composition.addMutableTrack(
                withMediaType: .audio,
                preferredTrackID: kCMPersistentTrackID_Invalid
              ) else {
            return
        }
        
        let musicDuration = try await musicAsset.load(.duration)
        
        // If music is shorter than video, loop it; if longer, trim it
        if musicDuration < duration {
            // Loop music
            var currentTime = CMTime.zero
            while currentTime < duration {
                let remainingTime = CMTimeSubtract(duration, currentTime)
                let insertDuration = min(musicDuration, remainingTime)
                let insertRange = CMTimeRange(start: .zero, duration: insertDuration)
                
                try compositionMusicTrack.insertTimeRange(insertRange, of: musicAudioTrack, at: currentTime)
                currentTime = CMTimeAdd(currentTime, insertDuration)
            }
        } else {
            // Trim music to video duration
            let musicRange = CMTimeRange(start: .zero, duration: duration)
            try compositionMusicTrack.insertTimeRange(musicRange, of: musicAudioTrack, at: .zero)
        }
    }
    
    private func createVideoComposition(
        for composition: AVMutableComposition,
        sourceTrack: AVAssetTrack,
        compositionTrack: AVMutableCompositionTrack
    ) async throws -> AVMutableVideoComposition? {
        
        // Load track properties
        let naturalSize = try await sourceTrack.load(.naturalSize)
        let preferredTransform = try await sourceTrack.load(.preferredTransform)
        
        // Calculate actual video size considering transform
        let isVideoPortrait = preferredTransform.a == 0 && abs(preferredTransform.b) == 1
        let videoSize: CGSize
        if isVideoPortrait {
            videoSize = CGSize(width: naturalSize.height, height: naturalSize.width)
        } else {
            videoSize = naturalSize
        }
        
        // Determine output size based on crop preset
        let outputSize = calculateOutputSize(videoSize: videoSize)
        
        // Create video composition
        let videoComposition = AVMutableVideoComposition()
        videoComposition.frameDuration = CMTime(value: 1, timescale: 30)
        videoComposition.renderSize = outputSize
        
        // Create instruction
        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = CMTimeRange(start: .zero, duration: composition.duration)
        
        // Create layer instruction
        let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: compositionTrack)
        
        // Calculate transform for crop
        let transform = calculateTransform(
            videoSize: videoSize,
            outputSize: outputSize,
            preferredTransform: preferredTransform,
            isPortrait: isVideoPortrait
        )
        
        layerInstruction.setTransform(transform, at: .zero)
        
        instruction.layerInstructions = [layerInstruction]
        videoComposition.instructions = [instruction]
        
        return videoComposition
    }
    
    private func calculateOutputSize(videoSize: CGSize) -> CGSize {
        guard let targetAspectRatio = config.cropPreset.aspectRatio else {
            // Original aspect ratio - fit to output size while maintaining aspect
            let videoAspectRatio = videoSize.width / videoSize.height
            
            if videoAspectRatio > 1 {
                // Landscape video
                return CGSize(
                    width: min(videoSize.width, config.outputSize.width),
                    height: min(videoSize.width, config.outputSize.width) / videoAspectRatio
                )
            } else {
                // Portrait video
                return CGSize(
                    width: min(videoSize.height, config.outputSize.height) * videoAspectRatio,
                    height: min(videoSize.height, config.outputSize.height)
                )
            }
        }
        
        // Apply crop preset
        if targetAspectRatio < 1 {
            // Portrait output (9:16)
            let height = config.outputSize.height
            let width = height * targetAspectRatio
            return CGSize(width: width, height: height)
        } else if targetAspectRatio == 1 {
            // Square output
            let size = min(config.outputSize.width, config.outputSize.height)
            return CGSize(width: size, height: size)
        } else {
            // Landscape output (16:9)
            let width = config.outputSize.width
            let height = width / targetAspectRatio
            return CGSize(width: width, height: height)
        }
    }
    
    private func calculateTransform(
        videoSize: CGSize,
        outputSize: CGSize,
        preferredTransform: CGAffineTransform,
        isPortrait: Bool
    ) -> CGAffineTransform {
        
        var transform = preferredTransform
        
        // Scale to fill output size
        let scaleX = outputSize.width / videoSize.width
        let scaleY = outputSize.height / videoSize.height
        let scale = max(scaleX, scaleY)
        
        let scaledWidth = videoSize.width * scale
        let scaledHeight = videoSize.height * scale
        
        // Center the video
        let translateX = (outputSize.width - scaledWidth) / 2
        let translateY = (outputSize.height - scaledHeight) / 2
        
        if isPortrait {
            // Handle portrait video rotation
            transform = CGAffineTransform(rotationAngle: .pi / 2)
                .scaledBy(x: scale, y: scale)
                .translatedBy(x: translateY / scale, y: -translateX / scale - videoSize.width)
        } else {
            transform = CGAffineTransform(scaleX: scale, y: scale)
                .translatedBy(x: translateX / scale, y: translateY / scale)
        }
        
        return transform
    }
}

// MARK: - Errors

enum VideoComposerError: LocalizedError {
    case noVideoTrack
    case compositionFailed
    case exportFailed(String)
    
    var errorDescription: String? {
        switch self {
        case .noVideoTrack:
            return "No video track found in source file"
        case .compositionFailed:
            return "Failed to create video composition"
        case .exportFailed(let message):
            return "Export failed: \(message)"
        }
    }
}
