//
//  ReelsView.swift
//  kLic
//
//  Main Reels view with vertical paging scroll
//

import SwiftUI

struct ReelsView: View {
    @StateObject private var viewModel = ReelsViewModel()
    @State private var currentIndex = 0
    @State private var showComments = false
    @State private var selectedReelForComments: Reel?
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black.ignoresSafeArea()
                
                if viewModel.isLoading && !viewModel.hasLoaded {
                    loadingView
                } else if let error = viewModel.error, viewModel.reels.isEmpty {
                    errorView(error)
                } else if viewModel.reels.isEmpty {
                    emptyView
                } else {
                    reelsScrollView(geometry: geometry)
                }
            }
        }
        .ignoresSafeArea()
        .task {
            await viewModel.loadReels()
        }
        .sheet(isPresented: $showComments) {
            if let reel = selectedReelForComments {
                CommentsView(postId: reel.postId) {
                    showComments = false
                }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
    }
    
    // MARK: - Subviews
    
    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                .scaleEffect(1.5)
            Text("Loading reels...")
                .foregroundColor(.white.opacity(0.8))
        }
    }
    
    private func errorView(_ error: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 50))
                .foregroundColor(.orange)
            
            Text("Oops!")
                .font(.title2.bold())
                .foregroundColor(.white)
            
            Text(error)
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.8))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            
            Button {
                Task {
                    await viewModel.refresh()
                }
            } label: {
                Text("Try Again")
                    .font(.headline)
                    .foregroundColor(.black)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(Color.white)
                    .cornerRadius(8)
            }
        }
    }
    
    private var emptyView: some View {
        VStack(spacing: 16) {
            Image(systemName: "video.slash")
                .font(.system(size: 50))
                .foregroundColor(.white.opacity(0.5))
            
            Text("No reels yet")
                .font(.title2.bold())
                .foregroundColor(.white)
            
            Text("Be the first to share something!")
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.8))
        }
    }
    
    private func reelsScrollView(geometry: GeometryProxy) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: 0) {
                ForEach(Array(viewModel.reels.enumerated()), id: \.element.id) { index, reel in
                    ReelCellView(
                        reel: reel,
                        player: viewModel.getPlayer(for: reel),
                        isActive: index == currentIndex,
                        onLike: {
                            Task {
                                await viewModel.toggleLike(for: reel)
                            }
                        },
                        onComment: {
                            selectedReelForComments = reel
                            showComments = true
                        },
                        onShare: {
                            shareReel(reel)
                        },
                        onProfile: {
                            // TODO: Navigate to profile
                        }
                    )
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .id(index)
                    .background(
                        GeometryReader { cellGeometry in
                            Color.clear
                                .preference(
                                    key: VisibleIndexPreferenceKey.self,
                                    value: calculateVisibleIndex(
                                        cellMinY: cellGeometry.frame(in: .global).minY,
                                        cellIndex: index,
                                        screenHeight: geometry.size.height
                                    )
                                )
                        }
                    )
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .onPreferenceChange(VisibleIndexPreferenceKey.self) { newIndex in
            if let newIndex = newIndex, currentIndex != newIndex {
                print("📺 [ReelsView] Index changed: \(currentIndex) -> \(newIndex)")
                currentIndex = newIndex
                viewModel.currentIndex = newIndex
                
                // Load more if needed
                if newIndex < viewModel.reels.count {
                    Task {
                        await viewModel.loadMoreIfNeeded(currentReel: viewModel.reels[newIndex])
                    }
                }
            }
        }
    }
    
    private func calculateVisibleIndex(cellMinY: CGFloat, cellIndex: Int, screenHeight: CGFloat) -> Int? {
        let cellCenter = cellMinY + (screenHeight / 2)
        let screenCenter = screenHeight / 2
        let threshold = screenHeight * 0.4
        
        if abs(cellCenter - screenCenter) < threshold {
            return cellIndex
        }
        return nil
    }
    
    // MARK: - Actions
    
    private func shareReel(_ reel: Reel) {
        guard let url = reel.playbackURL else { return }
        
        let activityVC = UIActivityViewController(
            activityItems: [url],
            applicationActivities: nil
        )
        
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let rootViewController = windowScene.windows.first?.rootViewController {
            rootViewController.present(activityVC, animated: true)
        }
    }
}

// MARK: - Preview

#Preview {
    ReelsView()
}

// MARK: - Preference Key for visible index

struct VisibleIndexPreferenceKey: PreferenceKey {
    static var defaultValue: Int? = nil
    
    static func reduce(value: inout Int?, nextValue: () -> Int?) {
        value = nextValue() ?? value
    }
}