//
//  VideoEditorView.swift
//  kLic
//
//  Native video editor UI with SwiftUI
//

import SwiftUI
import AVKit
import PhotosUI

struct VideoEditorView: View {
    @StateObject private var viewModel = VideoEditorViewModel()
    @Environment(\.dismiss) private var dismiss
    
    /// Optional initial video URL to load automatically
    var initialVideoURL: URL?
    var onExportComplete: ((URL, UIImage?) -> Void)?
    
    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                
                switch viewModel.state {
                case .idle:
                    videoPickerView
                    
                case .loading:
                    loadingView
                    
                case .editing:
                    editorView
                    
                case .exporting(let progress):
                    exportingView(progress: progress)
                    
                case .done(let url):
                    doneView(url: url)
                    
                case .failed(let error):
                    errorView(error: error)
                }
            }
            .navigationTitle("Edit Video")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        viewModel.reset()
                        dismiss()
                    }
                }
                
                if viewModel.state == .editing {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Export") {
                            viewModel.startExport()
                        }
                        .fontWeight(.semibold)
                        .disabled(!viewModel.canExport)
                    }
                }
            }
            .onChange(of: viewModel.selectedItem) { _, newValue in
                if let item = newValue {
                    Task {
                        await viewModel.loadVideo(from: item)
                    }
                }
            }
            .task {
                if let url = initialVideoURL {
                    await viewModel.loadVideoFromURL(url)
                }
            }
        }
    }
    
    // MARK: - Video Picker
    
    private var videoPickerView: some View {
        VStack(spacing: 24) {
            Image(systemName: "video.badge.plus")
                .font(.system(size: 60))
                .foregroundColor(.gray)
            
            Text("Select a video to edit")
                .font(.title2)
                .foregroundColor(.white)
            
            PhotosPicker(
                selection: $viewModel.selectedItem,
                matching: .videos
            ) {
                Text("Choose Video")
                    .font(.headline)
                    .foregroundColor(.white)
                    .padding(.horizontal, 32)
                    .padding(.vertical, 14)
                    .background(
                        LinearGradient(
                            colors: [.pink, .purple],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .cornerRadius(12)
            }
        }
    }
    
    // MARK: - Loading View
    
    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.5)
                .tint(.white)
            
            Text("Loading video...")
                .foregroundColor(.gray)
        }
    }
    
    // MARK: - Editor View
    
    private var editorView: some View {
        VStack(spacing: 0) {
            // Video Preview
            videoPreview
                .frame(maxHeight: UIScreen.main.bounds.height * 0.5)
            
            // Editor Controls
            ScrollView {
                VStack(spacing: 24) {
                    // Trim Controls
                    trimSection
                    
                    Divider().background(Color.gray.opacity(0.3))
                    
                    // Crop Presets
                    cropSection
                    
                    Divider().background(Color.gray.opacity(0.3))
                    
                    // Cover Selection
                    coverSection
                    
                    Divider().background(Color.gray.opacity(0.3))
                    
                    // Music Section
                    musicSection
                    
                    Divider().background(Color.gray.opacity(0.3))
                    
                    // Export Quality
                    qualitySection
                }
                .padding()
            }
            .background(Color(.systemBackground))
        }
    }
    
    // MARK: - Video Preview
    
    private var videoPreview: some View {
        ZStack {
            if let player = viewModel.player {
                VideoPlayer(player: player)
                    .aspectRatio(contentMode: .fit)
                    .overlay(cropOverlay)
                    .onTapGesture {
                        viewModel.togglePlayback()
                    }
            }
            
            // Play/Pause overlay
            if !viewModel.isPlaying {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 60))
                    .foregroundColor(.white.opacity(0.8))
                    .onTapGesture {
                        viewModel.togglePlayback()
                    }
            }
        }
        .background(Color.black)
    }
    
    // MARK: - Crop Overlay
    
    @ViewBuilder
    private var cropOverlay: some View {
        if viewModel.selectedCrop != .original {
            GeometryReader { geometry in
                let aspectRatio = viewModel.selectedCrop.aspectRatio ?? 1
                let previewSize = geometry.size
                
                let cropRect = calculateCropRect(
                    previewSize: previewSize,
                    aspectRatio: aspectRatio
                )
                
                ZStack {
                    // Darken outside crop area
                    Rectangle()
                        .fill(Color.black.opacity(0.5))
                        .mask(
                            Rectangle()
                                .overlay(
                                    Rectangle()
                                        .frame(width: cropRect.width, height: cropRect.height)
                                        .position(x: previewSize.width / 2, y: previewSize.height / 2)
                                        .blendMode(.destinationOut)
                                )
                        )
                    
                    // Crop border
                    Rectangle()
                        .stroke(Color.white, lineWidth: 2)
                        .frame(width: cropRect.width, height: cropRect.height)
                }
            }
        }
    }
    
    private func calculateCropRect(previewSize: CGSize, aspectRatio: CGFloat) -> CGRect {
        let previewAspect = previewSize.width / previewSize.height
        
        var cropWidth: CGFloat
        var cropHeight: CGFloat
        
        if aspectRatio > previewAspect {
            // Crop is wider than preview
            cropWidth = previewSize.width * 0.9
            cropHeight = cropWidth / aspectRatio
        } else {
            // Crop is taller than preview
            cropHeight = previewSize.height * 0.9
            cropWidth = cropHeight * aspectRatio
        }
        
        return CGRect(
            x: (previewSize.width - cropWidth) / 2,
            y: (previewSize.height - cropHeight) / 2,
            width: cropWidth,
            height: cropHeight
        )
    }
    
    // MARK: - Trim Section
    
    private var trimSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "scissors")
                Text("Trim")
                    .font(.headline)
                Spacer()
                Text(formatDuration(viewModel.trimmedDuration))
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            
            // Timeline with thumbnails would go here
            // Simplified version with sliders
            
            VStack(spacing: 8) {
                HStack {
                    Text("Start: \(formatTime(viewModel.trimStart))")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("End: \(formatTime(viewModel.trimEnd))")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                // Trim range slider
                TrimRangeSlider(
                    start: $viewModel.trimStart,
                    end: $viewModel.trimEnd,
                    range: 0...viewModel.duration,
                    currentTime: viewModel.currentTime,
                    onStartChanged: { viewModel.updateTrimStart($0) },
                    onEndChanged: { viewModel.updateTrimEnd($0) }
                )
                .frame(height: 60)
            }
            
            // Playback position
            HStack {
                Text(formatTime(viewModel.currentTime))
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                Slider(
                    value: Binding(
                        get: { viewModel.currentTime },
                        set: { viewModel.seek(to: $0) }
                    ),
                    in: viewModel.trimStart...max(viewModel.trimStart + 0.1, viewModel.trimEnd)
                )
                .tint(.pink)
                
                Text(formatTime(viewModel.trimEnd))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }
    
    // MARK: - Crop Section
    
    private var cropSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "crop")
                Text("Crop")
                    .font(.headline)
            }
            
            HStack(spacing: 12) {
                ForEach(CropPreset.allCases) { preset in
                    Button {
                        viewModel.selectedCrop = preset
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: preset.icon)
                                .font(.title2)
                            Text(preset.rawValue)
                                .font(.caption)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            viewModel.selectedCrop == preset
                            ? Color.pink.opacity(0.2)
                            : Color.gray.opacity(0.1)
                        )
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(
                                    viewModel.selectedCrop == preset ? Color.pink : Color.clear,
                                    lineWidth: 2
                                )
                        )
                    }
                    .foregroundColor(viewModel.selectedCrop == preset ? .pink : .primary)
                }
            }
        }
    }
    
    // MARK: - Cover Section
    
    private var coverSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "photo")
                Text("Cover")
                    .font(.headline)
            }
            
            HStack(spacing: 16) {
                // Cover preview
                if let coverImage = viewModel.coverImage {
                    Image(uiImage: coverImage)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 80, height: 120)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.gray.opacity(0.3))
                        .frame(width: 80, height: 120)
                        .overlay(
                            ProgressView()
                        )
                }
                
                VStack(alignment: .leading, spacing: 8) {
                    Text("Select frame for cover")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    
                    Slider(
                        value: Binding(
                            get: { viewModel.coverTime },
                            set: { viewModel.updateCoverTime($0) }
                        ),
                        in: viewModel.trimStart...max(viewModel.trimStart + 0.1, viewModel.trimEnd)
                    )
                    .tint(.pink)
                    
                    Text(formatTime(viewModel.coverTime))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }
    
    // MARK: - Music Section
    
    private var musicSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "music.note")
                Text("Audio")
                    .font(.headline)
            }
            
            // Video volume
            VStack(alignment: .leading, spacing: 4) {
                Text("Video Volume")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                
                HStack {
                    Image(systemName: "speaker.fill")
                        .foregroundColor(.secondary)
                    Slider(
                        value: Binding(
                            get: { viewModel.videoVolume },
                            set: { viewModel.updateVideoVolume($0) }
                        ),
                        in: 0...1
                    )
                    .tint(.pink)
                    Image(systemName: "speaker.wave.3.fill")
                        .foregroundColor(.secondary)
                }
            }
            
            // Music
            if let musicName = viewModel.musicName {
                HStack {
                    Image(systemName: "music.note")
                        .foregroundColor(.pink)
                    Text(musicName)
                        .lineLimit(1)
                    Spacer()
                    Button {
                        viewModel.removeMusic()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.gray)
                    }
                }
                .padding()
                .background(Color.gray.opacity(0.1))
                .cornerRadius(8)
                
                // Music volume
                VStack(alignment: .leading, spacing: 4) {
                    Text("Music Volume")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    
                    HStack {
                        Image(systemName: "speaker.fill")
                            .foregroundColor(.secondary)
                        Slider(
                            value: Binding(
                                get: { viewModel.musicVolume },
                                set: { viewModel.updateMusicVolume($0) }
                            ),
                            in: 0...1
                        )
                        .tint(.purple)
                        Image(systemName: "speaker.wave.3.fill")
                            .foregroundColor(.secondary)
                    }
                }
            } else {
                Button {
                    // TODO: Implement music picker
                    // For now, show placeholder
                } label: {
                    HStack {
                        Image(systemName: "plus.circle.fill")
                        Text("Add Music")
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.gray.opacity(0.1))
                    .cornerRadius(8)
                }
                .foregroundColor(.pink)
            }
        }
    }
    
    // MARK: - Quality Section
    
    private var qualitySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "sparkles")
                Text("Export Quality")
                    .font(.headline)
            }
            
            Picker("Quality", selection: $viewModel.exportQuality) {
                ForEach(ExportQuality.allCases) { quality in
                    Text(quality.rawValue).tag(quality)
                }
            }
            .pickerStyle(.segmented)
        }
    }
    
    // MARK: - Exporting View
    
    private func exportingView(progress: Double) -> some View {
        VStack(spacing: 24) {
            ZStack {
                Circle()
                    .stroke(Color.gray.opacity(0.3), lineWidth: 8)
                    .frame(width: 100, height: 100)
                
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        LinearGradient(
                            colors: [.pink, .purple],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: 8, lineCap: .round)
                    )
                    .frame(width: 100, height: 100)
                    .rotationEffect(.degrees(-90))
                
                Text("\(Int(progress * 100))%")
                    .font(.title2.bold())
                    .foregroundColor(.white)
            }
            
            Text("Exporting video...")
                .font(.headline)
                .foregroundColor(.white)
            
            Button("Cancel") {
                viewModel.cancelExport()
            }
            .foregroundColor(.red)
        }
    }
    
    // MARK: - Done View
    
    private func doneView(url: URL) -> some View {
        VStack(spacing: 24) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 60))
                .foregroundColor(.green)
            
            Text("Export Complete!")
                .font(.title2.bold())
                .foregroundColor(.white)
            
            Text("Your video is ready")
                .foregroundColor(.gray)
            
            HStack(spacing: 16) {
                Button {
                    viewModel.reset()
                } label: {
                    Text("Edit Another")
                        .font(.headline)
                        .foregroundColor(.white)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                        .background(Color.gray.opacity(0.3))
                        .cornerRadius(8)
                }
                
                Button {
                    onExportComplete?(url, viewModel.coverImage)
                    dismiss()
                } label: {
                    Text("Continue")
                        .font(.headline)
                        .foregroundColor(.white)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                        .background(
                            LinearGradient(
                                colors: [.pink, .purple],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .cornerRadius(8)
                }
            }
        }
    }
    
    // MARK: - Error View
    
    private func errorView(error: String) -> some View {
        VStack(spacing: 24) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 60))
                .foregroundColor(.red)
            
            Text("Export Failed")
                .font(.title2.bold())
                .foregroundColor(.white)
            
            Text(error)
                .font(.subheadline)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            
            Button {
                viewModel.state = .editing
            } label: {
                Text("Try Again")
                    .font(.headline)
                    .foregroundColor(.white)
                    .padding(.horizontal, 32)
                    .padding(.vertical, 12)
                    .background(
                        LinearGradient(
                            colors: [.pink, .purple],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .cornerRadius(8)
            }
        }
    }
    
    // MARK: - Helpers
    
    private func formatTime(_ seconds: Double) -> String {
        let mins = Int(seconds) / 60
        let secs = Int(seconds) % 60
        return String(format: "%d:%02d", mins, secs)
    }
    
    private func formatDuration(_ seconds: Double) -> String {
        if seconds < 60 {
            return String(format: "%.1fs", seconds)
        }
        let mins = Int(seconds) / 60
        let secs = Int(seconds) % 60
        return "\(mins)m \(secs)s"
    }
}

// MARK: - Trim Range Slider

struct TrimRangeSlider: View {
    @Binding var start: Double
    @Binding var end: Double
    let range: ClosedRange<Double>
    let currentTime: Double
    var onStartChanged: (Double) -> Void
    var onEndChanged: (Double) -> Void
    
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                // Background track
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.gray.opacity(0.3))
                
                // Selected range
                RoundedRectangle(cornerRadius: 4)
                    .fill(
                        LinearGradient(
                            colors: [.pink.opacity(0.5), .purple.opacity(0.5)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(
                        width: (end - start) / (range.upperBound - range.lowerBound) * geometry.size.width,
                        height: geometry.size.height
                    )
                    .offset(x: (start - range.lowerBound) / (range.upperBound - range.lowerBound) * geometry.size.width)
                
                // Current time indicator
                Rectangle()
                    .fill(Color.white)
                    .frame(width: 2)
                    .offset(x: (currentTime - range.lowerBound) / (range.upperBound - range.lowerBound) * geometry.size.width)
                
                // Start handle
                trimHandle(position: start, color: .pink)
                    .offset(x: (start - range.lowerBound) / (range.upperBound - range.lowerBound) * geometry.size.width - 10)
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                let newValue = range.lowerBound + (value.location.x / geometry.size.width) * (range.upperBound - range.lowerBound)
                                onStartChanged(newValue)
                            }
                    )
                
                // End handle
                trimHandle(position: end, color: .purple)
                    .offset(x: (end - range.lowerBound) / (range.upperBound - range.lowerBound) * geometry.size.width - 10)
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                let newValue = range.lowerBound + (value.location.x / geometry.size.width) * (range.upperBound - range.lowerBound)
                                onEndChanged(newValue)
                            }
                    )
            }
        }
    }
    
    private func trimHandle(position: Double, color: Color) -> some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(color)
            .frame(width: 20)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(Color.white, lineWidth: 2)
            )
    }
}

// MARK: - Preview

#Preview {
    VideoEditorView()
}
