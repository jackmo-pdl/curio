import AppKit
import SwiftUI

// MARK: - Apple Notes Fluid Two-Finger Trackpad Swipe Row (`CurioTrackpadSwipeRow`)

@MainActor
final class CurioTrackpadSwipeManager {
    static let shared = CurioTrackpadSwipeManager()

    @MainActor
    final class RegisteredRow {
        let id: UUID
        let token: UUID
        weak var probeView: NSView?
        var isSwipeAllowed: () -> Bool
        var getOffset: () -> CGFloat
        var setOffsetImmediate: (CGFloat) -> Void
        var commitRelease: (_ finalOffset: CGFloat, _ velocityX: CGFloat) -> Void
        var closeAnimated: () -> Void

        init(
            id: UUID,
            token: UUID = UUID(),
            probeView: NSView?,
            isSwipeAllowed: @escaping () -> Bool = { true },
            getOffset: @escaping () -> CGFloat,
            setOffsetImmediate: @escaping (CGFloat) -> Void,
            commitRelease: @escaping (_ finalOffset: CGFloat, _ velocityX: CGFloat) -> Void,
            closeAnimated: @escaping () -> Void
        ) {
            self.id = id
            self.token = token
            self.probeView = probeView
            self.isSwipeAllowed = isSwipeAllowed
            self.getOffset = getOffset
            self.setOffsetImmediate = setOffsetImmediate
            self.commitRelease = commitRelease
            self.closeAnimated = closeAnimated
        }

        func containsWindowPoint(_ pt: NSPoint, in window: NSWindow) -> Bool {
            guard window.attachedSheet == nil, window.sheetParent == nil else { return false }
            guard isSwipeAllowed() else { return false }
            guard let v = probeView,
                  v.window === window,
                  v.superview != nil,
                  !v.isHiddenOrHasHiddenAncestor else { return false }
            var ancestor: NSView? = v
            while let current = ancestor {
                if current.alphaValue <= 0.05 { return false }
                if let layer = current.layer, layer.opacity <= 0.05 { return false }
                ancestor = current.superview
            }
            let clipped = v.bounds.intersection(v.visibleRect)
            guard !clipped.isNull, clipped.width > 2, clipped.height > 2 else { return false }
            let rectInWindow = v.convert(clipped, to: nil)
            return rectInWindow.contains(pt)
        }
    }

    private enum GestureAxis {
        case undecided
        case horizontal
        case vertical
    }

    private let enableSystemEventMonitor: Bool
    private var rows: [UUID: RegisteredRow] = [:]
    private var disabledWindowNumbers: Set<Int> = []
    private var eventMonitor: Any?
    private(set) var activeRowID: UUID?
    private(set) var openRowID: UUID?
    private var closingRowIDs: Set<UUID> = []
    private var axis: GestureAxis = .undecided
    private var accumDX: CGFloat = 0
    private var accumDY: CGFloat = 0
    private var rawTranslationX: CGFloat = 0
    private var velocitySamples: [(time: TimeInterval, dx: CGFloat)] = []
    private var armedFullLeftDelete: Bool = false
    private var armedFullRightPin: Bool = false
    private var suppressMomentumFromHorizontalSwipe: Bool = false

    static let leftRevealSnap: CGFloat = -122
    static let leftFullDeleteThreshold: CGFloat = -224
    static let rightRevealSnap: CGFloat = 82
    static let rightFullPinThreshold: CGFloat = 162
    static let horizontalLockMinDistance: CGFloat = 14.0
    static let horizontalLockRatio: CGFloat = 1.9
    static let trackpadDeltaGain: CGFloat = 0.68

    init(enableSystemEventMonitor: Bool = true) {
        self.enableSystemEventMonitor = enableSystemEventMonitor
    }

    var registeredRowCount: Int {
        rows.count
    }

    func isWindowSwipeAllowed(_ window: NSWindow) -> Bool {
        window.attachedSheet == nil
            && window.sheetParent == nil
            && !disabledWindowNumbers.contains(window.windowNumber)
    }

    func setWindowSwipeAllowed(_ allowed: Bool, for window: NSWindow?) {
        guard let window else { return }
        let num = window.windowNumber
        if allowed {
            if num > 0 {
                disabledWindowNumbers.remove(num)
            }
        } else {
            if num > 0 {
                disabledWindowNumbers.insert(num)
            }
            if let activeID = activeRowID, rows[activeID]?.probeView?.window === window {
                suppressMomentumFromHorizontalSwipe = false
                resetGesture(cancelStrandedRow: true)
            }
            if let openID = openRowID, rows[openID]?.probeView?.window === window {
                closeOpenRow()
            }
        }
    }

    func clearWindowGate(windowNumber: Int) {
        if windowNumber > 0 {
            disabledWindowNumbers.remove(windowNumber)
        }
    }

    func cancelAndCloseAllRows() {
        suppressMomentumFromHorizontalSwipe = false
        resetGesture(cancelStrandedRow: true)
        closeOpenRow()
    }

    func register(_ row: RegisteredRow) {
        rows[row.id] = row
        ensureMonitorInstalled()
    }

    func unregister(id: UUID, token: UUID? = nil) {
        if let token, let existing = rows[id], existing.token != token {
            return
        }
        rows.removeValue(forKey: id)
        if activeRowID == id { resetGesture(cancelStrandedRow: false) }
        if openRowID == id { openRowID = nil }
        if rows.isEmpty {
            suppressMomentumFromHorizontalSwipe = false
            if let monitor = eventMonitor {
                NSEvent.removeMonitor(monitor)
                eventMonitor = nil
            }
        }
    }

    func markRowOpened(_ id: UUID?) {
        guard let id else {
            if closingRowIDs.isEmpty {
                closeOpenRow(except: nil)
            }
            return
        }
        let previousOpenID = openRowID
        openRowID = id
        if let prev = previousOpenID, prev != id {
            invokeCloseAnimatedIfNeeded(for: prev)
        }
    }

    func markRowClosed(_ id: UUID) {
        if openRowID == id {
            openRowID = nil
        }
    }

    func closeOpenRow(except keepID: UUID? = nil) {
        guard let prev = openRowID, prev != keepID else { return }
        openRowID = nil
        invokeCloseAnimatedIfNeeded(for: prev)
    }

    private func invokeCloseAnimatedIfNeeded(for id: UUID) {
        guard !closingRowIDs.contains(id) else { return }
        closingRowIDs.insert(id)
        defer { closingRowIDs.remove(id) }
        rows[id]?.closeAnimated()
    }

    private func ensureMonitorInstalled() {
        guard enableSystemEventMonitor, eventMonitor == nil else { return }
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self else { return event }
            return self.handleEvent(event)
        }
    }

    private static func rubberband(_ overshoot: CGFloat, dimension: CGFloat, constant: CGFloat = 0.55) -> CGFloat {
        (overshoot * dimension * constant) / (dimension + constant * abs(overshoot))
    }

    private func mapRawToDisplayOffset(_ raw: CGFloat) -> CGFloat {
        if raw < Self.leftRevealSnap {
            let extra = abs(raw - Self.leftRevealSnap)
            return Self.leftRevealSnap - Self.rubberband(extra, dimension: 260, constant: 0.48)
        } else if raw > Self.rightRevealSnap {
            let extra = raw - Self.rightRevealSnap
            return Self.rightRevealSnap + Self.rubberband(extra, dimension: 200, constant: 0.46)
        }
        return raw
    }

    @discardableResult
    func handleMouseDown(at locationInWindow: NSPoint, in window: NSWindow) -> Bool {
        if activeRowID != nil {
            resetGesture(cancelStrandedRow: true)
        }
        if let openID = openRowID, let openRow = rows[openID] {
            if !openRow.containsWindowPoint(locationInWindow, in: window) {
                closeOpenRow()
                return true
            }
        }
        return false
    }

    func handleEvent(_ event: NSEvent) -> NSEvent? {
        guard let window = event.window else { return event }

        guard isWindowSwipeAllowed(window) else {
            if activeRowID != nil || openRowID != nil {
                cancelAndCloseAllRows()
            }
            suppressMomentumFromHorizontalSwipe = false
            return event
        }

        if event.type == .leftMouseDown || event.type == .rightMouseDown {
            handleMouseDown(at: event.locationInWindow, in: window)
            return event
        }

        guard event.type == .scrollWheel, event.hasPreciseScrollingDeltas else {
            return event
        }

        // Consume post-release momentum belonging to a completed horizontal row swipe;
        // pass through momentum when no horizontal swipe was active.
        if activeRowID == nil && event.phase == [] && event.momentumPhase != [] {
            if suppressMomentumFromHorizontalSwipe {
                if event.momentumPhase == .ended || event.momentumPhase == .cancelled {
                    suppressMomentumFromHorizontalSwipe = false
                }
                return nil
            }
            return event
        }

        if event.phase == .began || event.phase == .mayBegin {
            suppressMomentumFromHorizontalSwipe = false
            resetGesture(cancelStrandedRow: true)
        }

        if axis == .vertical {
            if event.phase == .ended || event.phase == .cancelled {
                resetGesture(cancelStrandedRow: false)
            }
            return event
        }

        if axis == .undecided {
            guard event.phase == .began || event.phase == .changed else {
                return event
            }
            guard let hovered = rows.values.first(where: { $0.containsWindowPoint(event.locationInWindow, in: window) }) else {
                return event
            }

            accumDX += event.scrollingDeltaX
            accumDY += event.scrollingDeltaY

            if abs(accumDY) >= 4.0 && abs(accumDY) >= abs(accumDX) * 0.85 {
                axis = .vertical
                closeOpenRow()
                return event
            }

            if abs(accumDX) >= Self.horizontalLockMinDistance && abs(accumDX) > abs(accumDY) * Self.horizontalLockRatio {
                axis = .horizontal
                activeRowID = hovered.id
                closeOpenRow(except: hovered.id)
                rawTranslationX = hovered.getOffset()
                armedFullLeftDelete = false
                armedFullRightPin = false
                velocitySamples.removeAll(keepingCapacity: true)
            } else {
                return event
            }
        }

        guard axis == .horizontal,
              let activeID = activeRowID,
              let row = rows[activeID],
              row.isSwipeAllowed() else {
            resetGesture(cancelStrandedRow: true)
            return event
        }

        if event.phase == .changed || event.phase == .began {
            let scaledDX = event.scrollingDeltaX * Self.trackpadDeltaGain
            rawTranslationX += scaledDX
            let displayX = mapRawToDisplayOffset(rawTranslationX)
            row.setOffsetImmediate(displayX)

            velocitySamples.append((event.timestamp, scaledDX))
            if velocitySamples.count > 6 {
                velocitySamples.removeFirst(velocitySamples.count - 6)
            }

            // Causal alignment haptics at full-swipe commit boundaries
            let nowFullLeft = displayX <= Self.leftFullDeleteThreshold
            if nowFullLeft != armedFullLeftDelete {
                armedFullLeftDelete = nowFullLeft
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            }
            let nowFullRight = displayX >= Self.rightFullPinThreshold
            if nowFullRight != armedFullRightPin {
                armedFullRightPin = nowFullRight
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            }
            return nil // Consume horizontal swipe so vertical ScrollView stays rock-solid!
        }

        if event.phase == .ended || event.phase == .cancelled {
            let velX = computeVelocityPtsPerSecond()
            let finalX = row.getOffset()
            suppressMomentumFromHorizontalSwipe = true
            resetGesture(cancelStrandedRow: false)
            row.commitRelease(finalX, velX)
            return nil
        }

        if event.momentumPhase != [] {
            return nil
        }

        return event
    }

    private func computeVelocityPtsPerSecond() -> CGFloat {
        guard velocitySamples.count >= 2,
              let first = velocitySamples.first,
              let last = velocitySamples.last else {
            return (velocitySamples.last?.dx ?? 0) * 60.0
        }
        let dt = max(0.008, last.time - first.time)
        let totalDX = velocitySamples.dropFirst().reduce(CGFloat(0)) { $0 + $1.dx }
        return totalDX / CGFloat(dt)
    }

    private func resetGesture(cancelStrandedRow: Bool = true) {
        let strandedID = cancelStrandedRow ? activeRowID : nil
        activeRowID = nil
        axis = .undecided
        accumDX = 0
        accumDY = 0
        rawTranslationX = 0
        armedFullLeftDelete = false
        armedFullRightPin = false
        velocitySamples.removeAll(keepingCapacity: true)

        if let strandedID,
           strandedID != openRowID,
           let row = rows[strandedID],
           abs(row.getOffset()) > 0.5 {
            invokeCloseAnimatedIfNeeded(for: strandedID)
        }
    }
}

public struct CurioSwipeWindowModeGate: NSViewRepresentable {
    public let isListSwipeAllowed: Bool

    public init(isListSwipeAllowed: Bool) {
        self.isListSwipeAllowed = isListSwipeAllowed
    }

    public final class GateNSView: NSView {
        var isListSwipeAllowed: Bool = true
        var trackedWindowNumber: Int = 0

        public override func hitTest(_ point: NSPoint) -> NSView? { nil }

        public override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            syncWindowGate()
        }

        @MainActor
        func syncWindowGate() {
            let newWindowNumber = window?.windowNumber ?? 0
            if trackedWindowNumber > 0 && trackedWindowNumber != newWindowNumber {
                CurioTrackpadSwipeManager.shared.clearWindowGate(windowNumber: trackedWindowNumber)
            }
            trackedWindowNumber = newWindowNumber
            if let window {
                CurioTrackpadSwipeManager.shared.setWindowSwipeAllowed(isListSwipeAllowed, for: window)
            }
        }

        deinit {
            let oldNum = trackedWindowNumber
            if oldNum > 0 {
                Task { @MainActor in
                    CurioTrackpadSwipeManager.shared.clearWindowGate(windowNumber: oldNum)
                }
            }
        }
    }

    public func makeNSView(context: Context) -> GateNSView {
        let v = GateNSView(frame: .zero)
        v.isListSwipeAllowed = isListSwipeAllowed
        return v
    }

    public func updateNSView(_ nsView: GateNSView, context: Context) {
        nsView.isListSwipeAllowed = isListSwipeAllowed
        nsView.syncWindowGate()
    }

    public static func dismantleNSView(_ nsView: GateNSView, coordinator: ()) {
        let oldNum = nsView.trackedWindowNumber
        nsView.trackedWindowNumber = 0
        if oldNum > 0 {
            CurioTrackpadSwipeManager.shared.clearWindowGate(windowNumber: oldNum)
        }
    }
}

struct CurioSwipeRowProbe: NSViewRepresentable {
    let rowID: UUID
    let isEnabled: Bool
    let getOffset: () -> CGFloat
    let setOffsetImmediate: (CGFloat) -> Void
    let commitRelease: (CGFloat, CGFloat) -> Void
    let closeAnimated: () -> Void

    final class ProbeNSView: NSView {
        let token = UUID()
        var rowID: UUID?
        var isSwipeEnabled: Bool = false
        var registrationUpdater: ((ProbeNSView) -> Void)?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window == nil {
                if let id = rowID {
                    CurioTrackpadSwipeManager.shared.unregister(id: id, token: token)
                }
            } else if isSwipeEnabled {
                registrationUpdater?(self)
            }
        }

        override func viewDidMoveToSuperview() {
            super.viewDidMoveToSuperview()
            if superview == nil, let id = rowID {
                CurioTrackpadSwipeManager.shared.unregister(id: id, token: token)
            }
        }

        deinit {
            if let id = rowID {
                let viewToken = token
                Task { @MainActor in
                    CurioTrackpadSwipeManager.shared.unregister(id: id, token: viewToken)
                }
            }
        }
    }

    func makeNSView(context: Context) -> ProbeNSView {
        let v = ProbeNSView(frame: .zero)
        v.rowID = rowID
        v.isSwipeEnabled = isEnabled
        return v
    }

    func updateNSView(_ nsView: ProbeNSView, context: Context) {
        if let previousID = nsView.rowID, previousID != rowID {
            CurioTrackpadSwipeManager.shared.unregister(id: previousID, token: nsView.token)
        }
        nsView.rowID = rowID
        nsView.isSwipeEnabled = isEnabled
        let currentRowID = rowID
        let currentGetOffset = getOffset
        let currentSetOffset = setOffsetImmediate
        let currentCommit = commitRelease
        let currentClose = closeAnimated
        nsView.registrationUpdater = { view in
            guard view.isSwipeEnabled, view.window != nil, view.superview != nil else {
                CurioTrackpadSwipeManager.shared.unregister(id: currentRowID, token: view.token)
                return
            }
            let entry = CurioTrackpadSwipeManager.RegisteredRow(
                id: currentRowID,
                token: view.token,
                probeView: view,
                isSwipeAllowed: { [weak view] in view?.isSwipeEnabled == true },
                getOffset: currentGetOffset,
                setOffsetImmediate: currentSetOffset,
                commitRelease: currentCommit,
                closeAnimated: currentClose
            )
            CurioTrackpadSwipeManager.shared.register(entry)
        }
        if isEnabled && nsView.window != nil && nsView.superview != nil {
            nsView.registrationUpdater?(nsView)
        } else if !isEnabled {
            CurioTrackpadSwipeManager.shared.unregister(id: rowID, token: nsView.token)
        }
    }

    static func dismantleNSView(_ nsView: ProbeNSView, coordinator: ()) {
        nsView.isSwipeEnabled = false
        nsView.registrationUpdater = nil
        if let id = nsView.rowID {
            CurioTrackpadSwipeManager.shared.unregister(id: id, token: nsView.token)
            nsView.rowID = nil
        }
    }
}

/// Apple Notes–style fluid two-finger trackpad swipe wrapper for Document rows (List view only):
/// - **Swipe Left**: slides row left to reveal a **blue circular `[Share]` button (`#007AFF`)** + **expanding red pill `[Delete]` button (`#FF3B30`)** (`v4_03.png`).
/// - **Swipe Right**: slides row right to reveal a **warm orange pill `[Pin / Unpin]` button (`#FF9500`)** (`v4_06.png`).
public struct CurioTrackpadSwipeRow<Content: View>: View {
    public let rowID: UUID
    public let isPinned: Bool
    public var isEnabled: Bool
    public let onTogglePin: () -> Void
    public let onShare: (NSView?) -> Void
    public let onDelete: () -> Void
    private let content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var offsetX: CGFloat = 0
    @State private var shareAnchorBox = CurioShareAnchorBox()

    public init(
        rowID: UUID,
        isPinned: Bool,
        isEnabled: Bool = true,
        onTogglePin: @escaping () -> Void,
        onShare: @escaping (NSView?) -> Void,
        onDelete: @escaping () -> Void,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.rowID = rowID
        self.isPinned = isPinned
        self.isEnabled = isEnabled
        self.onTogglePin = onTogglePin
        self.onShare = onShare
        self.onDelete = onDelete
        self.content = content
    }

    private var snapSpring: Animation {
        reduceMotion
            ? .easeOut(duration: 0.15)
            : .spring(response: 0.32, dampingFraction: 0.82, blendDuration: 0.10)
    }

    public var body: some View {
        ZStack {
            // 1. Swipe Right Reveal: Warm Orange Pin / Unpin Pill (`#FF9500`, `v4_06.png`)
            if offsetX > 1.5 {
                HStack(spacing: 0) {
                    let revealW = max(44, offsetX - 8)
                    let progress = min(1.0, max(0.0, offsetX / 68.0))
                    Button {
                        guard isEnabled else {
                            closeRow()
                            return
                        }
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        onTogglePin()
                        closeRow()
                    } label: {
                        ZStack {
                            Capsule(style: .continuous)
                                .fill(Color(hex: "#FF9500"))
                            Image(systemName: isPinned ? "pin.slash.fill" : "pin.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                                .curioPinSymbolEffects(isPinned: isPinned)
                                .scaleEffect(0.75 + 0.25 * progress)
                        }
                        .frame(width: revealW, height: 36)
                        .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isPinned ? "Unpin Document" : "Pin Document")
                    .opacity(Double(min(1.0, offsetX / 24.0)))

                    Spacer(minLength: 0)
                }
                .padding(.leading, 2)
            }

            // 2. Swipe Left Reveal: Blue Share Circle (`#007AFF`) + Expanding Red Delete Pill (`#FF3B30`, `v4_03.png`)
            if offsetX < -1.5 {
                let pullLeft = abs(offsetX)
                let deepDeleteArmed = offsetX <= CurioTrackpadSwipeManager.leftFullDeleteThreshold
                let shareWidth: CGFloat = deepDeleteArmed ? 0 : 36
                let gapSpacing: CGFloat = deepDeleteArmed ? 0 : 8
                let redWidth = max(42, pullLeft - shareWidth - gapSpacing - 10)

                HStack(spacing: gapSpacing) {
                    Spacer(minLength: 0)

                    if !deepDeleteArmed {
                        Button {
                            guard isEnabled else {
                                closeRow()
                                return
                            }
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            let anchor = shareAnchorBox.view
                            onShare(anchor)
                            closeRow()
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(Color(hex: "#007AFF"))
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .offset(y: -0.5)
                            }
                            .frame(width: 36, height: 36)
                            .background(CurioShareAnchorView(box: shareAnchorBox))
                            .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help("Share Document")
                        .accessibilityLabel("Share Document")
                        .transition(.scale.combined(with: .opacity))
                    }

                    Button {
                        guard isEnabled else {
                            closeRow()
                            return
                        }
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        closeRow()
                        onDelete()
                    } label: {
                        ZStack {
                            Capsule(style: .continuous)
                                .fill(Color(hex: "#FF3B30"))
                            Image(systemName: "trash.fill")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        .frame(width: redWidth, height: 36)
                        .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help("Delete Document")
                    .accessibilityLabel("Delete Document")
                }
                .padding(.trailing, 2)
                .opacity(Double(min(1.0, pullLeft / 24.0)))
                .animation(.spring(response: 0.24, dampingFraction: 0.85), value: deepDeleteArmed)
            }

            // 3. Foreground Card Content (1:1 Direct Manipulation Transform)
            content()
                .offset(x: offsetX)
                .background(
                    CurioSwipeRowProbe(
                        rowID: rowID,
                        isEnabled: isEnabled,
                        getOffset: { offsetX },
                        setOffsetImmediate: { liveX in
                            var tx = Transaction()
                            tx.disablesAnimations = true
                            withTransaction(tx) {
                                offsetX = liveX
                            }
                        },
                        commitRelease: { finalX, velocityX in
                            handleRelease(finalOffset: finalX, velocityX: velocityX)
                        },
                        closeAnimated: {
                            closeRow(notifyManager: false)
                        }
                    )
                )
        }
        .onChange(of: isEnabled) { _, enabled in
            if !enabled && offsetX != 0 {
                closeRow()
            }
        }
    }

    private func closeRow(notifyManager: Bool = true) {
        withAnimation(snapSpring) {
            offsetX = 0
        }
        if notifyManager {
            CurioTrackpadSwipeManager.shared.markRowClosed(rowID)
        }
    }

    private func handleRelease(finalOffset: CGFloat, velocityX: CGFloat) {
        guard isEnabled else {
            closeRow()
            return
        }
        // Gentle momentum projection used only for reveal-snap vs close
        let projected = finalOffset + velocityX * 0.08

        if finalOffset <= CurioTrackpadSwipeManager.leftFullDeleteThreshold {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(snapSpring) {
                offsetX = -320
            }
            CurioTrackpadSwipeManager.shared.markRowClosed(rowID)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                offsetX = 0
                guard isEnabled else { return }
                onDelete()
            }
            return
        }

        if finalOffset <= -44 && projected <= -76 {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(snapSpring) {
                offsetX = CurioTrackpadSwipeManager.leftRevealSnap
            }
            CurioTrackpadSwipeManager.shared.markRowOpened(rowID)
            return
        }

        if finalOffset >= CurioTrackpadSwipeManager.rightFullPinThreshold {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            onTogglePin()
            closeRow()
            return
        }

        if finalOffset >= 36 && projected >= 62 {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(snapSpring) {
                offsetX = CurioTrackpadSwipeManager.rightRevealSnap
            }
            CurioTrackpadSwipeManager.shared.markRowOpened(rowID)
            return
        }

        closeRow()
    }
}
