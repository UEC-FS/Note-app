import SwiftUI
import UIKit

// ノート編集画面（タブバー＋キャンバス＋ツールリスト＋ハンバーガーメニュー）
struct NoteEditorView: View {
    private enum PageSlideDirection {
        case forward
        case backward
    }

    @State private var currentPageIndex: Int = 0
    @State private var slideDirection: PageSlideDirection = .forward
    @State private var isSwitchingPage: Bool = false
    @State private var pageAddProgress: CGFloat = 0
    @State private var isShowingPageAddProgress: Bool = false
    @State private var canvasDragOffset: CGFloat = 0
    @State private var didHapticForPageAddThreshold = false

    private var safePageIndex: Int {
        guard let note = currentNote, !note.pages.isEmpty else { return 0 }
        return min(max(currentPageIndex, 0), note.pages.count - 1)
    }

    private var currentPage: NotePage? {
        guard let note = currentNote, !note.pages.isEmpty else { return nil }
        return note.pages[safePageIndex]
    }
    let store: NoteStore
    var onBackToHome: () -> Void = {}

    @State private var isMenuOpen: Bool = false
    @State private var selectedTool: DrawingTool = .pen
    @State private var selectedColor: Color = .black
    @State private var toolWidths: [DrawingTool: CGFloat] = [
        .pen: 4,
        .marker: 18,
        .pencil: 3,
        .eraser: 20
    ]
    @State private var eraserMode: EraserMode = .bitmap
    @State private var isPaletteExpanded: Bool = true
    @State private var showToolOptions: Bool = false
    @State private var canvasController = CanvasController()
    @State private var zoomScale: CGFloat = 1

    private var currentNote: Note? {
        guard let selectedID = store.selectedNoteID else { return nil }
        return store.notes.first(where: { $0.id == selectedID })
    }

    private var openNotes: [Note] {
        store.openNoteIDs.compactMap { noteID in
            store.notes.first(where: { $0.id == noteID })
        }
    }

private var defaultWidth: CGFloat {
        selectedTool == .eraser ? 20 : 4
    }

    private var currentToolState: ToolState {
        ToolState(
            tool: selectedTool,
            color: selectedColor,
            width: toolWidths[selectedTool] ?? defaultWidth,
            eraserMode: eraserMode
        )
    }

    private var currentWidthBinding: Binding<CGFloat> {
        Binding(
            get: { toolWidths[selectedTool] ?? defaultWidth },
            set: { toolWidths[selectedTool] = $0 }
        )
    }

    var body: some View {
        ZStack(alignment: .leading) {
            Color(.systemBackground)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                noteTabBar
                Divider()
                canvasArea
            }
            .ignoresSafeArea([.container, .keyboard], edges: .bottom)

            if isMenuOpen {
                Color.black.opacity(0.25)
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .zIndex(1)
                    .onTapGesture {
                        closeMenu()
                    }

                NoteListDrawerView(store: store, onClose: { closeMenu() })
                    .frame(width: 300)
                    .transition(.move(edge: .leading))
                    .zIndex(2)
            }
        }
        .onChange(of: store.selectedNoteID) { _, _ in
            currentPageIndex = 0
            resetPagePanPreview()
        }
        .onChange(of: store.openNoteIDs) { _, openNoteIDs in
            if openNoteIDs.isEmpty {
                returnToHome()
            }
        }
    }

    private var noteTabBar: some View {
        HStack(spacing: 8) {
            Button(action: returnToHome) {
                Image(systemName: "house")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 40, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("ホームに戻る")

            Divider()
                .frame(height: 24)

            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(openNotes) { note in
                            noteTab(note)
                                .id(note.id)
                        }
                    }
                    .padding(.horizontal, 4)
                }
                .scrollIndicators(.hidden)
                .onAppear {
                    if let selectedNoteID = store.selectedNoteID {
                        proxy.scrollTo(selectedNoteID, anchor: .center)
                    }
                }
                .onChange(of: store.selectedNoteID) { _, selectedNoteID in
                    if let selectedNoteID {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            proxy.scrollTo(selectedNoteID, anchor: .center)
                        }
                    }
                }
            }

            Button {
                store.addNote()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 40, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("新しいノートタブ")
        }
        .padding(.horizontal, 8)
        .frame(height: 48)
        .background(Color(.secondarySystemBackground))
    }

    private func noteTab(_ note: Note) -> some View {
        let isSelected = note.id == store.selectedNoteID

        return HStack(spacing: 0) {
            Button {
                store.openNote(id: note.id)
            } label: {
                Text(note.title.isEmpty ? "無題のノート" : note.title)
                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 12)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(note.title.isEmpty ? "無題のノート" : note.title)

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    store.closeOpenNote(id: note.id)
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("タブを閉じる")
        }
        .frame(width: 190, height: 36)
        .background(
            isSelected ? Color.accentColor.opacity(0.14) : Color(.systemBackground).opacity(0.55),
            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(Color.accentColor.opacity(isSelected ? 0.65 : 0), lineWidth: 1)
        )
    }

    private func returnToHome() {
        showToolOptions = false
        isMenuOpen = false
        onBackToHome()
    }

    @ViewBuilder
    private var canvasArea: some View {
        if let note = currentNote, let page = currentPage {
            let noteID = note.id
            let pageID = page.id

            ZStack(alignment: .trailing) {
                ZStack {
                    CanvasView(
                        noteID: pageID,
                        drawingData: page.drawingData,
                        toolState: currentToolState,
                        controller: canvasController,
                        onDrawingChange: { newData in
                            store.updateDrawing(for: noteID, pageID: pageID, data: newData)
                        },
                        onZoomChange: { newScale in
                            zoomScale = newScale
                        },
                        canBeginPagePan: { translationX in
                            guard !isSwitchingPage, zoomScale <= 1.01 else { return false }
                            return translationX < 0 || safePageIndex > 0
                        },
                        onPagePan: { event in
                            handlePagePan(event, in: note)
                        }
                    )
                    .id(pageID)
                    .offset(x: canvasDragOffset)
                    .transition(
                        .asymmetric(
                            insertion: .move(edge: slideDirection == .forward ? .trailing : .leading),
                            removal: .move(edge: slideDirection == .forward ? .leading : .trailing)
                        )
                    )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()

                CompactToolListView(
                    selectedTool: $selectedTool,
                    selectedColor: $selectedColor,
                    lineWidth: currentWidthBinding,
                    eraserMode: $eraserMode,
                    isExpanded: $isPaletteExpanded,
                    showOptions: $showToolOptions,
                    onUndo: { canvasController.undo() },
                    onRedo: { canvasController.redo() }
                )
                .padding(.trailing, 12)
            }
            .overlay(alignment: .trailing) {
                if isShowingPageAddProgress {
                    pageAddProgressIndicator
                        .padding(.trailing, 72)
                        .transition(.opacity.combined(with: .move(edge: .trailing)))
                }
            }
            .overlay(alignment: .bottomLeading) {
                zoomControls
                    .padding(.leading, 12)
                    .padding(.bottom, 12)
            }
            .overlay(alignment: .bottom) {
                pageIndicator(for: note)
                    .padding(.bottom, 12)
            }
        } else {
            ContentUnavailableView {
                Label("ノートがありません", systemImage: "note.text")
            } description: {
                Text("右上のボタンから新しいノートを作成してください")
            } actions: {
                Button("新規ノートを作成", action: store.addNote)
                    .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var pageAddProgressIndicator: some View {
        let isReady = pageAddProgress >= 1
        let remainingPercent = Int(ceil((1 - pageAddProgress) * 100))

        return HStack(spacing: 10) {
            ZStack {
                Circle()
                    .stroke(Color.secondary.opacity(0.2), lineWidth: 4)
                Circle()
                    .trim(from: 0, to: pageAddProgress)
                    .stroke(
                        isReady ? Color.accentColor : Color.secondary,
                        style: StrokeStyle(lineWidth: 4, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                Image(systemName: isReady ? "plus.circle.fill" : "plus")
                    .font(.system(size: isReady ? 20 : 16, weight: .semibold))
                    .foregroundStyle(isReady ? Color.accentColor : Color.secondary)
            }
            .frame(width: 36, height: 36)
            .scaleEffect(isReady ? 1.1 : 1)

            VStack(alignment: .leading, spacing: 2) {
                Text(isReady ? "離してページを追加" : "左に引いてページを追加")
                    .font(.subheadline.weight(isReady ? .semibold : .regular))
                if !isReady {
                    Text("あと \(remainingPercent)%")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .foregroundStyle(isReady ? Color.accentColor : Color.primary)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.12), radius: 8, x: 0, y: 3)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            isReady
                ? "離してページを追加"
                : "左に引いてページを追加、あと\(remainingPercent)%"
        )
        .allowsHitTesting(false)
        .animation(.spring(response: 0.25, dampingFraction: 0.65), value: isReady)
    }

    private func handlePagePan(_ event: PagePanEvent, in note: Note) {
        switch event.phase {
        case .began, .changed:
            updatePagePanPreview(event, in: note)
        case .ended:
            let width = max(0, event.canvasWidth)
            let distance = abs(event.translationX)
            let isLastPage = safePageIndex == note.pages.count - 1

            resetPagePanPreview()
            guard !isSwitchingPage, width > 0 else { return }

            if event.translationX < 0 {
                if isLastPage, distance >= width / 3 {
                    goToNextOrAddPage(in: note)
                } else if !isLastPage, distance >= width / 6 {
                    goToNextOrAddPage(in: note)
                }
            } else if event.translationX > 0,
                      safePageIndex > 0,
                      distance >= width / 6 {
                goToPreviousPage()
            }
        case .cancelled, .failed:
            resetPagePanPreview()
        }
    }

    private func updatePagePanPreview(_ event: PagePanEvent, in note: Note) {
        guard !isSwitchingPage else {
            resetPagePanPreview()
            return
        }

        let width = max(0, event.canvasWidth)
        let isAddDrag = safePageIndex == note.pages.count - 1 && event.translationX < 0
        let threshold = width / 3
        let pullDistance = max(0, -event.translationX)
        let progress = threshold > 0 ? min(max(pullDistance / threshold, 0), 1) : 0

        withAnimation(.easeInOut(duration: 0.15)) {
            isShowingPageAddProgress = isAddDrag
        }
        pageAddProgress = isAddDrag ? progress : 0

        let maximumOffset = min(max(24, width * 0.08), 48)
        canvasDragOffset = isAddDrag
            ? -min(pullDistance * 0.18, maximumOffset)
            : 0

        if isAddDrag, progress >= 1, !didHapticForPageAddThreshold {
            didHapticForPageAddThreshold = true
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    private func resetPagePanPreview() {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.72)) {
            pageAddProgress = 0
            isShowingPageAddProgress = false
            canvasDragOffset = 0
        }
        didHapticForPageAddThreshold = false
    }

    private var zoomControls: some View {
        HStack(spacing: 4) {
            Button {
                canvasController.setZoomScale(zoomScale / 1.25)
            } label: {
                Image(systemName: "minus.magnifyingglass")
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .disabled(zoomScale <= 1)
            .accessibilityLabel("縮小")

            Button {
                canvasController.resetZoom()
            } label: {
                Text("\(Int(round(zoomScale * 100)))%")
                    .font(.caption.monospacedDigit().weight(.medium))
                    .frame(minWidth: 44, minHeight: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("ズームを100%に戻す")

            Button {
                canvasController.setZoomScale(zoomScale * 1.25)
            } label: {
                Image(systemName: "plus.magnifyingglass")
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .disabled(zoomScale >= 4)
            .accessibilityLabel("拡大")
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(.regularMaterial, in: Capsule())
        .overlay(
            Capsule()
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.08), radius: 6, x: 0, y: 2)
    }

    private func closeMenu() {
        withAnimation(.easeInOut(duration: 0.25)) {
            isMenuOpen = false
        }
    }

    private func pageIndicator(for note: Note) -> some View {
        let index = safePageIndex
        let total = note.pages.count
        let isFirstPage = index == 0
        let isLastPage = index >= total - 1

        return HStack(spacing: 12) {
            Button {
                goToPreviousPage()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.caption.weight(.semibold))
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isFirstPage)
            .opacity(isFirstPage ? 0.35 : 1)
            .accessibilityLabel("前のページ")

            Text("\(index + 1) / \(total)")
                .font(.caption.monospacedDigit().weight(.medium))
                .foregroundStyle(.primary)

            Button {
                goToNextOrAddPage(in: note)
            } label: {
                Image(systemName: isLastPage ? "plus" : "chevron.right")
                    .font(.caption.weight(.semibold))
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isLastPage ? "ページを追加" : "次のページ")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(.regularMaterial, in: Capsule())
        .overlay(
            Capsule()
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.08), radius: 6, x: 0, y: 2)
    }

    private func goToNextOrAddPage(in note: Note) {
        guard !isSwitchingPage else { return }
        showToolOptions = false
        slideDirection = .forward

        let index = safePageIndex
        isSwitchingPage = true
        withAnimation(.easeInOut(duration: 0.25)) {
            if index + 1 < note.pages.count {
                currentPageIndex = index + 1
            } else if let newIndex = store.addPage(to: note.id) {
                currentPageIndex = newIndex
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            isSwitchingPage = false
        }
    }

    private func goToPreviousPage() {
        guard !isSwitchingPage else { return }
        let index = safePageIndex
        guard index > 0 else { return }

        showToolOptions = false
        slideDirection = .backward

        isSwitchingPage = true
        withAnimation(.easeInOut(duration: 0.25)) {
            currentPageIndex = index - 1
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            isSwitchingPage = false
        }
    }
}