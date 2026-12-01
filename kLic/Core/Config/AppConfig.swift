//
//  AppConfig.swift
//  kLic
//
//  App configuration and constants
//

import Foundation

enum AppConfig {
    // MARK: - API Configuration
    
    enum API {
        /// Base URL for the API
        static let baseURL = "https://api.k-lic.com"
        
        /// API version prefix
        static let version = "/api/v1"
        
        /// Request timeout in seconds
        static let timeout: TimeInterval = 30
        
        /// Resource timeout in seconds
        static let resourceTimeout: TimeInterval = 60
    }
    
    // MARK: - Google OAuth Configuration
    
    enum Google {
        /// Google OAuth Client ID for iOS
        static let clientID = "969790718987-8ptha2eqr2v6cjrnvss8286134ut3g9p.apps.googleusercontent.com"
        
        /// URL scheme for Google Sign-In callback (reversed client ID)
        static let urlScheme = "com.googleusercontent.apps.969790718987-8ptha2eqr2v6cjrnvss8286134ut3g9p"
    }
    
    // MARK: - Video Configuration
    
    enum Video {
        /// Number of players in the pool
        static let playerPoolSize = 3
        
        /// Forward buffer duration for HLS
        static let forwardBufferDuration: Double = 5
        
        /// Preload buffer duration for upcoming videos
        static let preloadBufferDuration: Double = 3
        
        /// Number of videos to preload ahead
        static let preloadCount = 2
    }
    
    // MARK: - Cache Configuration
    
    enum Cache {
        /// Maximum number of images in memory cache
        static let imageCountLimit = 100
        
        /// Maximum memory for image cache (50 MB)
        static let imageSizeLimit = 50 * 1024 * 1024
        
        /// JPEG compression quality for disk cache
        static let jpegQuality: CGFloat = 0.8
    }
    
    // MARK: - Feed Configuration
    
    enum Feed {
        /// Default page size for pagination
        static let defaultPageSize = 10
        
        /// Threshold for loading more items
        static let loadMoreThreshold = 2
        
        /// Minimum watch time (ms) to count as a view
        static let minimumWatchTime = 2000
    }
    
    // MARK: - Keychain Configuration
    
    enum Keychain {
        /// Service identifier for keychain
        static let service = "com.klic.app"
        
        /// Access token key
        static let accessTokenKey = "accessToken"
        
        /// Refresh token key
        static let refreshTokenKey = "refreshToken"
    }
    
    // MARK: - Feature Flags
    
    enum Features {
        /// Enable Apple Sign-In (requires paid Apple Developer membership - $99/year)
        static let appleSignInEnabled = false
        
        /// Enable Google Sign-In
        static let googleSignInEnabled = true
        
        /// Enable analytics tracking
        static let analyticsEnabled = true
        
        /// Enable video preloading
        static let videoPreloadEnabled = true
        
        /// Enable image caching
        static let imageCacheEnabled = true
        
        /// Enable debug logging
        #if DEBUG
        static let debugLoggingEnabled = true
        #else
        static let debugLoggingEnabled = false
        #endif
    }
}

// MARK: - Debug Logging

func debugLog(_ message: String, file: String = #file, function: String = #function, line: Int = #line) {
    #if DEBUG
    if AppConfig.Features.debugLoggingEnabled {
        let filename = (file as NSString).lastPathComponent
        print("📱 [\(filename):\(line)] \(function) - \(message)")
    }
    #endif
}
