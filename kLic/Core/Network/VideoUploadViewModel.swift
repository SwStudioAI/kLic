//
//  VideoUploadViewModel.swift
//  kLic
//
//  ViewModel for handling video uploads
//

import Foundation
import SwiftUI
import Combine

// MARK: - Upload Error

enum UploadError: LocalizedError {
    case fileNotFound
    case invalidUploadURL
    case initFailed(String)
    case uploadFailed(String)
    case completeFailed(String)
    case notAuthenticated
    case networkUnavailable
    case serverError(code: Int, message: String)
    case serverUnavailable
    case unknown(String)
    
    var errorDescription: String? {
        switch self {
        case .fileNotFound:
            return "Video file not found"
        case .invalidUploadURL:
            return "Invalid upload URL received from server"
        case .initFailed(let msg):
            return "Failed to initialize upload: \(msg)"
        case .uploadFailed(let msg):
            return "Upload failed: \(msg)"
        case .completeFailed(let msg):
            return "Failed to complete upload: \(msg)"
        case .notAuthenticated:
            return "Please log in to upload videos"
        case .networkUnavailable:
            return "Network unavailable. Please check your connection."
        case .serverError(let code, _):
            if code == 500 {
                return "Server is temporarily unavailable. Please try again later."
            }
            return "Server error. Please try again."
        case .serverUnavailable:
            return "Server is temporarily unavailable. Please try again later."
        case .unknown(let msg):
            return msg
        }
    }
}

// MARK: - Video Upload State

enum VideoUploadState: Equatable {
    case idle
    case preparing
    case uploading(progress: Double)
    case creatingPost
    case success
    case failed(String)
    
    var isActive: Bool {
        switch self {
        case .preparing, .uploading, .creatingPost:
            return true
        case .idle, .success, .failed:
            return false
        }
    }
    
    static func == (lhs: VideoUploadState, rhs: VideoUploadState) -> Bool {
        switch (lhs, rhs) {
        case (.idle, .idle):
            return true
        case (.preparing, .preparing):
            return true
        case (.uploading(let p1), .uploading(let p2)):
            return p1 == p2
        case (.creatingPost, .creatingPost):
            return true
        case (.success, .success):
            return true
        case (.failed(let e1), .failed(let e2)):
            return e1 == e2
        default:
            return false
        }
    }
}

// MARK: - Video Upload View Model

@MainActor
final class VideoUploadViewModel: ObservableObject {
    @Published var uploadState: VideoUploadState = .idle
    @Published var uploadProgress: Double = 0.0
    
    private let streamService = StreamService()
    private let tusClient = TUSClient()
    
    func uploadVideo(
        fileURL: URL,
        caption: String,
        visibility: String = "public"
    ) async throws -> String {
        uploadState = .preparing
        
        do {
            // Verify user is authenticated
            guard TokenStore.shared.isLoggedIn else {
                throw UploadError.notAuthenticated
            }
            
            // Validate file exists
            guard FileManager.default.fileExists(atPath: fileURL.path) else {
                throw UploadError.fileNotFound
            }
            
            // Get filename from URL
            let filename = fileURL.lastPathComponent
            print("📤 Starting upload for: \(filename)")
            
            // Initialize upload with backend to get TUS upload URL
            let initResponse: StreamInitResponse
            do {
                initResponse = try await streamService.initializeUpload(
                    filename: filename,
                    contentType: "video/mp4",
                    maxDuration: 180
                )
                print("✅ Got upload URL: \(initResponse.uploadUrl)")
            } catch let error as APIError {
                print("❌ API Error initializing upload: \(error)")
                switch error {
                case .unauthorized:
                    throw UploadError.notAuthenticated
                case .httpError(let code, let data):
                    let body = data.flatMap { String(data: $0, encoding: .utf8) } ?? "Unknown"
                    throw UploadError.serverError(code: code, message: body)
                case .networkError:
                    throw UploadError.networkUnavailable
                default:
                    throw UploadError.initFailed(error.localizedDescription)
                }
            } catch {
                print("❌ Failed to initialize upload: \(error)")
                throw UploadError.initFailed(error.localizedDescription)
            }
            
            guard let uploadURL = URL(string: initResponse.uploadUrl) else {
                throw UploadError.invalidUploadURL
            }
            
            // Upload video using TUS protocol
            uploadState = .uploading(progress: 0.0)
            
            do {
                try await tusClient.upload(
                    fileURL: fileURL,
                    to: uploadURL,
                    onProgress: { [weak self] progress in
                        Task { @MainActor in
                            self?.uploadProgress = progress.progress
                            self?.uploadState = .uploading(progress: progress.progress)
                        }
                    }
                )
                print("✅ TUS upload completed")
            } catch {
                print("❌ TUS upload failed: \(error)")
                throw UploadError.uploadFailed(error.localizedDescription)
            }
            
            // Complete upload
            let completeResponse: StreamCompleteResponse
            do {
                completeResponse = try await streamService.completeUpload(videoId: initResponse.videoId)
                print("✅ Upload completed on server")
            } catch {
                print("❌ Failed to complete upload: \(error)")
                throw UploadError.completeFailed(error.localizedDescription)
            }
            
            // Wait for video to be ready (poll status)
            uploadState = .creatingPost
            print("⏳ Waiting for video to be ready...")
            
            do {
                let _ = try await streamService.pollUntilReady(
                    videoId: initResponse.videoId,
                    timeout: 120, // 2 minutes timeout
                    interval: 3
                ) { status in
                    print("📊 Video status: \(status.status), ready: \(status.readyToStream)")
                }
                print("✅ Video is ready to stream")
            } catch {
                print("⚠️ Video not ready yet, creating post anyway: \(error)")
                // Continue anyway - the video might still process
            }
            
            // Create reel/post
            do {
                let reelResponse = try await streamService.createReel(
                    videoId: initResponse.videoId,
                    cloudflareUid: initResponse.cloudflareUid,
                    caption: caption.isEmpty ? nil : caption,
                    thumbnailTime: nil
                )
                print("✅ Reel created with ID: \(reelResponse.id)")
            } catch {
                print("❌ Failed to create reel: \(error)")
                throw UploadError.completeFailed("Failed to create post: \(error.localizedDescription)")
            }
            
            uploadState = .success
            return initResponse.videoId
            
        } catch let error as UploadError {
            uploadState = .failed(error.localizedDescription)
            throw error
        } catch {
            let errorMessage = "Upload failed: \(error.localizedDescription)"
            uploadState = .failed(errorMessage)
            throw UploadError.unknown(errorMessage)
        }
    }
    
    func reset() {
        uploadState = .idle
        uploadProgress = 0.0
    }
    
    /// Start upload process (wrapper for use from UI)
    func startUpload(fileURL: URL, caption: String, visibility: String = "public") {
        Task {
            do {
                _ = try await uploadVideo(fileURL: fileURL, caption: caption, visibility: visibility)
            } catch {
                // Error already handled in uploadVideo
                print("❌ Upload failed: \(error.localizedDescription)")
            }
        }
    }
}
