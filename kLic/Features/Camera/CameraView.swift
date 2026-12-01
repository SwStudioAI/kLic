//
//  CameraView.swift
//  kLic
//
//  Camera view for recording reels with editing options
//

import SwiftUI
import AVFoundation
import PhotosUI

struct CameraView: View {
    @StateObject private var viewModel = CameraViewModel()
    @StateObject private var uploadViewModel = VideoUploadViewModel()
    @Environment(\.dismiss) private var dismiss
    
    @State private var showVideoEditor = false
    @State private var showCaptionEditor = false
    @State private var showPhotoPicker = false
    @State private var selectedVideoItem: PhotosPickerItem?
    @State private var importedVideoURL: URL?
    @State private var editedVideoURL: URL?
    @State private var coverImage: UIImage?
    @State private var showUploadProgress = false
    @State private var caption: String = ""
    @State private var visibility: String = "public"
    @State private var isLoadingVideo = false
    
    var body: some View {
        ZStack {
            // Camera Preview
            CameraPreviewView(session: viewModel.session)
                .ignoresSafeArea()
            
            // Overlay UI
            VStack {
                // Top Bar - Editing Options
                topBar
                
                Spacer()
                
                // Recording indicator
                if viewModel.isRecording {
                    recordingIndicator
                }
                
                // Bottom Controls
                bottomControls
            }
            
            // Video Loading Overlay
            if isLoadingVideo {
                videoLoadingOverlay
            }
            
            // Upload Progress Overlay
            if showUploadProgress {
                uploadProgressOverlay
            }
        }
        .onAppear {
            viewModel.checkPermissions()
        }
        .onDisappear {
            viewModel.stopSession()
        }
        .onChange(of: selectedVideoItem) { _, item in
            if let item = item {
                loadVideo(from: item)
            }
        }
        .onChange(of: viewModel.recordedVideoURL) { _, url in
            // Cuando termina la grabación, abrir el editor
            if let url = url {
                print("📹 [CameraView] Recording finished - URL: \(url.lastPathComponent)")
                print("📹 [CameraView] Setting showVideoEditor = true")
                showVideoEditor = true
            }
        }
        .fullScreenCover(isPresented: $showVideoEditor) {
            if let url = importedVideoURL ?? viewModel.recordedVideoURL {
                VideoEditorView(initialVideoURL: url) { exportedURL, exportedCoverImage in
                    // Save exported video and cover, then show caption editor
                    self.editedVideoURL = exportedURL
                    self.coverImage = exportedCoverImage
                    self.showCaptionEditor = true
                }
                .onAppear {
                    print("📹 [CameraView] Presenting VideoEditorView with URL: \(url.lastPathComponent)")
                }
            }
        }
        .sheet(isPresented: $showCaptionEditor) {
            if let videoURL = editedVideoURL {
                CaptionEditorView(
                    caption: $caption,
                    visibility: $visibility,
                    videoURL: videoURL,
                    onPublish: {
                        showCaptionEditor = false
                        startUpload(url: videoURL)
                    },
                    onCancel: {
                        showCaptionEditor = false
                        // Clear state
                        editedVideoURL = nil
                        coverImage = nil
                        caption = ""
                    }
                )
            }
        }
        .onChange(of: showVideoEditor) { _, isShowing in
            // Limpiar URL cuando se cierra el editor para evitar reapertura
            if !isShowing {
                viewModel.recordedVideoURL = nil
                importedVideoURL = nil
            }
        }
        .alert("Camera Access Required", isPresented: $viewModel.showPermissionAlert) {
            Button("Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancel", role: .cancel) {
                dismiss()
            }
        } message: {
            Text("Please enable camera access in Settings to record videos.")
        }
    }
    
    // MARK: - Top Bar (Editing Options)
    
    private var topBar: some View {
        VStack(spacing: 0) {
            // Status bar background
            Color.black.opacity(0.3)
                .frame(height: 44)
                .ignoresSafeArea(edges: .top)
            
            // Options bar
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 20) {
                    // Close button
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.title2)
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                    }
                    
                    Divider()
                        .frame(height: 24)
                        .background(Color.white.opacity(0.3))
                    
                    // Flash toggle
                    optionButton(
                        icon: viewModel.flashMode == .on ? "bolt.fill" : "bolt.slash",
                        label: "Flash",
                        isActive: viewModel.flashMode == .on
                    ) {
                        viewModel.toggleFlash()
                    }
                    
                    // Timer
                    optionButton(
                        icon: "timer",
                        label: viewModel.timerDuration > 0 ? "\(viewModel.timerDuration)s" : "Timer",
                        isActive: viewModel.timerDuration > 0
                    ) {
                        viewModel.cycleTimer()
                    }
                    
                    // Speed
                    optionButton(
                        icon: "speedometer",
                        label: viewModel.recordingSpeed.label,
                        isActive: viewModel.recordingSpeed != .normal
                    ) {
                        viewModel.cycleSpeed()
                    }
                    
                    // Filters (placeholder)
                    optionButton(
                        icon: "camera.filters",
                        label: "Filters",
                        isActive: false
                    ) {
                        // TODO: Show filters
                    }
                    
                    // Effects (placeholder)
                    optionButton(
                        icon: "sparkles",
                        label: "Effects",
                        isActive: false
                    ) {
                        // TODO: Show effects
                    }
                    
                    // Music
                    optionButton(
                        icon: "music.note",
                        label: "Music",
                        isActive: false
                    ) {
                        // TODO: Add music
                    }
                    
                    Spacer().frame(width: 20)
                }
                .padding(.horizontal)
            }
            .frame(height: 60)
            .background(Color.black.opacity(0.3))
        }
    }
    
    private func optionButton(icon: String, label: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 20))
                Text(label)
                    .font(.caption2)
            }
            .foregroundColor(isActive ? .yellow : .white)
            .frame(minWidth: 50)
        }
    }
    
    // MARK: - Recording Indicator
    
    private var recordingIndicator: some View {
        HStack {
            Circle()
                .fill(Color.red)
                .frame(width: 12, height: 12)
            
            Text(viewModel.recordingDurationText)
                .font(.system(.body, design: .monospaced))
                .foregroundColor(.white)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.5))
        .cornerRadius(20)
    }
    
    // MARK: - Bottom Controls
    
    private var bottomControls: some View {
        VStack(spacing: 20) {
            // Duration selector
            HStack(spacing: 16) {
                ForEach([15, 30, 60], id: \.self) { duration in
                    Button {
                        viewModel.maxRecordingDuration = duration
                    } label: {
                        Text("\(duration)s")
                            .font(.subheadline.bold())
                            .foregroundColor(viewModel.maxRecordingDuration == duration ? .white : .gray)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                viewModel.maxRecordingDuration == duration
                                ? Color.white.opacity(0.2)
                                : Color.clear
                            )
                            .cornerRadius(16)
                    }
                }
            }
            
            // Main controls
            HStack(spacing: 40) {
                // Gallery picker
                PhotosPicker(selection: $selectedVideoItem, matching: .videos) {
                    if let thumbnail = viewModel.lastVideoThumbnail {
                        Image(uiImage: thumbnail)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 44, height: 44)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(Color.white, lineWidth: 2)
                            )
                    } else {
                        Image(systemName: "photo.on.rectangle")
                            .font(.title)
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                    }
                }
                
                // Record button
                Button {
                    if viewModel.isRecording {
                        viewModel.stopRecording()
                    } else {
                        viewModel.startRecording()
                    }
                } label: {
                    ZStack {
                        Circle()
                            .stroke(Color.white, lineWidth: 4)
                            .frame(width: 80, height: 80)
                        
                        if viewModel.isRecording {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.red)
                                .frame(width: 32, height: 32)
                        } else {
                            Circle()
                                .fill(Color.red)
                                .frame(width: 64, height: 64)
                        }
                    }
                }
                
                // Flip camera
                Button {
                    viewModel.flipCamera()
                } label: {
                    Image(systemName: "camera.rotate")
                        .font(.title)
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                }
            }
            .padding(.bottom, 30)
        }
        .padding(.horizontal)
        .background(
            LinearGradient(
                colors: [.clear, .black.opacity(0.5)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }
    
    // MARK: - Upload Progress Overlay
    
    private var uploadProgressOverlay: some View {
        ZStack {
            Color.black.opacity(0.8)
                .ignoresSafeArea()
            
            VStack(spacing: 24) {
                switch uploadViewModel.uploadState {
                case .idle:
                    EmptyView()
                    
                case .preparing:
                    ProgressView()
                        .scaleEffect(1.5)
                        .tint(.white)
                    Text("Preparing...")
                        .foregroundColor(.white)
                    
                case .uploading(let progress):
                    uploadProgressView(progress: progress, label: "Uploading")
                    
                case .creatingPost:
                    ProgressView()
                        .scaleEffect(1.5)
                        .tint(.white)
                    Text("Creating post...")
                        .foregroundColor(.white)
                    
                case .success:
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 60))
                        .foregroundColor(.green)
                    Text("Upload Complete!")
                        .font(.title2.bold())
                        .foregroundColor(.white)
                    
                    Text("Your video is being processed and will appear in your profile shortly.")
                        .font(.subheadline)
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                    
                    Button("Done") {
                        showUploadProgress = false
                        uploadViewModel.reset()
                        // Clear all state
                        editedVideoURL = nil
                        coverImage = nil
                        caption = ""
                        visibility = "public"
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                    
                case .failed(let error):
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 60))
                        .foregroundColor(.red)
                    Text("Upload Failed")
                        .font(.title2.bold())
                        .foregroundColor(.white)
                    Text(error)
                        .font(.subheadline)
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                    
                    HStack(spacing: 16) {
                        Button("Cancel") {
                            showUploadProgress = false
                            uploadViewModel.reset()
                        }
                        .foregroundColor(.white)
                        
                        Button("Retry") {
                            if let url = editedVideoURL {
                                startUpload(url: url)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                
                // Cancel button during upload
                if uploadViewModel.uploadState.isActive {
                    Button("Cancel Upload") {
                        showUploadProgress = false
                        uploadViewModel.reset()
                    }
                    .foregroundColor(.red)
                }
            }
            .padding()
        }
    }
    
    private func uploadProgressView(progress: Double, label: String) -> some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .stroke(Color.gray.opacity(0.3), lineWidth: 8)
                    .frame(width: 100, height: 100)
                
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        LinearGradient(colors: [.pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing),
                        style: StrokeStyle(lineWidth: 8, lineCap: .round)
                    )
                    .frame(width: 100, height: 100)
                    .rotationEffect(.degrees(-90))
                
                Text("\(Int(progress * 100))%")
                    .font(.title2.bold())
                    .foregroundColor(.white)
            }
            
            Text(label)
                .foregroundColor(.white)
        }
    }
    
    // MARK: - Video Loading Overlay
    
    private var videoLoadingOverlay: some View {
        ZStack {
            Color.black.opacity(0.8)
                .ignoresSafeArea()
            
            VStack(spacing: 20) {
                ProgressView()
                    .scaleEffect(1.5)
                    .tint(.white)
                
                Text("Loading video...")
                    .font(.headline)
                    .foregroundColor(.white)
                
                Text("This may take a moment for large videos")
                    .font(.subheadline)
                    .foregroundColor(.gray)
            }
        }
    }
    
    // MARK: - Helper Methods
    
    private func loadVideo(from item: PhotosPickerItem) {
        print("📹 [CameraView] Starting to load video from PhotosPicker...")
        let startTime = CFAbsoluteTimeGetCurrent()
        isLoadingVideo = true
        
        Task {
            print("📹 [CameraView] Loading transferable...")
            if let data = try? await item.loadTransferable(type: VideoTransferable.self) {
                let loadTime = CFAbsoluteTimeGetCurrent() - startTime
                print("📹 [CameraView] Video loaded in \(String(format: "%.2f", loadTime))s - URL: \(data.url.lastPathComponent)")
                importedVideoURL = data.url
                isLoadingVideo = false
                print("📹 [CameraView] Setting showVideoEditor = true")
                showVideoEditor = true
            } else {
                print("❌ [CameraView] Failed to load video from PhotosPicker")
                isLoadingVideo = false
            }
        }
    }
    
    private func startUpload(url: URL) {
        showUploadProgress = true
        uploadViewModel.startUpload(fileURL: url, caption: caption, visibility: visibility)
    }
}

// MARK: - Camera Preview UIViewRepresentable

struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession
    
    func makeUIView(context: Context) -> CameraPreviewUIView {
        let view = CameraPreviewUIView()
        view.session = session
        return view
    }
    
    func updateUIView(_ uiView: CameraPreviewUIView, context: Context) {
        // Session is set in makeUIView, no updates needed
    }
}

/// Custom UIView that properly handles preview layer layout
final class CameraPreviewUIView: UIView {
    
    private var previewLayer: AVCaptureVideoPreviewLayer?
    
    var session: AVCaptureSession? {
        didSet {
            setupPreviewLayer()
        }
    }
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupPreviewLayer() {
        // Remove existing layer if any
        previewLayer?.removeFromSuperlayer()
        
        guard let session = session else { return }
        
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = bounds
        self.layer.addSublayer(layer)
        previewLayer = layer
    }
    
    override func layoutSubviews() {
        super.layoutSubviews()
        // This is the key fix! Update frame on every layout pass
        previewLayer?.frame = bounds
    }
}

// MARK: - Preview

#Preview {
    CameraView()
}
