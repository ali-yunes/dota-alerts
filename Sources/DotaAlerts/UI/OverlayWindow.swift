import AppKit
import SwiftUI

@MainActor
final class OverlayManager {
    private var active: [OverlayBannerWindow] = []
    private let preferences: Preferences

    init(preferences: Preferences) {
        self.preferences = preferences
    }

    func show(title: String, body: String,
              duration: TimeInterval = OverlayMetrics.defaultDisplayDuration) {
        if active.count >= OverlayMetrics.maxConcurrentBanners {
            active.first?.dismissImmediately()
        }

        let banner = OverlayBannerWindow(title: title, body: body)
        banner.onDismiss = { [weak self, weak banner] in
            guard let self, let banner else { return }
            self.active.removeAll { $0 === banner }
            self.layout()
        }
        active.append(banner)
        layout()
        banner.show(duration: duration)
    }

    private func layout() {
        guard let screen = pickScreen() else { return }
        let pos = preferences.overlayPosition
        let frame = screen.visibleFrame
        let margin = OverlayMetrics.edgeMargin
        let h = OverlayMetrics.bannerHeight
        let w = OverlayMetrics.bannerWidth
        let spacing = OverlayMetrics.bannerSpacing

        for (index, banner) in active.enumerated() {
            let x: CGFloat
            let y: CGFloat

            switch pos {
            case .topRight, .bottomRight:
                x = frame.maxX - margin - w
            case .topLeft, .bottomLeft:
                x = frame.minX + margin
            }

            switch pos {
            case .topRight, .topLeft:
                y = frame.maxY - margin - CGFloat(index + 1) * h - CGFloat(index) * spacing
            case .bottomRight, .bottomLeft:
                y = frame.minY + margin + CGFloat(index) * (h + spacing) + h
            }

            banner.setFrameTopLeftAdjusted(NSPoint(x: x, y: y))
        }
    }

    private func pickScreen() -> NSScreen? {
        switch preferences.overlayMonitor {
        case .focused:
            return NSScreen.main ?? NSScreen.screens.first
        case .primary:
            return NSScreen.screens.first
        case .named(let name):
            return NSScreen.screens.first(where: { $0.localizedName == name })
                ?? NSScreen.main ?? NSScreen.screens.first
        }
    }
}

@MainActor
final class OverlayBannerWindow {
    private let panel: NSPanel
    private var dismissWorkItem: DispatchWorkItem?
    var onDismiss: (() -> Void)?

    init(title: String, body: String) {
        let frame = NSRect(origin: .zero, size: OverlayMetrics.bannerSize)
        let panel = NSPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle,
        ]
        panel.ignoresMouseEvents = true
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.worksWhenModal = true

        panel.contentViewController = NSHostingController(
            rootView: OverlayBannerView(title: title, message: body)
        )

        self.panel = panel
    }

    func setFrameTopLeftAdjusted(_ topLeft: NSPoint) {
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: topLeft.x, y: topLeft.y - size.height))
    }

    func show(duration: TimeInterval) {
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = OverlayMetrics.fadeInDuration
            panel.animator().alphaValue = 1
        }
        scheduleDismiss(after: duration)
    }

    func dismissImmediately() {
        dismissWorkItem?.cancel()
        finishDismiss()
    }

    private func scheduleDismiss(after seconds: TimeInterval) {
        dismissWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.finishDismiss()
        }
        dismissWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func finishDismiss() {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = OverlayMetrics.fadeOutDuration
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            self?.panel.orderOut(nil)
            self?.onDismiss?()
        })
    }
}
