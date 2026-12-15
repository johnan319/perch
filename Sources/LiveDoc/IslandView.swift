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
                    IslandShape(topRadius: layout.topRadius, bottomRadius: layout.bottomRadius)
                        .stroke(LinearGradient(colors: [Color.white.opacity(0.30), Color.white.opacity(0.06), Color.white.opacity(0.14)],
                                               startPoint: .top, endPoint: .bottom), lineWidth: 1)
                        .opacity(model.presentation == .expanded ? 1 : 0)
                        .allowsHitTesting(false)
                }
                .shadow(color: .black.opacity(shadowVisible ? 0.45 : 0),
                        radius: shadowVisible ? 28 : 0,
                        x: 0, y: shadowVisible ? 12 : 0)
                .allowsHitTesting(false)

            content(layout: layout)
        }
        .frame(width: model.windowWidth, height: model.windowHeight, alignment: .top)
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
        .onChange(of: model.presentation) { _, newValue in
            shadowWork?.cancel()
            if newValue == .expanded {
                let work = DispatchWorkItem {
                    withAnimation(.easeOut(duration: 0.22)) { shadowVisible = true }
                }
                shadowWork = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.28, execute: work)
            } else {
                withAnimation(.easeOut(duration: 0.08)) { shadowVisible = false }
            }
        }
    }

    @ViewBuilder
    private func content(layout: IslandLayout) -> some View {
        switch model.presentation {
        case .dormant:
            EmptyView()
        case .compact:
            CompactContent(model: model)
                .frame(width: layout.width, height: layout.height, alignment: .top)
                .transition(.asymmetric(
                    insertion: .opacity.animation(.easeOut(duration: 0.14).delay(0.02)),
                    removal: .opacity.animation(.easeIn(duration: 0.08))
                ))
        case .expanded:
            ExpandedContent(model: model)
                .frame(width: model.metrics.expandedWidth,
                       height: layout.height, alignment: .top)
                .mask(alignment: .top) {
                    IslandShape(topRadius: layout.topRadius, bottomRadius: layout.bottomRadius)
                        .frame(width: layout.width, height: layout.height)
                }
                .transition(.asymmetric(
                    insertion: .opacity.animation(.easeOut(duration: 0.16).delay(0.05)),
                    removal: .opacity.animation(.easeIn(duration: 0.10))
                ))
        }
    }
}

// MARK: - Compact

struct CompactContent: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let side = model.metrics.compactSide - 12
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
                        Image(systemName: "waveform")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Palette.accent)
                    }
                    Text(model.timer.displayString)
                        .font(.system(size: 13, weight: .semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: true))
                        .foregroundStyle(Palette.accent)
                } else if hasMusic {
                    Image(systemName: "waveform")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                        .symbolEffect(.variableColor, options: .repeating,
                                      isActive: model.nowPlaying?.isPlaying ?? false)
                }
            }
            .frame(width: side, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .frame(height: model.metrics.notchHeight, alignment: .center)
    }
}

struct CompactArtwork: View {
    let data: Data?

    var body: some View {
        Group {
            if let data, let image = NSImage(data: data) {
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
            } else {
                todayContent
            }
        }
        .id(model.page)
        .padding(.top, model.metrics.notchHeight + 12)
        .padding(.horizontal, 24)
        .padding(.bottom, 18)
        .frame(width: model.metrics.expandedWidth,
               height: model.layout().height, alignment: .top)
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
            separator.padding(.top, 10)
            taskList.padding(.top, 10)
            Spacer(minLength: 4)
            addField
            separator.padding(.top, 8)
            footer.padding(.top, 10)
        }
    }

    private var todayHeader: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(model.document.title)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Color.primary)
                .lineLimit(1)

            Spacer(minLength: 6)

            if model.nowPlaying != nil {
                Button { model.switchPage(.nowPlaying) } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "music.note")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text("Now Playing")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(Color.primary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
                .liveGlassSurface(cornerRadius: 7)
                .help("Show the Now Playing card")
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
        .animation(.easeInOut(duration: 0.15), value: model.doneCount)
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
            Button { model.openDocumentInDefaultApp() } label: {
                Label("Open file", systemImage: "arrow.up.right.square")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.secondary)
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
            .help("Open the Markdown document")
        }
        .frame(height: 26)
    }

    @ViewBuilder
    private var focusControl: some View {
        switch model.timer.phase {
        case .idle:
            Button { model.startFocus() } label: {
                Label("Focus 25:00", systemImage: "timer")
                    .font(.system(size: 12, weight: .semibold))
            }
            .liveGlassButtonStyle(prominent: true)
            .controlSize(.small)
            .help("Start a 25 minute focus session")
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

    // MARK: Transient (timer complete)

    private var transientContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Palette.accent)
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
                Button("Start 5:00 break") { model.startBreak() }
                    .liveGlassButtonStyle(prominent: true)
                    .controlSize(.small)
                Button("Done") { model.dismissTransient() }
                    .liveGlassButtonStyle()
                    .controlSize(.small)
                Spacer()
            }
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
            transport("backward.fill", size: 15) { model.media.previous() }
            transport(info.isPlaying ? "pause.fill" : "play.fill", size: 21) { model.media.togglePlayPause() }
            transport("forward.fill", size: 15) { model.media.next() }
            Spacer()
        }
    }

    private func transport(_ symbol: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(Color.primary)
                .frame(width: 34, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .liveGlassCapsule()
    }

    private static func time(_ t: TimeInterval) -> String {
        let s = max(0, Int(t.rounded()))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
