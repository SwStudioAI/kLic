//
//  ChatService.swift
//  kLic
//
//  Service for handling chat conversations and messages
//

import Foundation

@MainActor
final class ChatService {
    static let shared = ChatService()
    
    private let apiClient = APIClient.shared
    
    private init() {}
    
    // MARK: - Conversations
    
    /// Fetch all conversations for the current user
    func fetchConversations(cursor: String? = nil, limit: Int = 20) async throws -> ConversationsResponse {
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "limit", value: "\(limit)")
        ]
        
        if let cursor = cursor {
            queryItems.append(URLQueryItem(name: "cursor", value: cursor))
        }
        
        let endpoint = APIEndpoint(
            path: "/api/v1/chat/conversations",
            queryItems: queryItems,
            requiresAuth: true
        )
        
        let data = try await apiClient.requestData(endpoint)
        print("💬 [ChatService] Fetched conversations")
        
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        
        return try decoder.decode(ConversationsResponse.self, from: data)
    }
    
    /// Create a new conversation (direct or group)
    func createConversation(type: ConversationType, participantIds: [String]) async throws -> CreateConversationResponse {
        let request = CreateConversationRequest(type: type.rawValue, participantIds: participantIds)
        
        let encoder = JSONEncoder()
        let body = try encoder.encode(request)
        
        print("💬 [ChatService] Creating conversation with \(participantIds.count) participants")
        
        let endpoint = APIEndpoint(
            path: "/api/v1/chat/conversations",
            method: .post,
            body: body,
            requiresAuth: true
        )
        
        let data = try await apiClient.requestData(endpoint)
        
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        
        let response = try decoder.decode(CreateConversationResponse.self, from: data)
        print("💬 [ChatService] Conversation created with ID: \(response.id)")
        
        return response
    }
    
    /// Get or create a direct conversation with a user
    func getOrCreateDirectConversation(with userId: String) async throws -> String {
        // First try to find existing conversation
        let conversations = try await fetchConversations()
        
        if let existing = conversations.items.first(where: { conversation in
            conversation.type == .direct &&
            conversation.participants.contains(where: { $0.id == userId })
        }) {
            return existing.id
        }
        
        // Create new conversation
        let response = try await createConversation(type: .direct, participantIds: [userId])
        return response.id
    }
    
    // MARK: - Messages
    
    /// Fetch messages for a conversation
    func fetchMessages(conversationId: String, cursor: String? = nil, limit: Int = 50) async throws -> MessagesResponse {
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "limit", value: "\(limit)")
        ]
        
        if let cursor = cursor {
            queryItems.append(URLQueryItem(name: "cursor", value: cursor))
        }
        
        let endpoint = APIEndpoint(
            path: "/api/v1/chat/conversations/\(conversationId)/messages",
            queryItems: queryItems,
            requiresAuth: true
        )
        
        let data = try await apiClient.requestData(endpoint)
        print("💬 [ChatService] Fetched messages for conversation: \(conversationId)")
        
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        
        return try decoder.decode(MessagesResponse.self, from: data)
    }
    
    /// Send a text message
    func sendMessage(conversationId: String, text: String) async throws -> SendMessageResponse {
        let request = SendMessageRequest(type: "text", text: text, mediaUrl: nil)
        
        let encoder = JSONEncoder()
        let body = try encoder.encode(request)
        
        print("💬 [ChatService] Sending message to conversation: \(conversationId)")
        
        let endpoint = APIEndpoint(
            path: "/api/v1/chat/conversations/\(conversationId)/messages",
            method: .post,
            body: body,
            requiresAuth: true
        )
        
        let data = try await apiClient.requestData(endpoint)
        
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        
        let response = try decoder.decode(SendMessageResponse.self, from: data)
        print("💬 [ChatService] Message sent with ID: \(response.id)")
        
        return response
    }
    
    /// Send a media message (image/video)
    func sendMediaMessage(conversationId: String, type: MessageType, mediaUrl: String) async throws -> SendMessageResponse {
        let request = SendMessageRequest(type: type.rawValue, text: nil, mediaUrl: mediaUrl)
        
        let encoder = JSONEncoder()
        let body = try encoder.encode(request)
        
        let endpoint = APIEndpoint(
            path: "/api/v1/chat/conversations/\(conversationId)/messages",
            method: .post,
            body: body,
            requiresAuth: true
        )
        
        let data = try await apiClient.requestData(endpoint)
        
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        
        return try decoder.decode(SendMessageResponse.self, from: data)
    }
    
    // MARK: - Read Status
    
    /// Mark messages as read
    func markAsRead(conversationId: String) async throws {
        let endpoint = APIEndpoint(
            path: "/api/v1/chat/conversations/\(conversationId)/read",
            method: .post,
            requiresAuth: true
        )
        
        try await apiClient.requestVoid(endpoint)
        print("💬 [ChatService] Marked conversation as read: \(conversationId)")
    }
    
    // MARK: - Delete
    
    /// Delete a conversation
    func deleteConversation(conversationId: String) async throws {
        let endpoint = APIEndpoint(
            path: "/api/v1/chat/conversations/\(conversationId)",
            method: .delete,
            requiresAuth: true
        )
        
        try await apiClient.requestVoid(endpoint)
        print("💬 [ChatService] Conversation deleted: \(conversationId)")
    }
}
