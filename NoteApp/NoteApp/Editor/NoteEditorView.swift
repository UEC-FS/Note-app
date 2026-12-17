import SwiftUI

// ノート編集画面（上部バー＋キャンバス＋ツールリスト＋ハンバーガーメニュー）
struct NoteEditorView: View {
    let store: NoteStore

    @State private var isMenuOpen: Bool = false
    @State private var titleText: String = ""
    @FocusState private var isTitleFocused: Bool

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

    private var currentNote: Note? {
        guard let selectedID = store.selectedNoteID else { return nil }
        return store.notes.first(where: { $0.id == selectedID })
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
                topHeaderBar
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
        .onAppear {
            titleText = currentNote?.title ?? ""
        }
        .onChange(of: store.selectedNoteID) { _, _ in
            titleText = currentNote?.title ?? ""
            isTitleFocused = false
        }
    }

    private var topHeaderBar: some View {
        HStack(spacing: 12) {
            Button {
                isTitleFocused = false
                showToolOptions = false
                withAnimation(.easeInOut(duration: 0.25)) {
                    isMenuOpen.toggle()
                }
            } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("ノート一覧を開く")

            Spacer()

            if let note = currentNote {
                TextField("タイトルを入力", text: $titleText)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .focused($isTitleFocused)
                    .frame(maxWidth: 320)
                    .onChange(of: titleText) { _, newValue in
                        if newValue != note.title {
                            store.updateTitle(for: note.id, title: newValue)
                        }
                    }
            } else {
                Text("ノートアプリ")
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                isTitleFocused = false
                store.addNote()
            } label: {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("新規ノート")
        }
        .padding(.horizontal, 12)
        .frame(height: 56)
        .background(Color(.secondarySystemBackground))
    }

    @ViewBuilder
    private var canvasArea: some View {
        if let note = currentNote {
            ZStack(alignment: .trailing) {
                CanvasView(
                    noteID: note.id,
                    drawingData: note.drawingData,
                    toolState: currentToolState,
                    controller: canvasController,
                    onDrawingChange: { newData in
                        store.updateDrawing(for: note.id, data: newData)
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)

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

    private func closeMenu() {
        withAnimation(.easeInOut(duration: 0.25)) {
            isMenuOpen = false
        }
    }
}