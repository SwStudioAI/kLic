//
//  StreamModels.swift
//  kLic
//
//  Cloudflare Stream API response models
//

import Foundation

// MARK: - Stream Init Response
/// Response from POST /api/v1/media/stream/init
struct StreamInitResponse: Decodable {
    let videoId: String
    let cloudflareUid: String
    let uploadUrl: String
    let expiresInSeconds: Int?
    
    // Custom decoder to handle both snake_case and camelCase
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: DynamicCodingKeys.self)
        
        // Try snake_case first, then camelCase for videoId
        if let value = try? container.decode(String.self, forKey: DynamicCodingKeys(stringValue: "video_id")!) {
            videoId = value
        } else if let value = try? container.decode(String.self, forKey: DynamicCodingKeys(stringValue: "videoId")!) {
            videoId = value
        } else {
            throw DecodingError.keyNotFound(DynamicCodingKeys(stringValue: "video_id")!, DecodingError.Context(codingPath: container.codingPath, debugDescription: "Missing video_id or videoId"))
        }
        
        // cloudflareUid
        if let value = try? container.decode(String.self, forKey: DynamicCodingKeys(stringValue: "cloudflare_uid")!) {
            cloudflareUid = value
        } else if let value = try? container.decode(String.self, forKey: DynamicCodingKeys(stringValue: "cloudflareUid")!) {
            cloudflareUid = value
        } else {
            throw DecodingError.keyNotFound(DynamicCodingKeys(stringValue: "cloudflare_uid")!, DecodingError.Context(codingPath: container.codingPath, debugDescription: "Missing cloudflare_uid or cloudflareUid"))
        }
        
        // uploadUrl
        if let value = try? container.decode(String.self, forKey: DynamicCodingKeys(stringValue: "upload_url")!) {
            uploadUrl = value
        } else if let value = try? container.decode(String.self, forKey: DynamicCodingKeys(stringValue: "uploadUrl")!) {
            uploadUrl = value
        } else {
            throw DecodingError.keyNotFound(DynamicCodingKeys(stringValue: "upload_url")!, DecodingError.Context(codingPath: container.codingPath, debugDescription: "Missing upload_url or uploadUrl"))
        }
        
        // expiresInSeconds (optional)
        if let value = try? container.decode(Int.self, forKey: DynamicCodingKeys(stringValue: "expires_in_seconds")!) {
            expiresInSeconds = value
        } else if let value = try? container.decode(Int.self, forKey: DynamicCodingKeys(stringValue: "expiresInSeconds")!) {
            expiresInSeconds = value
        } else {
            expiresInSeconds = nil
        }
    }
}

// Dynamic CodingKeys for flexible key matching
struct DynamicCodingKeys: CodingKey {
    var stringValue: String
    var intValue: Int?
    
    init?(stringValue: String) {
        self.stringValue = stringValue
        self.intValue = nil
    }
    
    init?(intValue: Int) {
        self.stringValue = String(intValue)
        self.intValue = intValue
    }
}

// MARK: - Stream Complete Response
/// Response from POST /api/v1/media/stream/complete
/// Note: This has a different structure than StreamStatusResponse
struct StreamCompleteResponse: Codable {
    let videoId: String
    let cloudflareUid: String
    let status: String
    let readyToStream: Bool
    let durationSeconds: Double?
    let thumbnailUrl: String?
    let playbackHlsUrl: String?
    let playbackDashUrl: String?
    let errorMessage: String?
    let createdAt: String?
    
    enum CodingKeys: String, CodingKey {
        case videoId = "video_id"
        case cloudflareUid = "cloudflare_uid"
        case status
        case readyToStream = "ready_to_stream"
        case durationSeconds = "duration_seconds"
        case thumbnailUrl = "thumbnail_url"
        case playbackHlsUrl = "playback_hls_url"
        case playbackDashUrl = "playback_dash_url"
        case errorMessage = "error_message"
        case createdAt = "created_at"
    }
}

// MARK: - Stream Status Response
/// Response from GET /api/v1/media/stream/{id}/status
struct StreamStatusResponse: Codable {
    let videoId: String
    let cloudflareUid: String
    let status: String
    let readyToStream: Bool
    let durationSeconds: Double?
    let thumbnailUrl: String?
    let playbackHlsUrl: String?
    let playbackDashUrl: String?
    let errorMessage: String?
    let createdAt: String?
    
    enum CodingKeys: String, CodingKey {
        case videoId = "video_id"
        case cloudflareUid = "cloudflare_uid"
        case status
        case readyToStream = "ready_to_stream"
        case durationSeconds = "duration_seconds"
        case thumbnailUrl = "thumbnail_url"
        case playbackHlsUrl = "playback_hls_url"
        case playbackDashUrl = "playback_dash_url"
        case errorMessage = "error_message"
        case createdAt = "created_at"
    }
    
    var isProcessing: Bool {
        !readyToStream && status != "error"
    }
}

// MARK: - Stream Complete Request
struct StreamCompleteRequest: Codable {
    let videoId: String
    
    enum CodingKeys: String, CodingKey {
        case videoId = "video_id"
    }
}

// MARK: - Create Reel Request
struct CreateReelRequest: Codable {
    let videoId: String
    let caption: String?
    let thumbnailTime: Double?
    
    enum CodingKeys: String, CodingKey {
        case videoId = "video_id"
        case caption
        case thumbnailTime = "thumbnail_time"
    }
}

// MARK: - Create Reel Response
struct CreateReelResponse: Codable {
    let id: String
    let videoId: String?
    let playbackUrl: String?
    let status: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case videoId = "video_id"
        case playbackUrl = "playback_url"
        case status
    }
    
    init(id: String, videoId: String?, playbackUrl: String?, status: String?) {
        self.id = id
        self.videoId = videoId
        self.playbackUrl = playbackUrl
        self.status = status
    }
}
