//
//  CommentModels.swift
//  kLic
//
//  Models for comments on posts/reels
//

import Foundation

// MARK: - Comment Model

struct Comment: Codable, Identifiable, Equatable {
    let id: String
    let postId: String
    let userId: String
    let text: String
    let parentId: String?
    let createdAt: Date
    let updatedAt: Date?
    let user: CommentUser
    
    // These might be optional if API doesn't always return them
    let likesCount: Int?
    let repliesCount: Int?
    let isLiked: Bool?
    
    // Computed properties with defaults for safe access
    var likes: Int { likesCount ?? 0 }
    var replies: Int { repliesCount ?? 0 }
    var liked: Bool { isLiked ?? false }
    
    static func == (lhs: Comment, rhs: Comment) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - Comment User

struct CommentUser: Codable, Equatable {
    let id: String
    let username: String
    let displayName: String?
    let avatarUrl: String?
    let isVerified: Bool?
    
    var avatar: URL? {
        guard let urlString = avatarUrl else { return nil }
        return URL(string: urlString)
    }
    
    var verified: Bool { isVerified ?? false }
}

// MARK: - Comments Response

struct CommentsResponse: Codable {
    let items: [Comment]
    let nextCursor: String?
    let hasMore: Bool
    let totalCount: Int?
}

// MARK: - Create Comment Request

struct CreateCommentRequest: Encodable {
    let text: String
    let parentId: String?
    
    enum CodingKeys: String, CodingKey {
        case text
        case parentId = "parent_id"
    }
}

// MARK: - Create Comment Response

struct CreateCommentResponse: Codable {
    let id: String
    let postId: String?
    let text: String
    let createdAt: Date?
}
