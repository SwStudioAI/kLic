//
//  ThumbnailService.swift
//  kLic
//
//  Service for generating video thumbnails
//

import AVFoundation
import UIKit

actor ThumbnailService {
    
    private var imageGenerator: AVAssetImageGenerator?
    
    // MARK: - Generate Single Thumbnail
    
    func generateThumbnail(from url: URL, at time: Double) async -> UIImage? {
        print("🖼️ [ThumbnailService] generateThumbnail started at time: \(String(format: "%.2f", time))s")
        let startTime = CFAbsoluteTimeGetCurrent()
        
        let asset = AVAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        generator.maximumSize = CGSize(width: 512, height: 512)
        
        let cmTime = CMTime(seconds: time, preferredTimescale: 600)
        
        do {
            let (cgImage, _) = try await generator.image(at: cmTime)
            let elapsed = CFAbsoluteTimeGetCurrent() - startTime
            print("🖼️ [ThumbnailService] Thumbnail generated in \(String(format: "%.2f", elapsed))s")
            return UIImage(cgImage: cgImage)
        } catch {
            print("❌ [ThumbnailService] Thumbnail generation failed: \(error)")
            return nil
        }
    }
    
    // MARK: - Generate Timeline Thumbnails
    
    func generateTimelineThumbnails(
        from url: URL,
        count: Int,
        startTime: Double = 0,
        endTime: Double? = nil
    ) async -> [UIImage] {
        let asset = AVAsset(url: url)
        
        guard let duration = try? await asset.load(.duration).seconds else {
            return []
        }
        
        let end = endTime ?? duration
        let interval = (end - startTime) / Double(count)
        
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.5, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.5, preferredTimescale: 600)
        generator.maximumSize = CGSize(width: 100, height: 100)
        
        self.imageGenerator = generator
        
        var thumbnails: [UIImage] = []
        
        for i in 0..<count {
            let time = startTime + (Double(i) * interval)
            let cmTime = CMTime(seconds: time, preferredTimescale: 600)
            
            do {
                let (cgImage, _) = try await generator.image(at: cmTime)
                thumbnails.append(UIImage(cgImage: cgImage))
            } catch {
                // Use placeholder for failed thumbnails
                if let placeholder = UIImage(systemName: "film") {
                    thumbnails.append(placeholder)
                }
            }
        }
        
        return thumbnails
    }
    
    // MARK: - Generate Cover Image (High Quality)
    
    func generateCoverImage(from url: URL, at time: Double, maxSize: CGSize = CGSize(width: 1080, height: 1920)) async -> UIImage? {
        let asset = AVAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        generator.maximumSize = maxSize
        
        let cmTime = CMTime(seconds: time, preferredTimescale: 600)
        
        do {
            let (cgImage, _) = try await generator.image(at: cmTime)
            return UIImage(cgImage: cgImage)
        } catch {
            print("❌ Cover image generation failed: \(error)")
            return nil
        }
    }
    
    func cancel() {
        imageGenerator?.cancelAllCGImageGeneration()
        imageGenerator = nil
    }
}
