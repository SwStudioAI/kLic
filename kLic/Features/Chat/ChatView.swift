//
//  ChatView.swift
//  kLic
//
//  View for a single chat conversation
//

import SwiftUI
import Combine

struct ChatView: View {
    let conversation: Conversation
    
    @StateObject private var viewModel: ChatViewModel
    @State private var messageText = ""
    @FocusState private var isTextFieldFocused: Bool
    
    init(conversation: Conversation) {
        self.conversation = conversation
        self._viewModel = StateObject(wrappedValue: ChatViewModel(conversationId: conversation.id))
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // Messages list
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 8) {
                        if viewModel.isLoading && viewModel.messages.isEmpty {
                            loadingView
                        } else {
                            // Load more indicator
                            if viewModel.hasMore {
                                ProgressView()
                                    .padding()
                                    .onAppear {
                                        Task {
                                            await viewModel.loadMore()
                                        }
                                    }
                            }
                            
                            ForEach(viewModel.messages) { message in
                                MessageBubble(message: message)
                                    .id(message.id)
                            }
                        }
                    }
                    .padding()
                }
                .onChange(of: viewModel.messages.count) { _, _ in
                    // Scroll to bottom when new messages arrive
                    if let lastMessage = viewModel.messages.last {
                        withAnimation {
                            proxy.scrollTo(lastMessage.id, anchor: .bottom)
                        }
                    }
                }
            }
            
            Divider()
            
            // Message input
            messageInputView
        }
        .navigationTitle(conversation.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 2) {
                    Text(conversation.displayName)
                        .font(.headline)
                    
                    Text("Online") // TODO: Real online status
                        .font(.caption)
                        .foregroundColor(.green)
                }
            }
        }
        .task {
            await viewModel.loadMessages()
            await viewModel.markAsRead()
        }
    }
    
    // MARK: - Subviews
    
    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
            Text("Loading messages...")
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    private var messageInputView: some View {
        HStack(spacing: 12) {
            // Attachments button
            Button {
                // TODO: Show attachment options
            } label: {
                Image(systemName: "plus.circle.fill")
                    .font(.title2)
                    .foregroundColor(.gray)
            }
            
            // Text field
            HStack {
                TextField("Message...", text: $messageText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .focused($isTextFieldFocused)
                    .lineLimit(1...4)
                
                // Emoji button
                Button {
                    // TODO: Show emoji picker
                } label: {
                    Image(systemName: "face.smiling")
                        .foregroundColor(.gray)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.gray.opacity(0.1))
            .cornerRadius(20)
            
            // Send button
            Button {
                sendMessage()
            } label: {
                Image(systemName: "paperplane.fill")
                    .font(.title3)
                    .foregroundColor(messageText.isEmpty ? .gray : .pink)
            }
            .disabled(messageText.isEmpty || viewModel.isSending)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(Color(.systemBackground))
    }
    
    // MARK: - Actions
    
    private func sendMessage() {
        let text = messageText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        
        Task {
            await viewModel.sendMessage(text: text)
            messageText = ""
        }
    }
}

// MARK: - Message Bubble

struct MessageBubble: View {
    let message: ChatMessage
    
    var body: some View {
        HStack {
            if message.isFromCurrentUser {
                Spacer(minLength: 60)
            }
            
            VStack(alignment: message.isFromCurrentUser ? .trailing : .leading, spacing: 4) {
                // Message content
                if let text = message.text {
                    Text(text)
                        .font(.body)
                        .foregroundColor(message.isFromCurrentUser ? .white : .primary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(
                            message.isFromCurrentUser
                            ? LinearGradient(colors: [.pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing)
                            : LinearGradient(colors: [Color.gray.opacity(0.2)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                        .cornerRadius(20)
                }
                
                // Media content
                if let mediaUrl = message.mediaUrl, let url = URL(string: mediaUrl) {
                    AsyncImage(url: url) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(maxWidth: 200, maxHeight: 200)
                            .cornerRadius(12)
                    } placeholder: {
                        Rectangle()
                            .fill(Color.gray.opacity(0.3))
                            .frame(width: 200, height: 150)
                            .cornerRadius(12)
                            .overlay(ProgressView())
                    }
                }
                
                // Time and read status
                HStack(spacing: 4) {
                    Text(formatTime(message.createdAt))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    
                    if message.isFromCurrentUser {
                        Image(systemName: message.readAt != nil ? "checkmark.circle.fill" : "checkmark.circle")
                            .font(.caption2)
                            .foregroundColor(message.readAt != nil ? .blue : .secondary)
                    }
                }
            }
            
            if !message.isFromCurrentUser {
                Spacer(minLength: 60)
            }
        }
    }
    
    private func formatTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}

// MARK: - Chat ViewModel

@MainActor
final class ChatViewModel: ObservableObject {
    @Published private(set) var messages: [ChatMessage] = []
    @Published private(set) var isLoading = false
    @Published private(set) var isSending = false
    @Published private(set) var error: String?
    @Published private(set) var hasMore = false
    
    private let conversationId: String
    private let chatService = ChatService.shared
    private var cursor: String?
    
    init(conversationId: String) {
        self.conversationId = conversationId
    }
    
    func loadMessages() async {
        guard !isLoading else { return }
        
        isLoading = true
        error = nil
        
        do {
            let response = try await chatService.fetchMessages(conversationId: conversationId)
            // Messages usually come in reverse order (newest first), so reverse them
            messages = response.items.reversed()
            cursor = response.nextCursor
            hasMore = response.hasMore
        } catch {
            self.error = error.localizedDescription
        }
        
        isLoading = false
    }
    
    func loadMore() async {
        guard !isLoading, hasMore, let cursor = cursor else { return }
        
        isLoading = true
        
        do {
            let response = try await chatService.fetchMessages(conversationId: conversationId, cursor: cursor)
            // Insert older messages at the beginning
            messages.insert(contentsOf: response.items.reversed(), at: 0)
            self.cursor = response.nextCursor
            hasMore = response.hasMore
        } catch {
            self.error = error.localizedDescription
        }
        
        isLoading = false
    }
    
    func sendMessage(text: String) async {
        guard !isSending else { return }
        
        isSending = true
        
        do {
            let response = try await chatService.sendMessage(conversationId: conversationId, text: text)
            
            // Create a local message to display immediately
            let newMessage = ChatMessage(
                id: response.id,
                conversationId: response.conversationId,
                senderId: TokenStore.shared.userId ?? "",
                type: .text,
                text: text,
                mediaUrl: nil,
                createdAt: response.createdAt,
                readAt: nil,
                sender: nil
            )
            
            messages.append(newMessage)
        } catch {
            self.error = error.localizedDescription
        }
        
        isSending = false
    }
    
    func markAsRead() async {
        do {
            try await chatService.markAsRead(conversationId: conversationId)
        } catch {
            // Silent fail - not critical
            print("Failed to mark as read: \(error)")
        }
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        ChatView(conversation: Conversation(
            id: "1",
            type: .direct,
            participants: [
                ChatParticipant(id: "1", username: "johndoe", displayName: "John Doe", avatarUrl: nil, isVerified: false)
            ],
            lastMessage: nil,
            unreadCount: 0,
            createdAt: Date(),
            updatedAt: Date()
        ))
    }
}
