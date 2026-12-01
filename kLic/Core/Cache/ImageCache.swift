//
//  ImageCache.swift
//  kLic
//
//  Simple image cache using NSCache with disk persistence
//

import SwiftUI
import Foundation
import Combine

// MARK: - Image Cache

final class ImageCache {
    static let shared = ImageCache()
    
    private let memoryCache = NSCache<NSString, UIImage>()
    private let fileManager = FileManager.default
    private let cacheDirectory: URL
    
    private init() {
        // Setup cache directory
        let paths = fileManager.urls(for: .cachesDirectory, in: .userDomainMask)
        cacheDirectory = paths[0].appendingPathComponent("ImageCache", isDirectory: true)
        
        try? fileManager.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        
        // Configure memory cache
        memoryCache.countLimit = 100
        memoryCache.totalCostLimit = 50 * 1024 * 1024 // 50 MB
    }
    
    // MARK: - Public Methods
    
    /// Get image from cache
    func get(for url: URL) -> UIImage? {
        let key = cacheKey(for: url)
        
        // Check memory cache first
        if let image = memoryCache.object(forKey: key as NSString) {
            return image
        }
        
        // Check disk cache
        if let image = loadFromDisk(key: key) {
            // Store in memory for faster access
            memoryCache.setObject(image, forKey: key as NSString)
            return image
        }
        
        return nil
    }
    
    /// Store image in cache
    func set(_ image: UIImage, for url: URL) {
        let key = cacheKey(for: url)
        
        // Store in memory
        memoryCache.setObject(image, forKey: key as NSString)
        
        // Store on disk asynchronously
        Task.detached(priority: .utility) { [weak self] in
            self?.saveToDisk(image: image, key: key)
        }
    }
    
    /// Cache raw data directly (for prefetch)
    func cache(_ data: Data, for url: URL) {
        guard let image = UIImage(data: data) else { return }
        set(image, for: url)
    }
    
    /// Clear all cached images
    func clear() {
        memoryCache.removeAllObjects()
        try? fileManager.removeItem(at: cacheDirectory)
        try? fileManager.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
    }
    
    // MARK: - Private Methods
    
    private func cacheKey(for url: URL) -> String {
        return url.absoluteString.data(using: .utf8)?.base64EncodedString() ?? url.absoluteString
    }
    
    private func diskPath(for key: String) -> URL {
        return cacheDirectory.appendingPathComponent(key)
    }
    
    private func loadFromDisk(key: String) -> UIImage? {
        let path = diskPath(for: key)
        guard let data = try? Data(contentsOf: path),
              let image = UIImage(data: data) else {
            return nil
        }
        return image
    }
    
    private func saveToDisk(image: UIImage, key: String) {
        let path = diskPath(for: key)
        guard let data = image.jpegData(compressionQuality: 0.8) else { return }
        try? data.write(to: path)
    }
}

// MARK: - Async Image Loader

@MainActor
final class AsyncImageLoader: ObservableObject {
    @Published var image: UIImage?
    @Published var isLoading = false
    @Published var error: Error?
    
    private var url: URL?
    private var task: Task<Void, Never>?
    
    func load(from url: URL) {
        // Cancel previous task
        task?.cancel()
        
        self.url = url
        
        // Check cache first
        if let cached = ImageCache.shared.get(for: url) {
            self.image = cached
            return
        }
        
        isLoading = true
        error = nil
        
        task = Task {
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                
                guard !Task.isCancelled else { return }
                
                guard let uiImage = UIImage(data: data) else {
                    throw URLError(.cannotDecodeContentData)
                }
                
                // Cache the image
                ImageCache.shared.set(uiImage, for: url)
                
                self.image = uiImage
                self.isLoading = false
            } catch {
                guard !Task.isCancelled else { return }
                self.error = error
                self.isLoading = false
            }
        }
    }
    
    func cancel() {
        task?.cancel()
    }
}

// MARK: - Cached Async Image View

struct CachedAsyncImage<Content: View, Placeholder: View>: View {
    @StateObject private var loader = AsyncImageLoader()
    
    let url: URL?
    let content: (Image) -> Content
    let placeholder: () -> Placeholder
    
    init(
        url: URL?,
        @ViewBuilder content: @escaping (Image) -> Content,
        @ViewBuilder placeholder: @escaping () -> Placeholder
    ) {
        self.url = url
        self.content = content
        self.placeholder = placeholder
    }
    
    var body: some View {
        Group {
            if let image = loader.image {
                content(Image(uiImage: image))
            } else {
                placeholder()
            }
        }
        .onAppear {
            if let url = url {
                loader.load(from: url)
            }
        }
        .onDisappear {
            loader.cancel()
        }
        .onChange(of: url) { _, newURL in
            if let newURL = newURL {
                loader.load(from: newURL)
            }
        }
    }
}
