//
//  CaptionEditorView.swift
//  kLic
//
//  View for adding caption and settings before publishing a video
//

import SwiftUI
import AVKit

struct CaptionEditorView: View {
    @Binding var caption: String
    @Binding var visibility: String
    let videoURL: URL?
    let onPublish: () -> Void
    let onCancel: () -> Void
    
    @State private var player: AVPlayer?
    @FocusState private var isCaptionFocused: Bool
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.black.ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 20) {
                        videoPreviewSection
                        captionInputSection
                        visibilitySection
                        Color.clear.frame(height: 100)
                    }
                    .padding(.top)
                }
            }
            .navigationTitle("New Post")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    cancelButton
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    publishButton
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { isCaptionFocused = false }
                }
            }
        }
        .onAppear { setupPlayer() }
        .onDisappear { cleanupPlayer() }
    }
    
    // MARK: - Video Preview
    
    @ViewBuilder
    private var videoPreviewSection: some View {
        if let player = player {
            VideoPlayer(player: player)
                .frame(height: 400)
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(0.2), lineWidth: 1)
                )
                .padding(.horizontal)
                .onAppear { setupVideoLoop(player: player) }
        } else if videoURL != nil {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.gray.opacity(0.3))
                .frame(height: 400)
                .overlay(ProgressView().tint(.white))
                .padding(.horizontal)
        }
    }
    
    // MARK: - Caption Input
    
    private var captionInputSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Add a caption", systemImage: "text.quote")
                .font(.headline)
                .foregroundColor(.white)
            
            captionTextField
            
            HStack {
                Spacer()
                Text("\(caption.count)/5000")
                    .font(.caption)
                    .foregroundColor(caption.count > 5000 ? .red : .gray)
            }
        }
        .padding(.horizontal)
    }
    
    private var captionTextField: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.white.opacity(0.1))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(0.3), lineWidth: 1)
                )
            
            if caption.isEmpty {
                Text("Write a caption...")
                    .foregroundColor(.gray)
                    .padding()
            }
            
            TextEditor(text: $caption)
                .foregroundColor(.white)
                .scrollContentBackground(.hidden)
                .background(Color.clear)
                .padding(8)
                .focused($isCaptionFocused)
        }
        .frame(minHeight: 100)
    }
    
    // MARK: - Visibility Section
    
    private var visibilitySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Visibility", systemImage: "eye")
                .font(.headline)
                .foregroundColor(.white)
            
            visibilityOptions
        }
        .padding(.horizontal)
    }
    
    private var visibilityOptions: some View {
        let options: [(String, String, String)] = [
            ("public", "Public", "globe"),
            ("followers", "Followers", "person.2"),
            ("private", "Private", "lock")
        ]
        
        return VStack(spacing: 0) {
            ForEach(options, id: \.0) { option in
                visibilityRow(option: option)
                if option.0 != "private" {
                    Divider().background(Color.white.opacity(0.1))
                }
            }
        }
        .background(Color.white.opacity(0.1))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(0.2), lineWidth: 1)
        )
    }
    
    private func visibilityRow(option: (String, String, String)) -> some View {
        Button {
            visibility = option.0
        } label: {
            HStack {
                Image(systemName: option.2).frame(width: 24)
                Text(option.1)
                Spacer()
                if visibility == option.0 {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.purple)
                }
            }
            .foregroundColor(.white)
            .padding()
            .background(
                visibility == option.0 ?
                Color.purple.opacity(0.2) : Color.white.opacity(0.05)
            )
        }
    }
    
    // MARK: - Toolbar Buttons
    
    private var cancelButton: some View {
        Button("Cancel") { onCancel() }
            .foregroundColor(.red)
    }
    
    private var publishButton: some View {
        Button { onPublish() } label: {
            Text("Publish").fontWeight(.semibold)
        }
        .foregroundColor(.purple)
        .disabled(caption.count > 5000)
    }
    
    // MARK: - Helper Methods
    
    private func setupPlayer() {
        guard let url = videoURL else { return }
        player = AVPlayer(url: url)
        player?.isMuted = false
        player?.volume = 0.5
    }
    
    private func cleanupPlayer() {
        player?.pause()
        player = nil
    }
    
    private func setupVideoLoop(player: AVPlayer) {
        player.play()
        NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: player.currentItem,
            queue: .main
        ) { _ in
            player.seek(to: .zero)
            player.play()
        }
    }
}

// MARK: - Preview

#Preview {
    CaptionEditorView(
        caption: .constant(""),
        visibility: .constant("public"),
        videoURL: nil,
        onPublish: {},
        onCancel: {}
    )
    .preferredColorScheme(.dark)
}