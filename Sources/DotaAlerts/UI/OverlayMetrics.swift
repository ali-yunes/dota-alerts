import AppKit

/// Single source of truth for overlay banner sizing, spacing, and animation.
/// Used by both the SwiftUI banner view (for its own frame) and the AppKit
/// window manager (for panel size and stacking math).
enum OverlayMetrics {
    static let bannerWidth: CGFloat = 360
    static let bannerHeight: CGFloat = 70
    static let bannerSize = NSSize(width: bannerWidth, height: bannerHeight)
    static let bannerSpacing: CGFloat = 6
    static let edgeMargin: CGFloat = 12

    static let fadeInDuration: TimeInterval = 0.20
    static let fadeOutDuration: TimeInterval = 0.25
    static let defaultDisplayDuration: TimeInterval = 5.0

    static let maxConcurrentBanners = 4
}
