//
//  ChatModels.swift
//  kLic
//
//  Models for chat conversations and messages
//

import Foundation

// MARK: - Conversation Model

struct Conversation: Codable, Identifiable, Equatable, Hashable {
    let id: String
    let type: ConversationType
    let participants: [ChatParticipant]
    let lastMessage: ChatMessage?
    let unreadCount: Int
    let createdAt: Date
    let updatedAt: Date
    
    var displayName: String {
        // For direct chats, show the other participant's name
        if type == .direct, let other = participants.first(where: { $0.id != currentUserId }) {
            return other.displayName ?? other.username
        }
        // For groups, could return group name
        return participants.map { $0.username }.joined(separator: ", ")
    }
    
    var displayAvatar: URL? {
        if type == .direct, let other = participants.first(where: { $0.id != currentUserId }) {
            return other.avatar
        }
        return nil
    }
    
    // Helper to get current user id (will be set from outside)
    private var currentUserId: String {
        TokenStore.shared.userId ?? ""
    }
    
    static func == (lhs: Conversation, rhs: Conversation) -> Bool {
        lhs.id == rhs.id
    }
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

// MARK: - Conversation Type

enum ConversationType: String, Codable {
    case direct
    case group
}

// MARK: - Chat Participant

struct ChatParticipant: Codable, Identifiable, Equatable, Hashable {
    let id: String
    let username: String
    let displayName: String?
    let avatarUrl: String?
    let isVerified: Bool
    
    var avatar: URL? {
        guard let urlString = avatarUrl else { return nil }
        return URL(string: urlString)
    }
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

// MARK: - Chat Message

struct ChatMessage: Codable, Identifiable, Equatable, Hashable {
    let id: String
    let conversationId: String
    let senderId: String
    let type: MessageType
    let text: String?
    let mediaUrl: String?
    let createdAt: Date
    let readAt: Date?
    let sender: ChatParticipant?
    
    var isFromCurrentUser: Bool {
        senderId == TokenStore.shared.userId
    }
    
    static func == (lhs: ChatMessage, rhs: ChatMessage) -> Bool {
        lhs.id == rhs.id
    }
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

// MARK: - Message Type

enum MessageType: String, Codable {
    case text
    case image
    case video
    case audio
}

// MARK: - Conversations Response

struct ConversationsResponse: Codable {
    let items: [Conversation]
    let nextCursor: String?
    let hasMore: Bool
}

// MARK: - Messages Response

struct MessagesResponse: Codable {
    let items: [ChatMessage]
    let nextCursor: String?
    let hasMore: Bool
}

// MARK: - Create Conversation Request

struct CreateConversationRequest: Encodable {
    let type: String
    let participantIds: [String]
    
    enum CodingKeys: String, CodingKey {
        case type
        case participantIds = "participant_ids"
    }
}

// MARK: - Create Conversation Response

struct CreateConversationResponse: Codable {
    let id: String
    let type: String
    let createdAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id
        case type
        case createdAt = "created_at"
    }
}

// MARK: - Send Message Request

struct SendMessageRequest: Encodable {
    let type: String
    let text: String?
    let mediaUrl: String?
    
    enum CodingKeys: String, CodingKey {
        case type
        case text
        case mediaUrl = "media_url"
    }
}

// MARK: - Send Message Response

struct SendMessageResponse: Codable {
    let id: String
    let conversationId: String
    let text: String?
    let createdAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id
        case conversationId = "conversation_id"
        case text
        case createdAt = "created_at"
    }
}
