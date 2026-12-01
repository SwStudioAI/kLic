//
//  MusicPickerService.swift
//  kLic
//
//  Service for picking music from device
//

import Foundation
import MediaPlayer
import UniformTypeIdentifiers
import Combine
import AVFoundation
import UIKit

// MARK: - Music Item

struct MusicItem: Identifiable {
    let id = UUID()
    let url: URL
    let title: String
    let artist: String?
    let duration: TimeInterval
}

// MARK: - Music Picker Coordinator

@MainActor
final class MusicPickerCoordinator: NSObject, ObservableObject {
    @Published var selectedMusic: MusicItem?
    @Published var isPresented = false
    
    private var continuation: CheckedContinuation<MusicItem?, Never>?
    
    func pickMusic() async -> MusicItem? {
        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            self.isPresented = true
        }
    }
    
    func handleSelection(_ mediaItem: MPMediaItem) {
        guard let url = mediaItem.assetURL else {
            continuation?.resume(returning: nil)
            continuation = nil
            return
        }
        
        let item = MusicItem(
            url: url,
            title: mediaItem.title ?? "Unknown",
            artist: mediaItem.artist,
            duration: mediaItem.playbackDuration
        )
        
        selectedMusic = item
        continuation?.resume(returning: item)
        continuation = nil
        isPresented = false
    }
    
    func handleCancellation() {
        continuation?.resume(returning: nil)
        continuation = nil
        isPresented = false
    }
}

// MARK: - Audio File Importer

actor AudioFileImporter {
    
    static let supportedTypes: [UTType] = [
        .mp3,
        .mpeg4Audio,
        .wav,
        .aiff,
        UTType(filenameExtension: "m4a") ?? .audio
    ]
    
    func importAudio(from sourceURL: URL) async throws -> MusicItem {
        let fileName = sourceURL.lastPathComponent
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let destinationURL = documentsPath.appendingPathComponent("music_\(UUID().uuidString)_\(fileName)")
        
        let accessing = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if accessing {
                sourceURL.stopAccessingSecurityScopedResource()
            }
        }
        
        try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
        
        let asset = AVAsset(url: destinationURL)
        let duration = try await asset.load(.duration).seconds
        
        var title = sourceURL.deletingPathExtension().lastPathComponent
        var artist: String?
        
        if let metadata = try? await asset.load(.commonMetadata) {
            for item in metadata {
                if let key = item.commonKey {
                    switch key {
                    case .commonKeyTitle:
                        if let value = try? await item.load(.stringValue) {
                            title = value
                        }
                    case .commonKeyArtist:
                        artist = try? await item.load(.stringValue)
                    default:
                        break
                    }
                }
            }
        }
        
        return MusicItem(
            url: destinationURL,
            title: title,
            artist: artist,
            duration: duration
        )
    }
    
    func cleanupTempFiles() {
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        
        do {
            let files = try FileManager.default.contentsOfDirectory(at: documentsPath, includingPropertiesForKeys: nil)
            for file in files where file.lastPathComponent.hasPrefix("music_") {
                try? FileManager.default.removeItem(at: file)
            }
        } catch {
            print("Failed to cleanup temp music files: \(error)")
        }
    }
}
