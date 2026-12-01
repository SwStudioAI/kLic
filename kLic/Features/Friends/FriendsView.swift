//
//  FriendsView.swift
//  kLic
//
//  Friends list and activity view
//

import SwiftUI
import Combine

struct FriendsView: View {
    @StateObject private var viewModel = FriendsViewModel()
    @State private var searchText = ""
    @State private var showConversations = false
    @State private var selectedFriendForChat: Friend?
    @State private var chatConversationId: String?
    
    var body: some View {
        NavigationStack {
            List {
                // Messages shortcut
                Section {
                    Button {
                        showConversations = true
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(LinearGradient(colors: [.pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                                    .frame(width: 50, height: 50)
                                
                                Image(systemName: "bubble.left.and.bubble.right.fill")
                                    .foregroundColor(.white)
                            }
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Messages")
                                    .font(.headline)
                                    .foregroundColor(.primary)
                                
                                Text("View all conversations")
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                            
                            Image(systemName: "chevron.right")
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                // Pending requests section
                if !viewModel.pendingRequests.isEmpty {
                    Section("Friend Requests") {
                        ForEach(viewModel.pendingRequests) { request in
                            FriendRequestRow(request: request) { accepted in
                                Task {
                                    await viewModel.respondToRequest(request, accept: accepted)
                                }
                            }
                        }
                    }
                }
                
                // Online friends section
                if !viewModel.onlineFriends.isEmpty {
                    Section("Online Now") {
                        ForEach(viewModel.onlineFriends) { friend in
                            FriendRow(friend: friend, isOnline: true) {
                                startChat(with: friend)
                            }
                        }
                    }
                }
                
                // All friends section
                Section("All Friends (\(viewModel.friends.count))") {
                    if viewModel.isLoading {
                        ForEach(0..<5, id: \.self) { _ in
                            FriendRowPlaceholder()
                        }
                    } else if viewModel.friends.isEmpty {
                        EmptyFriendsView()
                    } else {
                        ForEach(filteredFriends) { friend in
                            FriendRow(friend: friend, isOnline: false) {
                                startChat(with: friend)
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .searchable(text: $searchText, prompt: "Search friends")
            .navigationTitle("Friends")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        // TODO: Add friend
                    } label: {
                        Image(systemName: "person.badge.plus")
                    }
                }
            }
            .refreshable {
                await viewModel.refresh()
            }
            .sheet(isPresented: $showConversations) {
                ConversationsView()
            }
            .navigationDestination(isPresented: Binding(
                get: { chatConversationId != nil },
                set: { if !$0 { chatConversationId = nil } }
            )) {
                if let conversationId = chatConversationId, let friend = selectedFriendForChat {
                    ChatView(conversation: Conversation(
                        id: conversationId,
                        type: .direct,
                        participants: [
                            ChatParticipant(
                                id: friend.id,
                                username: friend.username,
                                displayName: friend.displayName,
                                avatarUrl: friend.avatarUrl,
                                isVerified: false
                            )
                        ],
                        lastMessage: nil,
                        unreadCount: 0,
                        createdAt: Date(),
                        updatedAt: Date()
                    ))
                }
            }
        }
        .task {
            await viewModel.loadFriends()
        }
    }
    
    private var filteredFriends: [Friend] {
        if searchText.isEmpty {
            return viewModel.friends
        }
        return viewModel.friends.filter {
            $0.username.localizedCaseInsensitiveContains(searchText) ||
            ($0.displayName?.localizedCaseInsensitiveContains(searchText) ?? false)
        }
    }
    
    private func startChat(with friend: Friend) {
        selectedFriendForChat = friend
        Task {
            do {
                let conversationId = try await ChatService.shared.getOrCreateDirectConversation(with: friend.id)
                chatConversationId = conversationId
            } catch {
                print("Failed to start chat: \(error)")
            }
        }
    }
}

// MARK: - Friend Model

struct Friend: Identifiable, Codable {
    let id: String
    let username: String
    let displayName: String?
    let avatarUrl: String?
    let isOnline: Bool
    let lastActive: Date?
    
    enum CodingKeys: String, CodingKey {
        case id, username
        case displayName = "display_name"
        case avatarUrl = "avatar_url"
        case isOnline = "is_online"
        case lastActive = "last_active"
    }
}

struct FriendRequest: Identifiable, Codable {
    let id: String
    let fromUser: Friend
    let createdAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id
        case fromUser = "from_user"
        case createdAt = "created_at"
    }
}

// MARK: - Friends ViewModel

@MainActor
final class FriendsViewModel: ObservableObject {
    @Published private(set) var friends: [Friend] = []
    @Published private(set) var onlineFriends: [Friend] = []
    @Published private(set) var pendingRequests: [FriendRequest] = []
    @Published private(set) var isLoading = false
    @Published private(set) var error: String?
    
    func loadFriends() async {
        guard !isLoading else { return }
        isLoading = true
        
        // TODO: Implement actual API call
        try? await Task.sleep(nanoseconds: 1_000_000_000)
        
        isLoading = false
    }
    
    func refresh() async {
        await loadFriends()
    }
    
    func respondToRequest(_ request: FriendRequest, accept: Bool) async {
        // TODO: Implement
    }
}

// MARK: - Friend Row

struct FriendRow: View {
    let friend: Friend
    let isOnline: Bool
    let onMessage: () -> Void
    
    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                if let avatarUrl = friend.avatarUrl, let url = URL(string: avatarUrl) {
                    AsyncImage(url: url) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } placeholder: {
                        Circle()
                            .fill(Color.gray.opacity(0.3))
                    }
                    .frame(width: 50, height: 50)
                    .clipShape(Circle())
                } else {
                    Circle()
                        .fill(Color.gray.opacity(0.3))
                        .frame(width: 50, height: 50)
                        .overlay(
                            Image(systemName: "person.fill")
                                .foregroundColor(.gray)
                        )
                }
                
                if isOnline {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 14, height: 14)
                        .overlay(
                            Circle()
                                .stroke(Color(.systemBackground), lineWidth: 2)
                        )
                }
            }
            
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(friend.displayName ?? friend.username)
                        .font(.headline)
                    
                    if isOnline {
                        Text("• Online")
                            .font(.caption)
                            .foregroundColor(.green)
                    }
                }
                
                Text("@\(friend.username)")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            Button {
                onMessage()
            } label: {
                Image(systemName: "message.fill")
                    .foregroundColor(.pink)
                    .padding(8)
                    .background(Color.pink.opacity(0.1))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .contentShape(Rectangle())
    }
}

// MARK: - Friend Request Row

struct FriendRequestRow: View {
    let request: FriendRequest
    let onRespond: (Bool) -> Void
    
    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(Color.gray.opacity(0.3))
                .frame(width: 50, height: 50)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(request.fromUser.displayName ?? request.fromUser.username)
                    .font(.headline)
                Text("@\(request.fromUser.username)")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            HStack(spacing: 8) {
                Button {
                    onRespond(true)
                } label: {
                    Image(systemName: "checkmark")
                        .foregroundColor(.green)
                        .padding(8)
                        .background(Color.green.opacity(0.2))
                        .clipShape(Circle())
                }
                
                Button {
                    onRespond(false)
                } label: {
                    Image(systemName: "xmark")
                        .foregroundColor(.red)
                        .padding(8)
                        .background(Color.red.opacity(0.2))
                        .clipShape(Circle())
                }
            }
        }
    }
}

// MARK: - Placeholder

struct FriendRowPlaceholder: View {
    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(Color.gray.opacity(0.3))
                .frame(width: 50, height: 50)
            
            VStack(alignment: .leading, spacing: 4) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 120, height: 14)
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.gray.opacity(0.2))
                    .frame(width: 80, height: 12)
            }
            
            Spacer()
        }
        .redacted(reason: .placeholder)
    }
}

// MARK: - Empty View

struct EmptyFriendsView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "person.2.slash")
                .font(.system(size: 40))
                .foregroundColor(.secondary)
            
            Text("No friends yet")
                .font(.headline)
            
            Text("Start adding friends to see them here!")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 40)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Preview

#Preview {
    FriendsView()
}
