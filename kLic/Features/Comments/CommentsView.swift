//
//  CommentsView.swift
//  kLic
//
//  View for displaying and adding comments on posts/reels
//

import SwiftUI
import Combine

struct CommentsView: View {
    let postId: String
    let onDismiss: () -> Void
    
    @StateObject private var viewModel: CommentsViewModel
    @State private var commentText = ""
    @State private var replyingTo: Comment?
    @FocusState private var isTextFieldFocused: Bool
    
    init(postId: String, onDismiss: @escaping () -> Void) {
        self.postId = postId
        self.onDismiss = onDismiss
        self._viewModel = StateObject(wrappedValue: CommentsViewModel(postId: postId))
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Comments list
                ScrollView {
                    LazyVStack(spacing: 0) {
                        if viewModel.isLoading && viewModel.comments.isEmpty {
                            loadingView
                        } else if viewModel.comments.isEmpty {
                            emptyView
                        } else {
                            ForEach(viewModel.comments) { comment in
                                CommentRow(
                                    comment: comment,
                                    onLike: {
                                        Task {
                                            await viewModel.toggleLike(for: comment)
                                        }
                                    },
                                    onReply: {
                                        replyingTo = comment
                                        isTextFieldFocused = true
                                    },
                                    onDelete: {
                                        Task {
                                            await viewModel.deleteComment(comment)
                                        }
                                    }
                                )
                            }
                            
                            if viewModel.hasMore {
                                ProgressView()
                                    .padding()
                                    .onAppear {
                                        Task {
                                            await viewModel.loadMore()
                                        }
                                    }
                            }
                        }
                    }
                    .padding(.bottom, 80)
                }
                
                Divider()
                
                // Comment input
                commentInputView
            }
            .navigationTitle("Comments")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Close") {
                        onDismiss()
                    }
                }
            }
        }
        .task {
            await viewModel.loadComments()
        }
    }
    
    // MARK: - Subviews
    
    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
            Text("Loading comments...")
                .foregroundColor(.secondary)
        }
        .frame(height: 200)
    }
    
    private var emptyView: some View {
        VStack(spacing: 16) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 50))
                .foregroundColor(.gray)
            
            Text("No comments yet")
                .font(.headline)
                .foregroundColor(.gray)
            
            Text("Be the first to comment!")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .frame(height: 250)
    }
    
    private var commentInputView: some View {
        VStack(spacing: 0) {
            // Reply indicator
            if let replyingTo = replyingTo {
                HStack {
                    Text("Replying to @\(replyingTo.user.username)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    Spacer()
                    
                    Button {
                        self.replyingTo = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.gray)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(Color.gray.opacity(0.1))
            }
            
            // Input field
            HStack(spacing: 12) {
                // User avatar
                Circle()
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 36, height: 36)
                    .overlay(
                        Image(systemName: "person.fill")
                            .foregroundColor(.gray)
                            .font(.system(size: 16))
                    )
                
                // Text field
                TextField(replyingTo != nil ? "Reply..." : "Add a comment...", text: $commentText)
                    .textFieldStyle(.plain)
                    .focused($isTextFieldFocused)
                
                // Send button
                Button {
                    sendComment()
                } label: {
                    Image(systemName: "paperplane.fill")
                        .foregroundColor(commentText.isEmpty ? .gray : .pink)
                }
                .disabled(commentText.isEmpty || viewModel.isSending)
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
            .background(Color(.systemBackground))
        }
    }
    
    // MARK: - Actions
    
    private func sendComment() {
        let text = commentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        
        Task {
            await viewModel.createComment(text: text, parentId: replyingTo?.id)
            commentText = ""
            replyingTo = nil
            isTextFieldFocused = false
        }
    }
}

// MARK: - Comment Row

struct CommentRow: View {
    let comment: Comment
    let onLike: () -> Void
    let onReply: () -> Void
    let onDelete: () -> Void
    
    @State private var showDeleteAlert = false
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // Avatar
            if let avatarURL = comment.user.avatar {
                AsyncImage(url: avatarURL) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Circle()
                        .fill(Color.gray.opacity(0.3))
                }
                .frame(width: 40, height: 40)
                .clipShape(Circle())
            } else {
                Circle()
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 40, height: 40)
                    .overlay(
                        Image(systemName: "person.fill")
                            .foregroundColor(.gray)
                    )
            }
            
            // Content
            VStack(alignment: .leading, spacing: 4) {
                // Username and time
                HStack(spacing: 4) {
                    Text(comment.user.username)
                        .font(.subheadline.bold())
                    
                    if comment.user.verified {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.caption2)
                            .foregroundColor(.blue)
                    }
                    
                    Text("·")
                        .foregroundColor(.secondary)
                    
                    Text(timeAgo(from: comment.createdAt))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                // Comment text
                Text(comment.text)
                    .font(.subheadline)
                
                // Actions
                HStack(spacing: 16) {
                    Button(action: onLike) {
                        HStack(spacing: 4) {
                            Image(systemName: comment.liked ? "heart.fill" : "heart")
                                .foregroundColor(comment.liked ? .red : .secondary)
                            
                            if comment.likes > 0 {
                                Text("\(comment.likes)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    
                    Button(action: onReply) {
                        Text("Reply")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    // Show replies count if any
                    if comment.replies > 0 {
                        Text("\(comment.replies) replies")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.top, 4)
            }
            
            Spacer()
            
            // More options
            Menu {
                Button(role: .destructive) {
                    showDeleteAlert = true
                } label: {
                    Label("Delete", systemImage: "trash")
                }
                
                Button {
                    // TODO: Report comment
                } label: {
                    Label("Report", systemImage: "flag")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .foregroundColor(.secondary)
                    .padding(8)
            }
        }
        .padding()
        .alert("Delete Comment", isPresented: $showDeleteAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                onDelete()
            }
        } message: {
            Text("Are you sure you want to delete this comment?")
        }
    }
    
    private func timeAgo(from date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

// MARK: - Comments ViewModel

@MainActor
final class CommentsViewModel: ObservableObject {
    @Published private(set) var comments: [Comment] = []
    @Published private(set) var isLoading = false
    @Published private(set) var isSending = false
    @Published private(set) var error: String?
    @Published private(set) var hasMore = false
    
    private let postId: String
    private let commentsService = CommentsService.shared
    private var cursor: String?
    
    init(postId: String) {
        self.postId = postId
        print("💬 [CommentsViewModel] Initialized for post: \(postId)")
    }
    
    func loadComments() async {
        guard !isLoading else {
            print("💬 [CommentsViewModel] Already loading, skipping")
            return
        }
        
        print("💬 [CommentsViewModel] Loading comments for post: \(postId)")
        isLoading = true
        error = nil
        
        do {
            let response = try await commentsService.fetchComments(postId: postId)
            comments = response.items
            cursor = response.nextCursor
            hasMore = response.hasMore
            print("💬 [CommentsViewModel] Loaded \(comments.count) comments, hasMore: \(hasMore)")
        } catch {
            print("💬 [CommentsViewModel] Error loading comments: \(error)")
            self.error = error.localizedDescription
        }
        
        isLoading = false
    }
    
    func loadMore() async {
        guard !isLoading, hasMore, let cursor = cursor else { return }
        
        isLoading = true
        
        do {
            let response = try await commentsService.fetchComments(postId: postId, cursor: cursor)
            comments.append(contentsOf: response.items)
            self.cursor = response.nextCursor
            hasMore = response.hasMore
        } catch {
            self.error = error.localizedDescription
        }
        
        isLoading = false
    }
    
    func createComment(text: String, parentId: String?) async {
        guard !isSending else { return }
        
        isSending = true
        
        do {
            let _ = try await commentsService.createComment(postId: postId, text: text, parentId: parentId)
            // Reload comments to get the new one
            await loadComments()
        } catch {
            self.error = error.localizedDescription
        }
        
        isSending = false
    }
    
    func toggleLike(for comment: Comment) async {
        do {
            if comment.liked {
                try await commentsService.unlikeComment(postId: postId, commentId: comment.id)
            } else {
                try await commentsService.likeComment(postId: postId, commentId: comment.id)
            }
            
            // Update local state - just reload
            await loadComments()
        } catch {
            self.error = error.localizedDescription
        }
    }
    
    func deleteComment(_ comment: Comment) async {
        do {
            try await commentsService.deleteComment(postId: postId, commentId: comment.id)
            comments.removeAll { $0.id == comment.id }
        } catch {
            self.error = error.localizedDescription
        }
    }
}

// MARK: - Preview

#Preview {
    CommentsView(postId: "test-post-id") {
        print("Dismissed")
    }
}
