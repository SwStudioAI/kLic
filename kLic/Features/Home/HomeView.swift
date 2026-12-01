//
//  HomeView.swift
//  kLic
//
//  Home feed view
//

import SwiftUI
import Combine

struct HomeView: View {
    @StateObject private var viewModel = HomeViewModel()
    
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 16) {
                    if viewModel.isLoading && viewModel.posts.isEmpty {
                        ForEach(0..<5, id: \.self) { _ in
                            PostPlaceholderView()
                        }
                    } else {
                        ForEach(viewModel.posts) { post in
                            PostCardView(post: post)
                        }
                    }
                }
                .padding()
            }
            .refreshable {
                await viewModel.refresh()
            }
            .navigationTitle("kLic")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        // TODO: Open camera
                    } label: {
                        Image(systemName: "camera")
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        // TODO: Open messages
                    } label: {
                        Image(systemName: "paperplane")
                    }
                }
            }
        }
        .task {
            await viewModel.loadPosts()
        }
    }
}

// MARK: - Post Model

struct Post: Identifiable, Codable {
    let id: String
    let author: ReelAuthor
    let content: String?
    let mediaUrl: String?
    let likesCount: Int
    let commentsCount: Int
    let createdAt: Date
    let isLiked: Bool
    
    enum CodingKeys: String, CodingKey {
        case id, author, content
        case mediaUrl = "media_url"
        case likesCount = "likes_count"
        case commentsCount = "comments_count"
        case createdAt = "created_at"
        case isLiked = "is_liked"
    }
}

// MARK: - Home ViewModel

@MainActor
final class HomeViewModel: ObservableObject {
    @Published private(set) var posts: [Post] = []
    @Published private(set) var isLoading = false
    @Published private(set) var error: String?
    
    private var cursor: String?
    
    func loadPosts() async {
        guard !isLoading else { return }
        isLoading = true
        
        // TODO: Implement actual API call
        // For now, simulate loading
        try? await Task.sleep(nanoseconds: 1_000_000_000)
        
        isLoading = false
    }
    
    func refresh() async {
        cursor = nil
        await loadPosts()
    }
}

// MARK: - Post Card View

struct PostCardView: View {
    let post: Post
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack {
                Circle()
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 40, height: 40)
                
                VStack(alignment: .leading) {
                    Text("@\(post.author.username)")
                        .font(.subheadline.bold())
                    Text(post.createdAt, style: .relative)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                Button {
                    // More options
                } label: {
                    Image(systemName: "ellipsis")
                }
            }
            
            // Content
            if let content = post.content {
                Text(content)
                    .font(.body)
            }
            
            // Media
            if post.mediaUrl != nil {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.gray.opacity(0.2))
                    .aspectRatio(16/9, contentMode: .fit)
            }
            
            // Actions
            HStack(spacing: 20) {
                Label("\(post.likesCount)", systemImage: post.isLiked ? "heart.fill" : "heart")
                    .foregroundColor(post.isLiked ? .red : .primary)
                Label("\(post.commentsCount)", systemImage: "bubble.right")
                Label("Share", systemImage: "arrowshape.turn.up.right")
                Spacer()
                Image(systemName: "bookmark")
            }
            .font(.subheadline)
        }
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.05), radius: 5)
    }
}

// MARK: - Post Placeholder

struct PostPlaceholderView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Circle()
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 40, height: 40)
                
                VStack(alignment: .leading, spacing: 4) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.gray.opacity(0.3))
                        .frame(width: 100, height: 14)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.gray.opacity(0.2))
                        .frame(width: 60, height: 10)
                }
                
                Spacer()
            }
            
            VStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.gray.opacity(0.2))
                    .frame(height: 14)
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.gray.opacity(0.2))
                    .frame(height: 14)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.gray.opacity(0.2))
                .aspectRatio(16/9, contentMode: .fit)
        }
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(16)
        .redacted(reason: .placeholder)
    }
}

// MARK: - Preview

#Preview {
    HomeView()
}
