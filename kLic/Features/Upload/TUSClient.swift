//
//  TUSClient.swift
//  kLic
//
//  Upload client that supports both TUS protocol and direct Cloudflare Stream uploads
//  TUS Protocol: https://tus.io/protocols/resumable-upload.html
//

import Foundation

// MARK: - TUS Upload State

enum TUSUploadState: Equatable {
    case idle
    case uploading(progress: Double)
    case paused(offset: Int64)
    case completed
    case failed(error: String)
    
    static func == (lhs: TUSUploadState, rhs: TUSUploadState) -> Bool {
        switch (lhs, rhs) {
        case (.idle, .idle), (.completed, .completed):
            return true
        case (.uploading(let p1), .uploading(let p2)):
            return p1 == p2
        case (.paused(let o1), .paused(let o2)):
            return o1 == o2
        case (.failed(let e1), .failed(let e2)):
            return e1 == e2
        default:
            return false
        }
    }
}

// MARK: - TUS Upload Progress

struct TUSUploadProgress {
    let bytesUploaded: Int64
    let totalBytes: Int64
    var progress: Double {
        guard totalBytes > 0 else { return 0 }
        return Double(bytesUploaded) / Double(totalBytes)
    }
}

// MARK: - TUS Client Error

enum TUSError: LocalizedError {
    case fileNotFound
    case invalidUploadURL
    case uploadFailed(statusCode: Int, message: String)
    case networkError(Error)
    case cancelled
    case serverError(String)
    
    var errorDescription: String? {
        switch self {
        case .fileNotFound:
            return "Video file not found"
        case .invalidUploadURL:
            return "Invalid upload URL"
        case .uploadFailed(let code, let message):
            return "Upload failed (\(code)): \(message)"
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        case .cancelled:
            return "Upload cancelled"
        case .serverError(let message):
            return "Server error: \(message)"
        }
    }
}

// MARK: - TUS Client

actor TUSClient {
    
    // TUS Protocol Version
    private let tusVersion = "1.0.0"
    
    // Chunk size for TUS uploads (5MB)
    private let chunkSize: Int = 5 * 1024 * 1024
    
    // Upload state persistence key prefix
    private let offsetKeyPrefix = "tus_offset_"
    
    // Current upload task
    private var currentTask: URLSessionTask?
    private var isCancelled = false
    
    // MARK: - Upload
    
    /// Upload file to endpoint with progress reporting
    /// Automatically detects if URL is TUS or direct Cloudflare Stream upload
    func upload(
        fileURL: URL,
        to uploadURL: URL,
        onProgress: @escaping (TUSUploadProgress) -> Void
    ) async throws {
        isCancelled = false
        
        // Validate file exists
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            throw TUSError.fileNotFound
        }
        
        // Detect upload type based on URL
        let isTUSUpload = uploadURL.absoluteString.contains("/tus/")
        
        if isTUSUpload {
            try await performTUSUpload(fileURL: fileURL, to: uploadURL, onProgress: onProgress)
        } else {
            try await performDirectUpload(fileURL: fileURL, to: uploadURL, onProgress: onProgress)
        }
    }
    
    // MARK: - Direct Cloudflare Stream Upload
    
    /// Performs a direct upload to Cloudflare Stream using multipart/form-data POST
    private func performDirectUpload(
        fileURL: URL,
        to uploadURL: URL,
        onProgress: @escaping (TUSUploadProgress) -> Void
    ) async throws {
        // Get file size
        let fileAttributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        guard let fileSize = fileAttributes[.size] as? Int64 else {
            throw TUSError.fileNotFound
        }
        
        // Read file data
        let fileData = try Data(contentsOf: fileURL)
        
        // Create multipart form data
        let boundary = UUID().uuidString
        var body = Data()
        
        // Add file field
        let filename = fileURL.lastPathComponent
        let mimeType = fileURL.pathExtension.lowercased() == "mov" ? "video/quicktime" : "video/mp4"
        
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)
        body.append(fileData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        
        // Create request
        var request = URLRequest(url: uploadURL)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue("\(body.count)", forHTTPHeaderField: "Content-Length")
        request.timeoutInterval = 300 // 5 minutes for large files
        
        // Use URLSession with delegate for progress tracking
        let (data, response) = try await uploadWithProgress(
            request: request,
            body: body,
            totalSize: Int64(body.count),
            onProgress: onProgress
        )
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw TUSError.serverError("Invalid response")
        }
        
        guard (200...299).contains(httpResponse.statusCode) else {
            let message = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw TUSError.uploadFailed(statusCode: httpResponse.statusCode, message: message)
        }
        
        // Report completion
        onProgress(TUSUploadProgress(bytesUploaded: fileSize, totalBytes: fileSize))
    }
    
    /// Upload with progress tracking using URLSession delegate
    private func uploadWithProgress(
        request: URLRequest,
        body: Data,
        totalSize: Int64,
        onProgress: @escaping (TUSUploadProgress) -> Void
    ) async throws -> (Data, URLResponse) {
        
        return try await withCheckedThrowingContinuation { continuation in
            let delegate = UploadProgressDelegate(
                totalSize: totalSize,
                onProgress: onProgress,
                onComplete: { data, response, error in
                    if let error = error {
                        continuation.resume(throwing: TUSError.networkError(error))
                    } else if let data = data, let response = response {
                        continuation.resume(returning: (data, response))
                    } else {
                        continuation.resume(throwing: TUSError.serverError("No response"))
                    }
                }
            )
            
            let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)
            let task = session.uploadTask(with: request, from: body)
            task.resume()
        }
    }
    
    // MARK: - TUS Protocol Upload
    
    /// Performs a TUS protocol resumable upload
    private func performTUSUpload(
        fileURL: URL,
        to uploadURL: URL,
        onProgress: @escaping (TUSUploadProgress) -> Void
    ) async throws {
        // Get file size
        let fileAttributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        guard let fileSize = fileAttributes[.size] as? Int64 else {
            throw TUSError.fileNotFound
        }
        
        // Get stored offset for resumable upload
        var offset = getStoredOffset(for: uploadURL)
        
        // Open file for reading
        guard let fileHandle = FileHandle(forReadingAtPath: fileURL.path) else {
            throw TUSError.fileNotFound
        }
        
        defer {
            try? fileHandle.close()
        }
        
        // Upload in chunks
        while offset < fileSize {
            if isCancelled {
                throw TUSError.cancelled
            }
            
            // Seek to current offset
            try fileHandle.seek(toOffset: UInt64(offset))
            
            // Read chunk
            let remainingBytes = fileSize - offset
            let bytesToRead = min(Int64(chunkSize), remainingBytes)
            let chunk = fileHandle.readData(ofLength: Int(bytesToRead))
            
            guard !chunk.isEmpty else {
                break
            }
            
            // Upload chunk
            let newOffset = try await uploadChunk(
                chunk,
                to: uploadURL,
                offset: offset,
                totalSize: fileSize
            )
            
            offset = newOffset
            
            // Store offset for resumability
            storeOffset(offset, for: uploadURL)
            
            // Report progress
            let progress = TUSUploadProgress(bytesUploaded: offset, totalBytes: fileSize)
            onProgress(progress)
        }
        
        // Clear stored offset on completion
        clearStoredOffset(for: uploadURL)
    }
    
    // MARK: - Cancel
    
    func cancel() {
        isCancelled = true
        currentTask?.cancel()
    }
    
    // MARK: - Private Methods
    
    private func uploadChunk(
        _ data: Data,
        to uploadURL: URL,
        offset: Int64,
        totalSize: Int64
    ) async throws -> Int64 {
        var request = URLRequest(url: uploadURL)
        request.httpMethod = "PATCH"
        request.setValue(tusVersion, forHTTPHeaderField: "Tus-Resumable")
        request.setValue("\(offset)", forHTTPHeaderField: "Upload-Offset")
        request.setValue("application/offset+octet-stream", forHTTPHeaderField: "Content-Type")
        request.setValue("\(data.count)", forHTTPHeaderField: "Content-Length")
        request.httpBody = data
        
        // Set timeout for large uploads
        request.timeoutInterval = 120
        
        do {
            let (responseData, response) = try await URLSession.shared.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                throw TUSError.serverError("Invalid response")
            }
            
            // TUS successful responses are 204 No Content
            guard (200...299).contains(httpResponse.statusCode) else {
                let message = String(data: responseData, encoding: .utf8) ?? "Unknown error"
                throw TUSError.uploadFailed(statusCode: httpResponse.statusCode, message: message)
            }
            
            // Get new offset from response header
            if let newOffsetStr = httpResponse.value(forHTTPHeaderField: "Upload-Offset"),
               let newOffset = Int64(newOffsetStr) {
                return newOffset
            }
            
            // If no offset header, assume chunk was fully uploaded
            return offset + Int64(data.count)
            
        } catch let error as TUSError {
            throw error
        } catch {
            throw TUSError.networkError(error)
        }
    }
    
    // MARK: - Offset Persistence (for resumable uploads)
    
    private func getStoredOffset(for url: URL) -> Int64 {
        let key = offsetKeyPrefix + url.absoluteString.hashValue.description
        return Int64(UserDefaults.standard.integer(forKey: key))
    }
    
    private func storeOffset(_ offset: Int64, for url: URL) {
        let key = offsetKeyPrefix + url.absoluteString.hashValue.description
        UserDefaults.standard.set(Int(offset), forKey: key)
    }
    
    private func clearStoredOffset(for url: URL) {
        let key = offsetKeyPrefix + url.absoluteString.hashValue.description
        UserDefaults.standard.removeObject(forKey: key)
    }
}

// MARK: - Upload Progress Delegate

private class UploadProgressDelegate: NSObject, URLSessionTaskDelegate, URLSessionDataDelegate {
    
    let totalSize: Int64
    let onProgress: (TUSUploadProgress) -> Void
    let onComplete: (Data?, URLResponse?, Error?) -> Void
    
    private var receivedData = Data()
    
    init(
        totalSize: Int64,
        onProgress: @escaping (TUSUploadProgress) -> Void,
        onComplete: @escaping (Data?, URLResponse?, Error?) -> Void
    ) {
        self.totalSize = totalSize
        self.onProgress = onProgress
        self.onComplete = onComplete
    }
    
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didSendBodyData bytesSent: Int64,
        totalBytesSent: Int64,
        totalBytesExpectedToSend: Int64
    ) {
        let progress = TUSUploadProgress(
            bytesUploaded: totalBytesSent,
            totalBytes: totalBytesExpectedToSend
        )
        DispatchQueue.main.async {
            self.onProgress(progress)
        }
    }
    
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        receivedData.append(data)
    }
    
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        onComplete(receivedData, task.response, error)
        session.invalidateAndCancel()
    }
}

