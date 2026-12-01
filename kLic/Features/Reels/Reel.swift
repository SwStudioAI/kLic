//
//  Reel.swift
//  kLic
//
//  Reel model and related types matching API schema
//  Note: CodingKeys removed - using APIClient's convertFromSnakeCase
//

import Foundation

// MARK: - Reel Model (ReelItem from API)

struct Reel: Codable, Identifiable, Equatable {
    let postId: String
    let author: ReelAuthor
    let video: ReelVideo
    let caption: String?
    let stats: ReelStats
    let viewerState: ReelViewerState
    let createdAt: Date
    
    // Computed property for Identifiable
    var id: String { postId }
    
    /// URL for fast startup (low quality)
    var playbackURL: URL? {
        // Prefer low quality URL for faster startup
        if let lowQualityUrl = video.lowQualityUrl, let url = URL(string: lowQualityUrl) {
            return url
        }
        // Fallback to master playlist
        guard let urlString = video.masterPlaylistUrl else { return nil }
        return URL(string: urlString)
    }
    
    /// High quality URL for when video is ready
    var highQualityURL: URL? {
        guard let urlString = video.masterPlaylistUrl else { return nil }
        return URL(string: urlString)
    }
    
    var thumbnail: URL? {
        guard let urlString = video.thumbnailUrl else { return nil }
        return URL(string: urlString)
    }
    
    static func == (lhs: Reel, rhs: Reel) -> Bool {
        lhs.postId == rhs.postId
    }
}

// MARK: - Reel Video

struct ReelVideo: Codable, Equatable {
    let masterPlaylistUrl: String?
    let thumbnailUrl: String?
    let durationSeconds: Int
    let width: Int?
    let height: Int?
    let lowQualityUrl: String?      // For fast startup
    let previewGifUrl: String?      // NOT USED - too heavy (4MB)
}

// MARK: - Reel Author

struct ReelAuthor: Codable, Equatable {
    let id: String
    let username: String
    let displayName: String?
    let avatarUrl: String?
    let isVerified: Bool
    let isFollowing: Bool
    
    var avatar: URL? {
        guard let urlString = avatarUrl else { return nil }
        return URL(string: urlString)
    }
}

// MARK: - Reel Stats

struct ReelStats: Codable, Equatable {
    let likesCount: Int
    let commentsCount: Int
    let sharesCount: Int
    
    var formattedLikes: String {
        formatCount(likesCount)
    }
    
    var formattedComments: String {
        formatCount(commentsCount)
    }
    
    var formattedShares: String {
        formatCount(sharesCount)
    }
    
    private func formatCount(_ count: Int) -> String {
        switch count {
        case 0..<1000:
            return "\(count)"
        case 1000..<1_000_000:
            return String(format: "%.1fK", Double(count) / 1000)
        default:
            return String(format: "%.1fM", Double(count) / 1_000_000)
        }
    }
}

// MARK: - Reel Viewer State

struct ReelViewerState: Codable, Equatable {
    let liked: Bool
    let saved: Bool
    
    init(liked: Bool = false, saved: Bool = false) {
        self.liked = liked
        self.saved = saved
    }
}

// MARK: - Reels Feed Response

struct ReelsFeedResponse: Codable {
    let items: [Reel]
    let nextCursor: String?
    let hasMore: Bool
    let prefetchUrls: [String]?  // URLs to prefetch (thumbnails only, NOT gifs)
    
    /// Get URLs to prefetch as URL objects
    var urlsToPreload: [URL] {
        guard let urls = prefetchUrls else { return [] }
        return urls.compactMap { URL(string: $0) }
    }
}

// MARK: - Reel Event

enum ReelEventType: String, Codable {
    case viewStart = "view_start"
    case viewEnd = "view_end"
    case skip = "skip"
    case replay = "replay"
    case complete = "complete"
    case share = "share"
    case longWatch = "long_watch"
}

struct ReelEventRequest: Encodable {
    let event: ReelEventType
    let watchMs: Int
    let completionPercent: Int?
    
    init(event: ReelEventType, watchMs: Int, completionPercent: Int? = nil) {
        self.event = event
        self.watchMs = watchMs
        self.completionPercent = completionPercent
    }
}

struct ReelEventResponse: Codable {
    let success: Bool
    let eventId: String?
}

// MARK: - Reaction

struct CreateReactionRequest: Encodable {
    let type: String // "like" or "save"
}