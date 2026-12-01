//
//  StreamService.swift
//  kLic
//
//  Service for interacting with Cloudflare Stream via backend API
//

import Foundation

// MARK: - Stream Init Request

struct StreamInitRequest: Codable {
    let filename: String
    let contentType: String
    let maxDurationSeconds: Int
    
    enum CodingKeys: String, CodingKey {
        case filename
        case contentType = "content_type"
        case maxDurationSeconds = "max_duration_seconds"
    }
}

// MARK: - Stream Service

actor StreamService {
    
    private let apiClient = APIClient.shared
    
    // MARK: - Initialize Upload
    
    /// Initialize a new stream upload
    /// POST /api/v1/media/stream/init
    func initializeUpload(filename: String, contentType: String = "video/mp4", maxDuration: Int = 180) async throws -> StreamInitResponse {
        let request = StreamInitRequest(
            filename: filename,
            contentType: contentType,
            maxDurationSeconds: maxDuration
        )
        
        // Use standard encoder - CodingKeys in StreamInitRequest handles snake_case
        let body = try JSONEncoder().encode(request)
        print("📤 Stream init request: \(String(data: body, encoding: .utf8) ?? "")")
        print("📤 Auth token present: \(TokenStore.shared.accessToken != nil)")
        
        let endpoint = APIEndpoint(
            path: "/api/v1/media/stream/init",
            method: .post,
            body: body,
            requiresAuth: true
        )
        
        // Get raw data first to debug
        let data = try await apiClient.requestData(endpoint)
        let responseString = String(data: data, encoding: .utf8) ?? "no data"
        print("📥 Stream init response: \(responseString)")
        
        // Decode - StreamInitResponse handles both snake_case and camelCase
        let decoder = JSONDecoder()
        do {
            return try decoder.decode(StreamInitResponse.self, from: data)
        } catch {
            print("❌ Failed to decode StreamInitResponse: \(error)")
            print("📥 Raw response was: \(responseString)")
            throw StreamError.invalidResponse
        }
    }
    
    // MARK: - Complete Upload
    
    /// Mark upload as complete
    /// POST /api/v1/media/stream/complete
    func completeUpload(videoId: String) async throws -> StreamCompleteResponse {
        let body = try JSONEncoder().encode(StreamCompleteRequest(videoId: videoId))
        print("📤 Stream complete request: \(String(data: body, encoding: .utf8) ?? "")")
        
        let endpoint = APIEndpoint(
            path: "/api/v1/media/stream/complete",
            method: .post,
            body: body,
            requiresAuth: true
        )
        
        do {
            let data = try await apiClient.requestData(endpoint)
            print("📥 Stream complete response: \(String(data: data, encoding: .utf8) ?? "no data")")
            
            // Don't use keyDecodingStrategy - model has its own CodingKeys
            let decoder = JSONDecoder()
            return try decoder.decode(StreamCompleteResponse.self, from: data)
        } catch {
            print("❌ Stream complete failed: \(error)")
            throw error
        }
    }
    
    // MARK: - Get Status
    
    /// Get stream processing status
    /// GET /api/v1/media/stream/{id}/status
    func getStatus(videoId: String) async throws -> StreamStatusResponse {
        print("📊 Checking video status for: \(videoId)")
        
        let endpoint = APIEndpoint(
            path: "/api/v1/media/stream/\(videoId)/status",
            method: .get,
            requiresAuth: true
        )
        
        do {
            let data = try await apiClient.requestData(endpoint)
            print("📊 Status response: \(String(data: data, encoding: .utf8) ?? "no data")")
            
            let decoder = JSONDecoder()
            return try decoder.decode(StreamStatusResponse.self, from: data)
        } catch {
            print("❌ Get status failed: \(error)")
            throw error
        }
    }
    
    // MARK: - Poll Until Ready
    
    /// Poll status until video is ready to stream or timeout
    func pollUntilReady(
        videoId: String,
        timeout: TimeInterval = 300,
        interval: TimeInterval = 3,
        onStatusUpdate: @escaping (StreamStatusResponse) -> Void
    ) async throws -> StreamStatusResponse {
        let startTime = Date()
        
        while true {
            if Date().timeIntervalSince(startTime) > timeout {
                throw StreamError.processingTimeout
            }
            
            let status = try await getStatus(videoId: videoId)
            onStatusUpdate(status)
            
            if status.readyToStream {
                return status
            }
            
            if status.status == "error" {
                throw StreamError.processingFailed(status.errorMessage ?? "Video processing failed")
            }
            
            try await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
        }
    }
    
    // MARK: - Create Post/Reel
    
    /// Create a post/reel from uploaded video
    /// - Parameters:
    ///   - videoId: Internal video ID from our backend
    ///   - cloudflareUid: Optional Cloudflare Stream UID (may be needed for media association)
    ///   - caption: Post caption/text
    ///   - thumbnailTime: Optional thumbnail time
    func createReel(videoId: String, cloudflareUid: String? = nil, caption: String?, thumbnailTime: Double?) async throws -> CreateReelResponse {
        // Build request body for /api/v1/posts endpoint
        struct CreatePostRequest: Encodable {
            let text: String
            let visibility: String
            let mediaIds: [String]
            let videoId: String?
            
            enum CodingKeys: String, CodingKey {
                case text
                case visibility
                case mediaIds = "media_ids"
                case videoId = "video_id"
            }
        }
        
        // Try using videoId in media_ids (our backend's internal ID)
        // Also include video_id field in case backend expects it separately
        let request = CreatePostRequest(
            text: caption ?? "",
            visibility: "public",
            mediaIds: [videoId],
            videoId: videoId
        )
        
        let body = try JSONEncoder().encode(request)
        print("📤 Create post request: \(String(data: body, encoding: .utf8) ?? "")")
        print("📤 Using videoId: \(videoId), cloudflareUid: \(cloudflareUid ?? "nil")")
        
        let endpoint = APIEndpoint(
            path: "/api/v1/posts",
            method: .post,
            body: body,
            requiresAuth: true
        )
        
        do {
            let data = try await apiClient.requestData(endpoint)
            print("📥 Create post response: \(String(data: data, encoding: .utf8) ?? "no data")")
            
            // Parse response - the posts endpoint may return a different format
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            
            // Try to decode as CreateReelResponse, fallback to simple id extraction
            if let response = try? decoder.decode(CreateReelResponse.self, from: data) {
                return response
            }
            
            // Alternative: try to extract just the id
            struct SimplePostResponse: Decodable {
                let id: String
            }
            
            if let simpleResponse = try? decoder.decode(SimplePostResponse.self, from: data) {
                return CreateReelResponse(id: simpleResponse.id, videoId: videoId, playbackUrl: nil, status: "created")
            }
            
            throw StreamError.invalidResponse
        } catch {
            print("❌ Create post failed: \(error)")
            throw error
        }
    }
}

// MARK: - Stream Errors

enum StreamError: LocalizedError {
    case initFailed(String)
    case uploadFailed(String)
    case completeFailed(String)
    case processingFailed(String)
    case processingTimeout
    case invalidResponse
    
    var errorDescription: String? {
        switch self {
        case .initFailed(let msg): return "Failed to initialize upload: \(msg)"
        case .uploadFailed(let msg): return "Upload failed: \(msg)"
        case .completeFailed(let msg): return "Failed to complete upload: \(msg)"
        case .processingFailed(let msg): return "Processing failed: \(msg)"
        case .processingTimeout: return "Video processing timed out. Please try again."
        case .invalidResponse: return "Invalid server response"
        }
    }
}
