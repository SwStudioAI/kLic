//
//  CameraViewModel.swift
//  kLic
//
//  ViewModel for camera recording functionality
//

import SwiftUI
import AVFoundation
import Combine
import Photos

// MARK: - Recording Speed

enum RecordingSpeed: CaseIterable {
    case slow // 0.5x
    case normal // 1x
    case fast // 2x
    
    var label: String {
        switch self {
        case .slow: return "0.5x"
        case .normal: return "1x"
        case .fast: return "2x"
        }
    }
    
    var rate: Float {
        switch self {
        case .slow: return 0.5
        case .normal: return 1.0
        case .fast: return 2.0
        }
    }
}

// MARK: - Camera Position

enum CameraPosition {
    case front
    case back
    
    var capturePosition: AVCaptureDevice.Position {
        switch self {
        case .front: return .front
        case .back: return .back
        }
    }
}

// MARK: - ViewModel

@MainActor
final class CameraViewModel: NSObject, ObservableObject {
    
    // MARK: - Published Properties
    
    @Published var isRecording = false
    @Published var recordingDuration: TimeInterval = 0
    @Published var recordedVideoURL: URL?
    @Published var flashMode: AVCaptureDevice.FlashMode = .off
    @Published var timerDuration: Int = 0 // 0, 3, or 10 seconds
    @Published var recordingSpeed: RecordingSpeed = .normal
    @Published var maxRecordingDuration: Int = 15 // seconds
    @Published var showPermissionAlert = false
    @Published var lastVideoThumbnail: UIImage?
    @Published var cameraPosition: CameraPosition = .back
    @Published var isSessionRunning = false
    
    var recordingDurationText: String {
        let minutes = Int(recordingDuration) / 60
        let seconds = Int(recordingDuration) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
    
    // MARK: - AVFoundation Properties
    
    let session = AVCaptureSession()
    private var videoOutput: AVCaptureMovieFileOutput?
    private var currentDevice: AVCaptureDevice?
    private var audioInput: AVCaptureDeviceInput?
    private var videoInput: AVCaptureDeviceInput?
    
    // Serial queue for camera operations
    private let sessionQueue = DispatchQueue(label: "com.klic.camera.session")
    
    // MARK: - Timer
    
    private var recordingTimer: Timer?
    private var countdownTimer: Timer?
    
    // MARK: - Initialization
    
    override init() {
        super.init()
        loadLastVideoThumbnail()
    }
    
    // MARK: - Permissions
    
    func checkPermissions() {
        print("📷 Checking camera permissions...")
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            print("✅ Camera authorized")
            checkAudioPermission()
        case .notDetermined:
            print("⏳ Requesting camera permission...")
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted {
                        print("✅ Camera permission granted")
                        self?.checkAudioPermission()
                    } else {
                        print("❌ Camera permission denied")
                        self?.showPermissionAlert = true
                    }
                }
            }
        case .denied, .restricted:
            print("❌ Camera permission denied/restricted")
            showPermissionAlert = true
        @unknown default:
            showPermissionAlert = true
        }
    }
    
    private func checkAudioPermission() {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            print("✅ Audio authorized")
            configureSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
                DispatchQueue.main.async {
                    print("🎤 Audio permission: \(granted)")
                    self?.configureSession()
                }
            }
        default:
            // Continue without audio
            print("⚠️ Audio not authorized, continuing without")
            configureSession()
        }
    }
    
    // MARK: - Session Configuration
    
    private func configureSession() {
        sessionQueue.async { [weak self] in
            self?.setupSession()
        }
    }
    
    private func setupSession() {
        print("📷 Setting up camera session...")
        
        session.beginConfiguration()
        
        // Set session preset
        if session.canSetSessionPreset(.hd1920x1080) {
            session.sessionPreset = .hd1920x1080
        } else if session.canSetSessionPreset(.hd1280x720) {
            session.sessionPreset = .hd1280x720
        }
        
        // Add video input
        if !addVideoInput(position: cameraPosition.capturePosition) {
            print("❌ Failed to add video input")
            session.commitConfiguration()
            return
        }
        
        // Add audio input
        addAudioInput()
        
        // Add movie output
        let output = AVCaptureMovieFileOutput()
        if session.canAddOutput(output) {
            session.addOutput(output)
            videoOutput = output
            print("✅ Movie output added")
        } else {
            print("❌ Cannot add movie output")
        }
        
        session.commitConfiguration()
        
        // Start the session
        print("📷 Starting camera session...")
        session.startRunning()
        
        DispatchQueue.main.async { [weak self] in
            self?.isSessionRunning = self?.session.isRunning ?? false
            print("📷 Session running: \(self?.isSessionRunning ?? false)")
        }
    }
    
    private func addVideoInput(position: AVCaptureDevice.Position) -> Bool {
        // Remove existing video input
        if let input = videoInput {
            session.removeInput(input)
            videoInput = nil
        }
        
        // Find camera device
        var device: AVCaptureDevice?
        
        // Try to get the best available camera
        if let dualCamera = AVCaptureDevice.default(.builtInDualCamera, for: .video, position: position) {
            device = dualCamera
        } else if let wideCamera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position) {
            device = wideCamera
        }
        
        guard let captureDevice = device else {
            print("❌ No camera available for position: \(position)")
            return false
        }
        
        currentDevice = captureDevice
        print("📷 Using camera: \(captureDevice.localizedName)")
        
        do {
            let input = try AVCaptureDeviceInput(device: captureDevice)
            if session.canAddInput(input) {
                session.addInput(input)
                videoInput = input
                print("✅ Video input added")
                return true
            } else {
                print("❌ Cannot add video input to session")
                return false
            }
        } catch {
            print("❌ Failed to create video input: \(error.localizedDescription)")
            return false
        }
    }
    
    private func addAudioInput() {
        guard let device = AVCaptureDevice.default(for: .audio) else {
            print("⚠️ No audio device available")
            return
        }
        
        do {
            let input = try AVCaptureDeviceInput(device: device)
            if session.canAddInput(input) {
                session.addInput(input)
                audioInput = input
                print("✅ Audio input added")
            }
        } catch {
            print("⚠️ Failed to create audio input: \(error.localizedDescription)")
        }
    }
    
    // MARK: - Camera Controls
    
    func flipCamera() {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            
            self.session.beginConfiguration()
            
            let newPosition: CameraPosition = self.cameraPosition == .back ? .front : .back
            
            if self.addVideoInput(position: newPosition.capturePosition) {
                DispatchQueue.main.async {
                    self.cameraPosition = newPosition
                }
            }
            
            self.session.commitConfiguration()
        }
    }
    
    func toggleFlash() {
        guard let device = currentDevice, device.hasTorch else { return }
        
        sessionQueue.async { [weak self] in
            do {
                try device.lockForConfiguration()
                
                if device.torchMode == .on {
                    device.torchMode = .off
                    DispatchQueue.main.async {
                        self?.flashMode = .off
                    }
                } else {
                    try device.setTorchModeOn(level: 1.0)
                    DispatchQueue.main.async {
                        self?.flashMode = .on
                    }
                }
                
                device.unlockForConfiguration()
            } catch {
                print("❌ Failed to toggle flash: \(error)")
            }
        }
    }
    
    func cycleTimer() {
        switch timerDuration {
        case 0: timerDuration = 3
        case 3: timerDuration = 10
        default: timerDuration = 0
        }
    }
    
    func cycleSpeed() {
        switch recordingSpeed {
        case .slow: recordingSpeed = .normal
        case .normal: recordingSpeed = .fast
        case .fast: recordingSpeed = .slow
        }
    }
    
    // MARK: - Recording
    
    func startRecording() {
        guard let output = videoOutput, !isRecording else { return }
        
        if timerDuration > 0 {
            startCountdown()
            return
        }
        
        beginRecording(output: output)
    }
    
    private func startCountdown() {
        var countdown = timerDuration
        
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] timer in
            countdown -= 1
            
            if countdown <= 0 {
                timer.invalidate()
                DispatchQueue.main.async { [weak self] in
                    guard let output = self?.videoOutput else { return }
                    self?.beginRecording(output: output)
                }
            }
        }
    }
    
    private func beginRecording(output: AVCaptureMovieFileOutput) {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            
            // Generate output URL
            let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let outputURL = documentsPath.appendingPathComponent("recording_\(UUID().uuidString).mov")
            
            // Configure output connection
            if let connection = output.connection(with: .video) {
                if connection.isVideoStabilizationSupported {
                    connection.preferredVideoStabilizationMode = .auto
                }
            }
            
            // Start recording
            output.startRecording(to: outputURL, recordingDelegate: self)
            
            DispatchQueue.main.async {
                self.isRecording = true
                self.recordingDuration = 0
                
                // Start duration timer
                self.recordingTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                    guard let self = self else { return }
                    self.recordingDuration += 0.1
                    
                    // Auto-stop at max duration
                    if self.recordingDuration >= Double(self.maxRecordingDuration) {
                        self.stopRecording()
                    }
                }
            }
        }
    }
    
    func stopRecording() {
        guard isRecording else { return }
        
        sessionQueue.async { [weak self] in
            self?.videoOutput?.stopRecording()
        }
        
        recordingTimer?.invalidate()
        recordingTimer = nil
        countdownTimer?.invalidate()
        countdownTimer = nil
        isRecording = false
    }
    
    func stopSession() {
        stopRecording()
        sessionQueue.async { [weak self] in
            self?.session.stopRunning()
            DispatchQueue.main.async {
                self?.isSessionRunning = false
            }
        }
    }
    
    // MARK: - Gallery Thumbnail
    
    private func loadLastVideoThumbnail() {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 1
        options.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.video.rawValue)
        
        let result = PHAsset.fetchAssets(with: options)
        
        guard let asset = result.firstObject else { return }
        
        let imageManager = PHImageManager.default()
        let options2 = PHImageRequestOptions()
        options2.isSynchronous = false
        options2.deliveryMode = .highQualityFormat
        
        imageManager.requestImage(
            for: asset,
            targetSize: CGSize(width: 100, height: 100),
            contentMode: .aspectFill,
            options: options2
        ) { [weak self] image, _ in
            DispatchQueue.main.async {
                self?.lastVideoThumbnail = image
            }
        }
    }
}

// MARK: - AVCaptureFileOutputRecordingDelegate

extension CameraViewModel: AVCaptureFileOutputRecordingDelegate {
    nonisolated func fileOutput(
        _ output: AVCaptureFileOutput,
        didStartRecordingTo fileURL: URL,
        from connections: [AVCaptureConnection]
    ) {
        print("📹 [CameraViewModel] Recording STARTED to: \(fileURL.lastPathComponent)")
    }
    
    nonisolated func fileOutput(
        _ output: AVCaptureFileOutput,
        didFinishRecordingTo outputFileURL: URL,
        from connections: [AVCaptureConnection],
        error: Error?
    ) {
        print("📹 [CameraViewModel] Recording FINISHED - checking file...")
        let startTime = CFAbsoluteTimeGetCurrent()
        
        if let error = error {
            print("⚠️ [CameraViewModel] Recording finished with error: \(error.localizedDescription)")
            // Check if file was still saved despite error
            let fileExists = FileManager.default.fileExists(atPath: outputFileURL.path)
            if !fileExists {
                print("❌ [CameraViewModel] File does not exist after error")
                return
            }
            print("✅ [CameraViewModel] File exists despite error, continuing...")
        }
        
        // Verify file exists and has content
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: outputFileURL.path),
              let fileSize = attributes[.size] as? Int64,
              fileSize > 0 else {
            print("❌ [CameraViewModel] File validation failed - no attributes or zero size")
            return
        }
        
        let fileSizeMB = Double(fileSize) / (1024 * 1024)
        print("📹 [CameraViewModel] File validated - Size: \(String(format: "%.2f", fileSizeMB)) MB")
        
        let validationTime = CFAbsoluteTimeGetCurrent() - startTime
        print("📹 [CameraViewModel] File validation took: \(String(format: "%.3f", validationTime))s")
        
        print("📹 [CameraViewModel] Dispatching to main thread to set recordedVideoURL...")
        DispatchQueue.main.async { [weak self] in
            print("📹 [CameraViewModel] Setting recordedVideoURL on main thread")
            self?.recordedVideoURL = outputFileURL
        }
    }
}

// MARK: - Video Upload Extension

extension CameraViewModel {
    
    /// Upload video and create post
    func uploadVideoAndCreatePost(
        fileURL: URL,
        caption: String,
        visibility: String = "public",
        onProgress: @escaping (Double) -> Void,
        onComplete: @escaping (Result<String, Error>) -> Void
    ) {
        Task {
            do {
                // Step 1: Upload video
                onProgress(0.3)
                let mediaId = try await uploadVideo(fileURL: fileURL)
                
                // Step 2: Create post
                onProgress(0.8)
                let postId = try await createPost(
                    text: caption.isEmpty ? "Check out my video!" : caption,
                    mediaIds: [mediaId],
                    visibility: visibility
                )
                
                onProgress(1.0)
                onComplete(.success(postId))
                
            } catch {
                onComplete(.failure(error))
            }
        }
    }
    
    private func uploadVideo(fileURL: URL) async throws -> String {
        let boundary = UUID().uuidString
        var body = Data()
        
        // Add file data
        let fileData = try Data(contentsOf: fileURL)
        let filename = fileURL.lastPathComponent
        
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: video/mp4\r\n\r\n".data(using: .utf8)!)
        body.append(fileData)
        body.append("\r\n".data(using: .utf8)!)
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)
        
        // Create request
        guard let url = URL(string: "https://api.k-lic.com/api/v1/media/upload") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        
        // Add authorization from TokenStore
        if let token = TokenStore.shared.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        
        // Perform upload
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw URLError(.badServerResponse)
        }
        
        // Parse response
        struct MediaUploadResponse: Decodable {
            let id: String
        }
        
        let decoder = JSONDecoder()
        let uploadResponse = try decoder.decode(MediaUploadResponse.self, from: data)
        
        return uploadResponse.id
    }
    
    private func createPost(text: String, mediaIds: [String], visibility: String) async throws -> String {
        struct CreatePostRequest: Encodable {
            let text: String
            let visibility: String
            let mediaIds: [String]?
            
            enum CodingKeys: String, CodingKey {
                case text
                case visibility
                case mediaIds = "media_ids"
            }
        }
        
        let requestBody = CreatePostRequest(
            text: text,
            visibility: visibility,
            mediaIds: mediaIds.isEmpty ? nil : mediaIds
        )
        
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        let body = try encoder.encode(requestBody)
        
        guard let url = URL(string: "https://api.k-lic.com/api/v1/posts") else {
            throw URLError(.badURL)
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        
        // Add authorization from TokenStore
        if let token = TokenStore.shared.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        
        // Perform request
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw URLError(.badServerResponse)
        }
        
        struct PostResponse: Decodable {
            let id: String
        }
        
        let decoder = JSONDecoder()
        let postResponse = try decoder.decode(PostResponse.self, from: data)
        
        return postResponse.id
    }
}

