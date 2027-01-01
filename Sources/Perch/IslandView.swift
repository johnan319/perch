import AppKit
import SwiftUI

// MARK: - Root

struct IslandView: View {
    @ObservedObject var model: AppModel
    @State private var shadowVisible = false
    @State private var shadowWork: DispatchWorkItem?

    var body: some View {
        let layout = model.layout()
        ZStack(alignment: .top) {
            IslandShape(topRadius: layout.topRadius, bottomRadius: layout.bottomRadius)
                .fill(Color.black)
                .frame(width: layout.width, height: layout.height)
                .overlay {
                    // Keep the top edge clear: the expanded island sits against the screen edge,
                    // so a bright top stroke reads as a stray white line across the menu bar.
                    IslandShape(topRadius: layout.topRadius, bottomRadius: layout.bottomRadius)
                        .stroke(LinearGradient(colors: [Color.white.opacity(0), Color.white.opacity(0.06), Color.white.opacity(0.14)],
                                               startPoint: .top, endPoint: .bottom), lineWidth: 1)
                        .opacity(model.presentation == .expanded ? 1 : 0)
                        .allowsHitTesting(false)
                }
                .shadow(color: .black.opacity(shadowVisible ? 0.45 : 0),
                        radius: shadowVisible ? 28 : 0,
                        x: 0, y: shadowVisible ? 12 : 0)
                .allowsHitTesting(false)

            ZStack(alignment: .top) {
                // Keep both content layers mounted and switch only their opacity. SwiftUI
                // transitions render a snapshot outside the animated mask, which made text
                // ghost outside the shrinking/growing silhouette.
                CompactContent(model: model)
                    .frame(width: model.layout(for: .compact).width,
                           height: model.layout(for: .compact).height, alignment: .top)
                    .opacity(model.presentation == .compact ? 1 : 0)
                    .allowsHitTesting(model.presentation == .compact)
                    .accessibilityHidden(model.presentation != .compact)

                ExpandedContent(model: model)
                    .opacity(model.presentation == .expanded ? 1 : 0)
                    .allowsHitTesting(model.presentation == .expanded)
                    .accessibilityHidden(model.presentation != .expanded)
            }
            .mask(alignment: .top) {
                IslandShape(topRadius: layout.topRadius, bottomRadius: layout.bottomRadius)
                    .frame(width: layout.width, height: layout.height)
            }
        }
        .frame(width: model.windowWidth, height: model.windowHeight, alignment: .top)
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
        .onChange(of: model.presentation) { _, newValue in
            shadowWork?.cancel()
            if newValue == .expanded {
                let work = DispatchWorkItem {
                    withAnimation(.easeOut(duration: 0.26)) { shadowVisible = true }
                }
                shadowWork = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.34, execute: work)
            } else {
                withAnimation(.easeOut(duration: 0.10)) { shadowVisible = false }
            }
        }
    }

}

// MARK: - Compact

struct CompactContent: View {
    @ObservedObject var model: AppModel

    var body: some View {
        // The compact silhouette tapers inward by 10 pt at mid-height. Use fixed values rather
        // than the animatable layout so the departing compact view keeps its real geometry
        // during the expand transition: 12 pt visible gutter + 10 pt taper = 22 pt.
        let horizontalInset: CGFloat = 22
        let compactWidth = model.metrics.notchWidth + model.metrics.compactSide * 2
        let side = max(0, (compactWidth - model.metrics.notchWidth - horizontalInset * 2) / 2)
        let timerActive = model.timer.phase != .idle
        let hasMusic = model.nowPlaying != nil
        let musicPlaying = model.nowPlaying?.isPlaying ?? false
        HStack(spacing: 0) {
            HStack(spacing: 5) {
                if musicPlaying && !timerActive {
                    // MacNotch-style live activity: a tiny album square replaces the ring while music is playing.
                    CompactArtwork(data: model.nowPlaying?.artworkData)
                    Text("\(model.doneCount)/\(model.totalCount)")
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color.secondary)
                } else {
                    ProgressRing(fraction: model.progressFraction, size: 14, lineWidth: 2.2)
                    Text("\(model.doneCount)/\(model.totalCount)")
                        .font(.system(size: 13, weight: .semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(Color.primary)
                }
            }
            .frame(width: side, alignment: .leading)

            Spacer(minLength: 0).frame(width: model.metrics.notchWidth)

            HStack(spacing: 4) {
                if timerActive {
                    if hasMusic {
                        EqualizerBars(isPlaying: musicPlaying, barWidth: 2, height: 10)
                            .foregroundStyle(Palette.accent)
                    }
                    Text(model.timer.displayString)
                        .font(.system(size: 13, weight: .semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: true))
                        .foregroundStyle(Palette.accent)
                } else if hasMusic {
                    EqualizerBars(isPlaying: musicPlaying, barWidth: 2.4, height: 14)
                        .foregroundStyle(Palette.accent)
                }
            }
            .frame(width: side, alignment: .trailing)
        }
        .padding(.horizontal, horizontalInset)
        .frame(height: model.metrics.notchHeight, alignment: .center)
    }
}

struct CompactArtwork: View {
    let data: Data?
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.white.opacity(0.10))
                    Image(systemName: "music.note")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(Color.secondary)
                }
            }
        }
        .frame(width: 18, height: 18)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).stroke(Color.white.opacity(0.15), lineWidth: 0.7))
        .onAppear { load(data) }
        .onChange(of: data) { _, newData in load(newData) }
    }

    private func load(_ newData: Data?) {
        image = newData.flatMap { NSImage(data: $0) }
    }
}

/// Calm four-bar equaliser, animated by Core Animation layers so playback stays on the
/// display's refresh clock and never depends on SwiftUI body updates or Now Playing polls.
struct EqualizerBars: View {
    var isPlaying: Bool
    var barWidth: CGFloat = 2.2
    var height: CGFloat = 14
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let barCount = 4
    private let gap: CGFloat = 2

    var body: some View {
        let width = CGFloat(barCount) * barWidth + CGFloat(barCount - 1) * gap
        EqualizerRepresentable(isPlaying: isPlaying && !reduceMotion,
                               barWidth: barWidth, height: height)
            .frame(width: width, height: height)
            .accessibilityHidden(true)
    }
}

private struct EqualizerRepresentable: NSViewRepresentable {
    let isPlaying: Bool
    let barWidth: CGFloat
    let height: CGFloat

    func makeNSView(context: Context) -> EqualizerNSView {
        let view = EqualizerNSView(barWidth: barWidth, height: height)
        view.setPlaying(isPlaying)
        return view
    }

    func updateNSView(_ view: EqualizerNSView, context: Context) {
        view.setPlaying(isPlaying)
    }
}

private final class EqualizerNSView: NSView {
    private let barWidth: CGFloat
    private let height: CGFloat
    private let gap: CGFloat = 2
    private var bars: [CALayer] = []
    private var isPlaying = false
    private let idleScales: [CGFloat] = [0.42, 0.72, 0.55, 0.34]
    private let durations: [CFTimeInterval] = [0.55, 0.72, 0.48, 0.66]
    private let lowScales: [CGFloat] = [0.24, 0.34, 0.22, 0.30]
    private let highScales: [CGFloat] = [0.94, 1.0, 0.86, 0.92]
    private let phases: [CFTimeInterval] = [0, 0.18, 0.36, 0.09]

    init(barWidth: CGFloat, height: CGFloat) {
        self.barWidth = barWidth
        self.height = height
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        for index in 0..<4 {
            let bar = CALayer()
            bar.backgroundColor = NSColor.controlAccentColor.cgColor
            bar.cornerRadius = barWidth / 2
            bar.bounds = CGRect(x: 0, y: 0, width: barWidth, height: height)
            bar.transform = CATransform3DMakeScale(1, idleScales[index], 1)
            layer?.addSublayer(bar)
            bars.append(bar)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { false }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, bar) in bars.enumerated() {
            bar.position = CGPoint(x: CGFloat(index) * (barWidth + gap) + barWidth / 2,
                                   y: bounds.height / 2)
        }
        CATransaction.commit()
    }

    func setPlaying(_ playing: Bool) {
        guard playing != isPlaying else { return }
        isPlaying = playing
        if playing {
            startAnimating()
        } else {
            stopAnimating()
        }
    }

    private func startAnimating() {
        for (index, bar) in bars.enumerated() {
            let animation = CABasicAnimation(keyPath: "transform.scale.y")
            animation.fromValue = lowScales[index]
            animation.toValue = highScales[index]
            animation.duration = durations[index]
            animation.autoreverses = true
            animation.repeatCount = .infinity
            animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            animation.timeOffset = phases[index]
            bar.add(animation, forKey: "perch.equalizer")
        }
    }

    private func stopAnimating() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, bar) in bars.enumerated() {
            bar.removeAnimation(forKey: "perch.equalizer")
            bar.transform = CATransform3DMakeScale(1, idleScales[index], 1)
        }
        CATransaction.commit()
    }
}

struct ProgressRing: View {
    var fraction: Double
    var size: CGFloat = 14
    var lineWidth: CGFloat = 2.2

    var body: some View {
        let f = CGFloat(min(1, max(0, fraction)))
        ZStack {
            Circle().stroke(Color.white.opacity(0.15), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(f, 0.001))
                .stroke(Palette.accent, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
        .animation(.smooth(duration: 0.25), value: fraction)
    }
}

// MARK: - Expanded shell

struct ExpandedContent: View {
    @ObservedObject var model: AppModel
    @FocusState private var focus: EditingField?
    @State private var hoveredTaskID: String?
    @State private var hoveredAdd = false

    var body: some View {
        Group {
            if model.transientText != nil {
                transientContent
            } else if model.page == .nowPlaying, let np = model.nowPlaying {
                NowPlayingPage(model: model, info: np)
            } else if model.page == .calendar, let event = model.calendar.nextEvent {
                CalendarEventPage(model: model, event: event)
            } else {
                todayContent
            }
        }
        .id(model.page)
        .padding(.top, model.metrics.notchHeight + 12)
        // The expanded silhouette is 20 pt narrower at mid-height than its bounding box on each
        // side. Add that back so the real gutter against the curved edge stays 24 pt. Keep this
        // a constant: reading the animatable layout here made the compact→expanded transition
        // hold a stale compact view at expanded padding.
        .padding(.horizontal, 44)
        .padding(.bottom, 18)
        .frame(width: model.metrics.expandedWidth,
               height: model.layout(for: .expanded).height, alignment: .top)
        .onChange(of: model.editingField) { _, field in syncFocus(field) }
        .onAppear { syncFocus(model.editingField) }
    }

    private func syncFocus(_ field: EditingField?) {
        switch field {
        case .add: focus = .add
        case .task(let id): focus = .task(id)
        case nil: focus = nil
        }
    }

    private var separator: some View {
        Rectangle()
            .fill(Color.white.opacity(0.09))
            .frame(height: 1)
    }

    // MARK: Today page

    private var todayContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            todayHeader
            separator.padding(.top, 6)
            taskList.padding(.top, 8)
            Spacer(minLength: 4)
            addField
            separator.padding(.top, 6)
            footer.padding(.top, 10)
        }
    }

    private var todayHeader: some View {
        Group {
            if let notice = model.document.conflictNotice {
                conflictHeader(notice)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .center, spacing: 8) {
                        Text("TODAY")
                            .font(.system(size: 10, weight: .semibold))
                            .tracking(0.8)
                            .foregroundStyle(Color.secondary)

                        Spacer(minLength: 6)

                        if model.nowPlaying != nil {
                            nowPlayingChip
                        }

                        if let event = model.calendar.nextEvent {
                            nextEventChip(event)
                        }

                        HStack(spacing: 5) {
                            ProgressRing(fraction: model.progressFraction, size: 13, lineWidth: 2)
                            Text("\(model.doneCount) of \(model.totalCount)")
                                .font(.system(size: 12, weight: .medium))
                                .monospacedDigit()
                                .contentTransition(.numericText())
                                .foregroundStyle(Color.secondary)
                        }
                    }
                    .frame(height: 18)

                    Text(model.document.title)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                }
            }
        }
        .animation(.easeInOut(duration: 0.15), value: model.doneCount)
        .animation(.easeInOut(duration: 0.15), value: model.document.conflictNotice)
    }

    private var nowPlayingChip: some View {
        Button { model.switchPage(.nowPlaying) } label: {
            HStack(spacing: 4) {
                Image(systemName: "music.note")
                    .font(.system(size: 10, weight: .semibold))
                Text("Now Playing")
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
        }
        .buttonStyle(.plain)
        .liveGlassSurface(cornerRadius: 7)
        .help("Show the Now Playing card")
    }

    private func nextEventChip(_ event: CalendarEvent) -> some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            Button { model.switchPage(.calendar) } label: {
                HStack(spacing: 4) {
                    Image(systemName: "calendar")
                        .font(.system(size: 10, weight: .semibold))
                    Text(event.chipText(at: context.date))
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                }
                .foregroundStyle(Color.primary)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
            }
            .buttonStyle(.plain)
            .liveGlassSurface(cornerRadius: 7)
            .help("Show the next calendar event")
        }
    }

    private func conflictHeader(_ notice: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.orange)
            Text(notice)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Color.primary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button("OK") { model.document.dismissConflictNotice() }
                .liveGlassButtonStyle()
                .controlSize(.small)
        }
        .frame(height: 38, alignment: .center)
    }

    private var taskList: some View {
        Group {
            if model.document.tasks.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "checklist")
                        .foregroundStyle(Color.secondary)
                    Text("No tasks yet")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.secondary)
                }
                .frame(height: 30, alignment: .leading)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(model.document.tasks.enumerated()), id: \.element.id) { _, task in
                            taskRow(task)
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                }
                .frame(height: min(CGFloat(max(model.document.tasks.count, 1)) * 30, 120),
                       alignment: .top)
            }
        }
    }

    @ViewBuilder
    private func taskRow(_ task: DocTask) -> some View {
        let editing = model.editingField == .task(task.id)
        let hovered = hoveredTaskID == task.id && !editing

        HStack(spacing: 8) {
            Button { model.toggleTask(task) } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                        .fill(task.isDone ? Palette.accent : Color.clear)
                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                        .stroke(task.isDone ? Color.clear : Color.white.opacity(0.30), lineWidth: 1.2)
                    if task.isDone {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Color.white)
                            .transition(.scale(scale: 0.5).combined(with: .opacity))
                    }
                }
                .frame(width: 16, height: 16)
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if editing {
                TextField("", text: $model.draftTaskText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color.primary)
                    .focused($focus, equals: .task(task.id))
                    .onSubmit { model.commitEditing() }
                    .onExitCommand { model.cancelEditing() }
            } else {
                Text(task.text)
                    .font(.system(size: 14, weight: task.isNow ? .medium : .regular))
                    .foregroundStyle(task.isDone ? Color.secondary : Color.primary)
                    .strikethrough(task.isDone, color: Color.secondary.opacity(0.7))
                    .lineLimit(1)
                    .contentShape(Rectangle())
                    .onTapGesture { model.beginEditing(.task(task.id)) }
            }

            Spacer(minLength: 6)

            if task.isNow && !task.isDone {
                Text("NOW")
                    .font(.system(size: 9.5, weight: .semibold))
                    .tracking(0.7)
                    .foregroundStyle(Palette.accent)
            }

            if !editing {
                Button {
                    hoveredTaskID = nil
                    model.deleteTask(task)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.secondary)
                        .frame(width: 18, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .opacity(hovered ? 1 : 0.30)
                .help("Delete task")
                .accessibilityLabel("Delete \(task.text)")
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(hovered ? Color.white.opacity(0.055) : Color.clear))
        .contentShape(Rectangle())
        .onHover { inside in
            if inside { hoveredTaskID = task.id }
            else if hoveredTaskID == task.id { hoveredTaskID = nil }
        }
        .contextMenu {
            Button("Delete Task", role: .destructive) {
                hoveredTaskID = nil
                model.deleteTask(task)
            }
        }
        .animation(.easeOut(duration: 0.10), value: hovered)
        .animation(Motion.tick, value: task.isDone)
    }

    // MARK: Quick add

    private var addField: some View {
        Group {
            if model.editingField == .add {
                HStack(spacing: 7) {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                    TextField("Add a task…", text: $model.newTaskText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13.5, weight: .regular))
                        .foregroundStyle(Color.primary)
                        .focused($focus, equals: .add)
                        .onSubmit { model.commitEditing() }
                        .onExitCommand { model.cancelEditing() }
                    Text("return")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.secondary)
                }
                .padding(.horizontal, 10)
                .frame(height: 30)
                .liveGlassSurface(cornerRadius: 8)
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Palette.accent.opacity(0.5), lineWidth: 1))
            } else {
                Button { model.beginEditing(.add) } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Palette.accent)
                        Text("Add a task…")
                            .font(.system(size: 13.5, weight: .regular))
                            .foregroundStyle(Color.secondary)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .liveGlassSurface(cornerRadius: 8)
                .onHover { hoveredAdd = $0 }
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 8) {
            focusControl
            Spacer(minLength: 8)
            if model.document.canUndo {
                Button { model.undoDocumentChange() } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(model.document.undoActionName.map { "Undo \($0) (⌘Z)" } ?? "Undo (⌘Z)")
                .accessibilityLabel("Undo")
            }
            if model.document.canRedo {
                Button { model.redoDocumentChange() } label: {
                    Image(systemName: "arrow.uturn.forward")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(model.document.redoActionName.map { "Redo \($0) (⇧⌘Z)" } ?? "Redo (⇧⌘Z)")
                .accessibilityLabel("Redo")
            }
            Button { model.openDocumentInDefaultApp() } label: {
                Label("Open file", systemImage: "arrow.up.right.square")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.secondary)
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
            .help("Open the Markdown document")

            Button { model.openSettings() } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.secondary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
                    .overlay(alignment: .topTrailing) {
                        if model.hasAvailableUpdate {
                            Circle()
                                .fill(Palette.accent)
                                .frame(width: 5, height: 5)
                                .offset(x: 1, y: -1)
                        }
                    }
            }
            .buttonStyle(.plain)
            .help(model.hasAvailableUpdate
                  ? "Perch settings — update available"
                  : "Perch settings")
            .accessibilityLabel("Settings")
        }
        .frame(height: 26)
    }

    @ViewBuilder
    private var focusControl: some View {
        switch model.timer.phase {
        case .idle:
            Button { model.startFocus() } label: {
                Label("Focus \(model.timer.focusLengthLabel)", systemImage: "timer")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.accent)
            }
            .liveGlassButtonStyle()
            .controlSize(.small)
            .help("Start a \(model.timer.focusMinutes) minute focus session")
        case .running, .paused:
            HStack(spacing: 4) {
                Button { model.timer.phase == .running ? model.pauseFocus() : model.resumeFocus() } label: {
                    Label(model.timer.displayString,
                          systemImage: model.timer.phase == .running ? "pause.fill" : "play.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: true))
                }
                .liveGlassButtonStyle()
                .controlSize(.small)

                Button { model.stopFocus() } label: {
                    Image(systemName: "stop.fill").font(.system(size: 9, weight: .bold))
                }
                .liveGlassButtonStyle()
                .controlSize(.small)
                .help("Stop focus")
            }
        }
    }

    // MARK: Transient (timer complete or power change)

    private var transientContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                if case .battery(let notice) = model.transientKind {
                    Image(systemName: notice.symbolName)
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(notice.snapshot.isCharging ? Palette.accent : Color.primary)
                } else if case .update = model.transientKind {
                    Image(systemName: updateSymbol)
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                } else {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.transientText ?? "")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(Color.primary)
                    if let sub = model.transientSubtitle {
                        Text(sub)
                            .font(.system(size: 13))
                            .foregroundStyle(Color.secondary)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                if case .update = model.transientKind {
                    updateTransientActions
                } else if case .battery = model.transientKind {
                    Button("Done") { model.dismissTransient() }
                        .liveGlassButtonStyle(prominent: true)
                        .controlSize(.small)
                } else {
                    Button("Start 5:00 break") { model.startBreak() }
                        .liveGlassButtonStyle(prominent: true)
                        .controlSize(.small)
                    Button("Done") { model.dismissTransient() }
                        .liveGlassButtonStyle()
                        .controlSize(.small)
                }
                Spacer()
            }
        }
    }

    private var updateSymbol: String {
        switch model.updates.phase {
        case .downloading, .verifying, .installing:
            return "arrow.triangle.2.circlepath.circle.fill"
        case .failed:
            return "exclamationmark.triangle.fill"
        default:
            return "arrow.down.circle.fill"
        }
    }

    @ViewBuilder
    private var updateTransientActions: some View {
        switch model.updates.phase {
        case .downloading, .verifying, .installing:
            ProgressView()
                .controlSize(.small)
            Text(model.updates.statusText)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color.secondary)
                .lineLimit(1)
        case .failed:
            if model.updates.availableRelease != nil {
                Button("Retry") { model.installUpdate() }
                    .liveGlassButtonStyle(prominent: true)
                    .controlSize(.small)
            }
            Button("Done") { model.dismissTransient() }
                .liveGlassButtonStyle()
                .controlSize(.small)
        default:
            Button("Install Update") { model.installUpdate() }
                .liveGlassButtonStyle(prominent: true)
                .controlSize(.small)
            Button("Later") { model.dismissTransient() }
                .liveGlassButtonStyle()
                .controlSize(.small)
        }
    }
}

// MARK: - Now Playing page

struct NowPlayingPage: View {
    @ObservedObject var model: AppModel
    let info: NowPlaying

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "music.note")
                    .font(.system(size: 10.5, weight: .semibold))
                Text("NOW PLAYING")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
                Spacer()
                Button { model.switchPage(.today) } label: {
                    Label("Today", systemImage: "checklist")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .liveGlassButtonStyle()
                .controlSize(.small)
                .help("Back to the checklist")
            }
            .foregroundStyle(Color.secondary)

            HStack(alignment: .top, spacing: 14) {
                artwork
                VStack(alignment: .leading, spacing: 2) {
                    Text(info.title)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                    if !info.artist.isEmpty {
                        Text(info.artist)
                            .font(.system(size: 13))
                            .foregroundStyle(Color.secondary)
                            .lineLimit(1)
                    }
                    if !info.album.isEmpty {
                        Text(info.album)
                            .font(.system(size: 12))
                            .foregroundStyle(Color.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Text(info.sourceName)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.secondary.opacity(0.8))
                }
                .frame(height: 80, alignment: .topLeading)
                Spacer(minLength: 0)
            }
            .padding(.top, 8)

            progress
                .padding(.top, 8)

            playControls
                .padding(.top, 6)
        }
    }

    private var artwork: some View {
        Group {
            if let data = info.artworkData, let image = NSImage(data: data) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white.opacity(0.07))
                    Image(systemName: "music.note")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(Color.secondary)
                }
            }
        }
        .frame(width: 80, height: 80)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .stroke(Color.white.opacity(0.10), lineWidth: 1))
    }

    private var progress: some View {
        let now = Date()
        let elapsed = info.elapsed(at: now)
        let fraction = info.duration > 0 ? min(1, max(0, elapsed / info.duration)) : 0
        return VStack(spacing: 3) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.13))
                    Capsule().fill(Palette.accent)
                        .frame(width: max(2, geo.size.width * CGFloat(fraction)))
                }
            }
            .frame(height: 2.5)
            HStack {
                Text(Self.time(elapsed))
                Spacer()
                Text(Self.time(info.duration))
            }
            .font(.system(size: 10.5, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(Color.secondary)
        }
    }

    @ViewBuilder
    private var playControls: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: 14) { transportRow }
        } else {
            transportRow
        }
    }

    private var transportRow: some View {
        HStack(spacing: 14) {
            Spacer()
            transport("backward.fill", size: 15, enabled: info.canPrevious) { model.media.previous() }
            transport(info.isPlaying ? "pause.fill" : "play.fill", size: 21) { model.media.togglePlayPause() }
            transport("forward.fill", size: 15, enabled: info.canNext) { model.media.next() }
            Spacer()
        }
    }

    private func transport(_ symbol: String, size: CGFloat, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(enabled ? Color.primary : Color.secondary.opacity(0.35))
                .frame(width: 34, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .liveGlassCapsule()
    }

    private static func time(_ t: TimeInterval) -> String {
        let s = max(0, Int(t.rounded()))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

// MARK: - Calendar event page

struct CalendarEventPage: View {
    @ObservedObject var model: AppModel
    let event: CalendarEvent

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "calendar")
                    .font(.system(size: 10.5, weight: .semibold))
                Text("NEXT EVENT")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
                Spacer()
                Button { model.switchPage(.today) } label: {
                    Label("Today", systemImage: "checklist")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .liveGlassButtonStyle()
                .controlSize(.small)
                .help("Back to the checklist")
            }
            .foregroundStyle(Color.secondary)

            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(event.title)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Color.primary)
                        .lineLimit(2)
                    Text(event.dayLineText)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    let happening = event.isHappening(at: context.date)
                    Text(event.countdownText(at: context.date))
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(happening ? Palette.accent : Color.secondary)
                        .padding(.top, 4)
                }
            }
            .padding(.top, 8)

            HStack(spacing: 12) {
                if let location = event.location {
                    Label(location, systemImage: "mappin.and.ellipse")
                        .lineLimit(1)
                }
                Label(event.calendarName, systemImage: "calendar")
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .font(.system(size: 12.5))
            .foregroundStyle(Color.secondary)
            .padding(.top, 10)

            Spacer(minLength: 4)

            HStack(spacing: 8) {
                Text("Read-only from Calendar")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.secondary)
                Spacer()
                Button { model.openCalendarApp() } label: {
                    Label("Open Calendar", systemImage: "arrow.up.right.square")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.primary)
                }
                .liveGlassButtonStyle()
                .controlSize(.small)
                .help("Open the Calendar app")
            }
        }
    }
}
