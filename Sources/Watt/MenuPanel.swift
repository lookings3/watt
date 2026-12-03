import AppKit
import QuartzCore
import SwiftUI

/// A borderless panel that can take keyboard focus for its switches and pickers.
private final class MenuWindow: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// Shows the panel like the macOS Wi-Fi and Bluetooth menus: no arrow, aligned to the icon's left edge,
/// with the system menu material. Everything is built on open and released on close.
final class MenuPanelController {
    static let cornerRadius: CGFloat = 16

    var onOpen: () -> Void = {}
    var onClose: () -> Void = {}
    var isShown: Bool { window != nil }
    /// True right after the panel closed, so the icon click that closed it doesn't reopen it.
    var justClosed: Bool { Date().timeIntervalSince(closedAt) < 0.3 }
    private var closedAt = Date.distantPast

    private var window: MenuWindow?
    private var host: NSHostingController<AnyView>?
    private var scrollView: NSScrollView?
    private weak var button: NSStatusBarButton?
    private var monitors: [Any] = []
    private var observers: [NSObjectProtocol] = []
    private var contentID: UUID?
    private var pendingSize: CGSize?
    private let detailsStateFile = Storage.directory.appendingPathComponent("panel-expanded")
    private lazy var showsDetails = (try? String(contentsOf: detailsStateFile, encoding: .utf8)) == "true"

    func show(model: Model, below button: NSStatusBarButton) {
        close()
        self.button = button
        let (id, host) = makeHost(model: model, selection: PanelHistorySelection(), showsDetails: showsDetails)
        contentID = id
        let size = host.view.fittingSize
        host.view.frame = NSRect(origin: .zero, size: size)
        let panelFrame = frame(for: size, below: button)
        let scroll = NSScrollView(frame: NSRect(origin: .zero, size: panelFrame.size))
        scroll.drawsBackground = false
        scroll.autoresizingMask = [.width, .height]
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.hasVerticalScroller = size.height > panelFrame.height
        scroll.documentView = host.view
        scrollToTop(scroll)

        let window = MenuWindow(contentRect: panelFrame,
                                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        if #available(macOS 26.0, *) {
            // The window shadow can trace a rectangle around the rounded glass.
            window.hasShadow = false
        } else {
            window.hasShadow = true
        }
        window.level = .popUpMenu
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        window.isReleasedWhenClosed = false
        window.contentView = background(for: scroll, size: panelFrame.size)
        window.setFrame(panelFrame, display: false)

        self.window = window
        self.host = host
        scrollView = scroll
        window.orderFrontRegardless()
        window.makeKey()
        if #unavailable(macOS 27.0) { DispatchQueue.main.async { button.highlight(true) } }
        watchForDismissal()
        onOpen()
    }

    private func makeHost(model: Model, selection: PanelHistorySelection, showsDetails: Bool)
        -> (UUID, NSHostingController<AnyView>) {
        let id = UUID()
        let root = PanelView(model: model, showsDetails: showsDetails, historySelection: selection) { [weak self, weak model] expanded in
            guard let self, let model, self.contentID == id else { return }
            self.replaceContents(model: model, selection: selection, showsDetails: expanded)
        }
        .onGeometryChange(for: CGSize.self, of: \.size) { [weak self] size in
            self?.scheduleResize(to: size, contentID: id)
        }
        return (id, NSHostingController(rootView: AnyView(root)))
    }

    private func replaceContents(model: Model, selection: PanelHistorySelection, showsDetails: Bool) {
        guard let window else { return }
        // Measure the destination while the current view is still the only one on screen.
        let (id, replacement) = makeHost(model: model, selection: selection, showsDetails: showsDetails)
        replacement.view.appearance = window.effectiveAppearance
        let size = replacement.view.fittingSize
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return }
        contentID = id
        pendingSize = nil
        resize(to: size, replacing: replacement)
        self.showsDetails = showsDetails
        try? FileManager.default.createDirectory(at: Storage.directory, withIntermediateDirectories: true)
        try? String(showsDetails).write(to: detailsStateFile, atomically: true, encoding: .utf8)
    }

    func close() {
        guard let window else { return }
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        observers = []
        contentID = nil
        pendingSize = nil
        window.orderOut(nil)
        self.window = nil
        host = nil
        scrollView = nil
        if #unavailable(macOS 27.0) { button?.highlight(false) }
        closedAt = Date()
        onClose()
    }

    /// Use the system glass for the panel surface, with the standard menu material on older macOS.
    private func background(for content: NSView, size: CGSize) -> NSView {
        let bounds = NSRect(origin: .zero, size: size)
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView(frame: bounds)
            glass.style = .regular
            glass.cornerRadius = Self.cornerRadius
            glass.contentView = content
            return glass
        }

        let effect = NSVisualEffectView(frame: bounds)
        effect.material = .menu
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.maskImage = roundedMask(radius: Self.cornerRadius)
        effect.addSubview(content)
        return effect
    }

    private func roundedMask(radius: CGFloat) -> NSImage {
        let side = radius * 2 + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }

    /// Just below the menu bar, with its left edge on the icon's left edge, kept on screen.
    private func frame(for size: CGSize, below button: NSStatusBarButton) -> NSRect {
        guard let buttonWindow = button.window else { return NSRect(origin: .zero, size: size) }
        let anchor = buttonWindow.frame
        let top = anchor.minY - 1
        guard let visible = (buttonWindow.screen ?? NSScreen.main)?.visibleFrame else {
            return NSRect(x: anchor.minX, y: top - size.height, width: size.width, height: size.height)
        }
        let x = min(max(anchor.minX, visible.minX + 8), visible.maxX - size.width - 8)
        let height = min(size.height, max(1, top - visible.minY - 8))
        return NSRect(x: x, y: top - height, width: size.width, height: height)
    }

    /// Multiple SwiftUI layout passes in the same turn only need the final size.
    private func scheduleResize(to size: CGSize, contentID: UUID) {
        guard self.contentID == contentID else { return }
        let alreadyScheduled = pendingSize != nil
        pendingSize = size
        guard !alreadyScheduled else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.contentID == contentID, let size = self.pendingSize else { return }
            self.pendingSize = nil
            self.resize(to: size)
        }
    }

    /// Keeps the top edge tied to the menu bar and scrolls only when the content is taller than the screen.
    private func resize(to size: CGSize, replacing replacement: NSHostingController<AnyView>? = nil) {
        guard let window, let button, let host, let scrollView,
              size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return }
        let contentView = (replacement ?? host).view
        let panelFrame = frame(for: size, below: button)
        let frameChanged = panelFrame != window.frame
        guard replacement != nil || size != contentView.frame.size || frameChanged else { return }
        let wasScrolling = scrollView.hasVerticalScroller
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        NSAnimationContext.runAnimationGroup { context in
            // Size the window and glass before attaching the prepared view, then redraw together.
            context.duration = 0
            context.allowsImplicitAnimation = false
            if contentView.frame.size != size { contentView.setFrameSize(size) }
            scrollView.hasVerticalScroller = size.height > panelFrame.height
            if frameChanged { window.setFrame(panelFrame, display: false, animate: false) }
            window.contentView?.layoutSubtreeIfNeeded()
            if let replacement {
                self.host = replacement
                scrollView.documentView = contentView
                contentView.appearance = nil
                window.contentView?.layoutSubtreeIfNeeded()
            }
            if replacement != nil || !wasScrolling || !scrollView.hasVerticalScroller {
                scrollToTop(scrollView)
            }
            if frameChanged && window.hasShadow { window.invalidateShadow() }
            window.displayIfNeeded()
        }
        CATransaction.commit()
    }

    private func scrollToTop(_ scroll: NSScrollView) {
        guard let content = scroll.documentView else { return }
        let clip = scroll.contentView
        let top = content.isFlipped ? content.frame.minY : max(content.frame.minY, content.frame.maxY - clip.bounds.height)
        clip.scroll(to: NSPoint(x: content.frame.minX, y: top))
        scroll.reflectScrolledClipView(clip)
    }

    /// Closes on a click elsewhere, the Escape key, or a Space change, like a menu.
    private func watchForDismissal() {
        if let global = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown], handler: { [weak self] _ in
            // On macOS 27 the menu bar hosts the icon in another process, so clicks on it arrive here too.
            // The system doesn't end the session on a second click, so a click on the icon closes the panel as well.
            if #unavailable(macOS 27.0), let iconFrame = self?.button?.window?.frame, iconFrame.contains(NSEvent.mouseLocation) { return }
            self?.close()
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: [.keyDown], handler: { [weak self] event in
            guard event.keyCode == 53 else { return event } // Escape
            self?.close()
            return nil
        }) { monitors.append(local) }
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.close() })
    }
}

