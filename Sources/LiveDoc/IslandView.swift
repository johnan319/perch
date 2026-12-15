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
        HStack(spacing: 0) {
            HStack(spacing: 5) {
                ProgressRing(fraction: model.progressFraction, size: 14, lineWidth: 2.2)
                Text("\(model.doneCount)/\(model.totalCount)")
                    .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(Palette.text)
            }
            .frame(width: side, alignment: .leading)

            Spacer(minLength: 0).frame(width: model.metrics.notchWidth)

            Text(model.timer.displayString)
                .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
                .foregroundStyle(Palette.accent)
                .frame(width: side, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .frame(height: model.metrics.notchHeight, alignment: .center)
    }
}

struct ProgressRing: View {
    var fraction: Double
    var size: CGFloat = 14
    var lineWidth: CGFloat = 2.2

    var body: some View {
        let f = CGFloat(min(1, max(0, fraction)))
        ZStack {
            Circle().stroke(Color.white.opacity(0.16), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(f, 0.001))
                .stroke(Palette.accent, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
        .animation(.smooth(duration: 0.25), value: fraction)
    }
}

// MARK: - Expanded

struct ExpandedContent: View {
    @ObservedObject var model: AppModel
    @FocusState private var focus: EditingField?

    var body: some View {
        Group {
            if model.transientText != nil {
                transientContent
            } else {
                normalContent
            }
        }
        .padding(.top, model.metrics.notchHeight + 8)
        .padding(.horizontal, 20)
        .padding(.bottom, 14)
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

    // MARK: Normal content

    private var normalContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            progressBar
                .padding(.top, 8)
            taskList
                .padding(.top, 8)
            Spacer(minLength: 6)
            addField
            Spacer(minLength: 8)
            footer
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(model.document.title)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.text)
                .lineLimit(1)
            Spacer(minLength: 12)
            Text("\(model.doneCount) of \(model.totalCount)")
                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(Palette.accent)
        }
        .animation(Motion.tick, value: model.doneCount)
    }

    private var progressBar: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.11))
                Capsule().fill(Palette.accent)
                    .frame(width: max(0, geo.size.width * CGFloat(model.progressFraction)))
            }
        }
        .frame(height: 2.5)
        .animation(.smooth(duration: 0.25), value: model.progressFraction)
    }

    private var taskList: some View {
        Group {
            if model.document.tasks.isEmpty {
                Text("No tasks yet — add the first line below.")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(Palette.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 1.5) {
                        ForEach(Array(model.document.tasks.enumerated()), id: \.element.id) { _, task in
                            taskRow(task)
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                }
                .frame(height: min(CGFloat(max(model.document.tasks.count, 1)) * 30, 120), alignment: .top)
            }
        }
    }

    @ViewBuilder
    private func taskRow(_ task: DocTask) -> some View {
        HStack(spacing: 10) {
            Button { model.toggleTask(task) } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(task.isDone ? Palette.accent : Color.clear)
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(task.isDone ? Palette.accent : Color.white.opacity(0.30), lineWidth: 1.3)
                    if task.isDone {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundStyle(Color.black)
                            .transition(.scale(scale: 0.5).combined(with: .opacity))
                    }
                }
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if model.editingField == .task(task.id) {
                TextField("", text: $model.draftTaskText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Palette.text)
                    .focused($focus, equals: .task(task.id))
                    .onSubmit { model.commitEditing() }
                    .onExitCommand { model.cancelEditing() }
            } else {
                Text(task.text)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(task.isDone ? Palette.secondary : Palette.text)
                    .strikethrough(task.isDone, color: Palette.secondary.opacity(0.7))
                    .lineLimit(1)
                    .contentShape(Rectangle())
                    .onTapGesture { model.beginEditing(.task(task.id)) }
            }

            Spacer(minLength: 8)

            if task.isNow && !task.isDone {
                Text("now")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.accent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(Capsule().stroke(Palette.accent.opacity(0.35), lineWidth: 1))
            }
        }
        .frame(height: 30)
        .contentShape(Rectangle())
        .animation(Motion.tick, value: task.isDone)
    }

    // MARK: Quick add

    private var addField: some View {
        Group {
            if model.editingField == .add {
                HStack(spacing: 8) {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                    TextField("Add a line…", text: $model.newTaskText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14.5, weight: .medium))
                        .foregroundStyle(Palette.text)
                        .focused($focus, equals: .add)
                        .onSubmit { model.commitEditing() }
                        .onExitCommand { model.cancelEditing() }
                    Text("return")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(Palette.secondary)
                }
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.08)))
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Palette.accent.opacity(0.45), lineWidth: 1))
            } else {
                Button { model.beginEditing(.add) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Palette.accent)
                        Text("Add a line…")
                            .font(.system(size: 14.5, weight: .medium))
                            .foregroundStyle(Palette.secondary)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.055)))
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Color.white.opacity(0.09), lineWidth: 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 10) {
            focusControl
            Spacer(minLength: 8)
            Button {
                model.openDocumentInDefaultApp()
            } label: {
                HStack(spacing: 5) {
                    Text("Open file")
                    Image(systemName: "arrow.up.right.square")
                        .font(.system(size: 10, weight: .semibold))
                }
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Palette.secondary)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var focusControl: some View {
        switch model.timer.phase {
        case .idle:
            Button { model.startFocus() } label: {
                HStack(spacing: 7) {
                    Image(systemName: "timer")
                    Text("Start 25:00 focus")
                }
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(Palette.accent)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(Capsule().fill(Palette.accent.opacity(0.10)))
                .overlay(Capsule().stroke(Palette.accent.opacity(0.32), lineWidth: 1))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        case .running, .paused:
            HStack(spacing: 6) {
                Button { model.timer.phase == .running ? model.pauseFocus() : model.resumeFocus() } label: {
                    HStack(spacing: 7) {
                        Image(systemName: model.timer.phase == .running ? "pause.fill" : "play.fill")
                        Text(model.timer.displayString)
                            .monospacedDigit()
                            .contentTransition(.numericText(countsDown: true))
                    }
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.accent)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(Capsule().fill(Palette.accent.opacity(0.10)))
                    .overlay(Capsule().stroke(Palette.accent.opacity(0.32), lineWidth: 1))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)

                Button { model.stopFocus() } label: {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Palette.secondary)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Color.white.opacity(0.06)))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Transient (timer complete)

    private var transientContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                VStack(alignment: .leading, spacing: 5) {
                    Text(model.transientText ?? "")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.text)
                    if let sub = model.transientSubtitle {
                        Text(sub)
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(Palette.secondary)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }

            Spacer(minLength: 0)

            HStack(spacing: 10) {
                Button { model.startBreak() } label: {
                    Text("Start 5:00 break")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                        .padding(.horizontal, 14)
                        .frame(height: 30)
                        .background(Capsule().fill(Palette.accent.opacity(0.10)))
                        .overlay(Capsule().stroke(Palette.accent.opacity(0.32), lineWidth: 1))
                }
                .buttonStyle(.plain)

                Button { model.dismissTransient() } label: {
                    Text("Done")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Palette.text)
                        .padding(.horizontal, 14)
                        .frame(height: 30)
                        .background(Capsule().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)

                Spacer()
            }
        }
    }
}
