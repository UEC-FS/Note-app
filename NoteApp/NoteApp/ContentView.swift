import SwiftUI
import PencilKit
import Observation

// 1. ノート1件分のデータ構造
struct Note: Identifiable, Codable, Hashable {
    let id: UUID
    var title: String
    var drawingData: Data
    var updatedAt: Date

    init(id: UUID = UUID(), title: String = "新規ノート", drawingData: Data = Data(), updatedAt: Date = Date()) {
        self.id = id
        self.title = title
        self.drawingData = drawingData
        self.updatedAt = updatedAt
    }
}

// 2. ノート一覧の管理と端末への自動保存を行うクラス
@MainActor
@Observable
class NoteStore {
    var notes: [Note] = []
    var selectedNoteID: UUID?

    private let saveURL: URL

    init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.saveURL = documents.appendingPathComponent("notes.json")
        load()

        if notes.isEmpty {
            let firstNote = Note(title: "ノート 1")
            notes = [firstNote]
            selectedNoteID = firstNote.id
            save()
        } else if selectedNoteID == nil {
            selectedNoteID = notes.first?.id
        }
    }

    func addNote() {
        let newNote = Note(title: "ノート \(notes.count + 1)")
        notes.insert(newNote, at: 0)
        selectedNoteID = newNote.id
        save()
    }

    func deleteNotes(at offsets: IndexSet) {
        let deletingIDs = offsets.map { notes[$0].id }
        notes.remove(atOffsets: offsets)

        if let currentID = selectedNoteID, deletingIDs.contains(currentID) {
            selectedNoteID = notes.first?.id
        }
        save()
    }

    func updateDrawing(for id: UUID, data: Data) {
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[index].drawingData = data
        notes[index].updatedAt = Date()
        save()
    }

    func updateTitle(for id: UUID, title: String) {
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[index].title = title
        notes[index].updatedAt = Date()
        save()
    }
    //JSON形式で保存
    private func save() {
        do {
            let encoded = try JSONEncoder().encode(notes)
            try encoded.write(to: saveURL, options: .atomic)
        } catch {
            print("保存エラー: \(error.localizedDescription)")
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: saveURL),
              let decoded = try? JSONDecoder().decode([Note].self, from: data) else {
            return
        }
        notes = decoded
    }
}

// 3. カスタムツールリスト用の定義
enum DrawingTool: String, CaseIterable, Identifiable {
    case pen
    case marker
    case pencil
    case eraser
    case lasso

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pen: return "ペン"
        case .marker: return "マーカー"
        case .pencil: return "鉛筆"
        case .eraser: return "消しゴム"
        case .lasso: return "なげなわ"
        }
    }

    var systemImage: String {
        switch self {
        case .pen: return "pencil.tip"
        case .marker: return "highlighter"
        case .pencil: return "pencil"
        case .eraser: return "eraser"
        case .lasso: return "lasso"
        }
    }
}

enum EraserMode: String, CaseIterable, Identifiable {
    case vector
    case bitmap

    var id: String { rawValue }

    var title: String {
        switch self {
        case .vector: return "線ごと"
        case .bitmap: return "部分消し"
        }
    }

    var pkType: PKEraserTool.EraserType {
        switch self {
        case .vector: return .vector
        case .bitmap: return .bitmap
        }
    }
}

struct ToolState: Equatable {
    var tool: DrawingTool = .pen
    var color: Color = .black
    var width: CGFloat = 4
    var eraserMode: EraserMode = .vector

    func makePKTool() -> PKTool {
        let uiColor = UIColor(color)
        switch tool {
        case .pen:
            return PKInkingTool(.pen, color: uiColor, width: width)
        case .marker:
            return PKInkingTool(.marker, color: uiColor, width: width)
        case .pencil:
            return PKInkingTool(.pencil, color: uiColor, width: width)
        case .eraser:
            return PKEraserTool(eraserMode.pkType)
        case .lasso:
            return PKLassoTool()
        }
    }
}

@MainActor
final class CanvasController {
    weak var canvasView: PKCanvasView?

    func undo() {
        canvasView?.undoManager?.undo()
    }

    func redo() {
        canvasView?.undoManager?.redo()
    }

    func debugSnapshot() -> (image: UIImage, summary: String)? {
        guard let canvasView, !canvasView.bounds.isEmpty else { return nil }
        let image = canvasView.drawing.image(from: canvasView.bounds, scale: 2.0)
        let summary = """
        strokes: \(canvasView.drawing.strokes.count)
        bounds: \(canvasView.bounds)
        contentSize: \(canvasView.contentSize)
        drawingBounds: \(canvasView.drawing.bounds)
        """
        return (image, summary)
    }
}

// 4. メイン画面（独自ヘッダー＋ハンバーガーメニュー＋全画面キャンバス）
struct ContentView: View {
    @State private var store = NoteStore()
    @State private var isMenuOpen: Bool = false
    @State private var titleText: String = ""
    @FocusState private var isTitleFocused: Bool

    @State private var selectedTool: DrawingTool = .pen
    @State private var selectedColor: Color = .black
    @State private var toolWidths: [DrawingTool: CGFloat] = [
        .pen: 4,
        .marker: 18,
        .pencil: 3
    ]
    @State private var eraserMode: EraserMode = .vector
    @State private var isPaletteExpanded: Bool = true
    @State private var showToolOptions: Bool = false
    @State private var canvasController = CanvasController()

    // 切り分け用（原因が分かり次第削除してOK）
    @State private var showDebugPreview: Bool = false
    @State private var debugImage: UIImage?
    @State private var debugSummary: String = ""

    private var currentNote: Note? {
        guard let selectedID = store.selectedNoteID else { return nil }
        return store.notes.first(where: { $0.id == selectedID })
    }

    private var currentToolState: ToolState {
        ToolState(
            tool: selectedTool,
            color: selectedColor,
            width: toolWidths[selectedTool] ?? 4,
            eraserMode: eraserMode
        )
    }

    private var currentWidthBinding: Binding<CGFloat> {
        Binding(
            get: { toolWidths[selectedTool] ?? 4 },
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

                hamburgerDrawer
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
        .sheet(isPresented: $showDebugPreview) {
            VStack(spacing: 12) {
                Text("保存データの画像確認")
                    .font(.headline)
                Text("ここに左下の線が見えていれば、保存は正常で表示だけの問題です")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                if let debugImage {
                    Image(uiImage: debugImage)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: 420)
                        .background(Color(.systemBackground))
                        .border(Color.gray.opacity(0.4))
                }
                Text(debugSummary)
                    .font(.system(.caption, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                Button("閉じる") {
                    showDebugPreview = false
                }
                .buttonStyle(.borderedProminent)
            }
            .padding()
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

            // 一時確認ボタン：内部の描画データを画像化して確認する
            Button {
                isTitleFocused = false
                if let snapshot = canvasController.debugSnapshot() {
                    debugImage = snapshot.image
                    debugSummary = snapshot.summary
                    showDebugPreview = true
                }
            } label: {
                Image(systemName: "photo")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("保存データを確認")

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
                .overlay(
                    Rectangle()
                        .stroke(Color.red.opacity(0.5), lineWidth: 1)
                        .allowsHitTesting(false)
                )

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

    private var hamburgerDrawer: some View {
        VStack(spacing: 0) {
            HStack {
                Text("ノート一覧")
                    .font(.title3.weight(.bold))
                Spacer()
                Button {
                    store.addNote()
                    closeMenu()
                } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 18, weight: .semibold))
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("新規ノート")

                Button {
                    closeMenu()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("メニューを閉じる")
            }
            .padding(.horizontal, 16)
            .frame(height: 56)
            .background(Color(.secondarySystemBackground))

            Divider()

            List {
                ForEach(store.notes) { note in
                    Button {
                        store.selectedNoteID = note.id
                        closeMenu()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(note.title.isEmpty ? "無題のノート" : note.title)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text(note.updatedAt.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if note.id == store.selectedNoteID {
                                Image(systemName: "checkmark")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(
                        note.id == store.selectedNoteID
                            ? Color.accentColor.opacity(0.12)
                            : Color.clear
                    )
                }
                .onDelete(perform: store.deleteNotes)
            }
            .listStyle(.plain)
        }
        .frame(maxHeight: .infinity)
        .background(
            Color(.systemBackground)
                .ignoresSafeArea(edges: .bottom)
        )
        .shadow(color: .black.opacity(0.18), radius: 12, x: 4, y: 0)
    }

    private func closeMenu() {
        withAnimation(.easeInOut(duration: 0.25)) {
            isMenuOpen = false
        }
    }
}

// 5. コンパクトなアイコンリスト型ツールバー
struct CompactToolListView: View {
    @Binding var selectedTool: DrawingTool
    @Binding var selectedColor: Color
    @Binding var lineWidth: CGFloat
    @Binding var eraserMode: EraserMode
    @Binding var isExpanded: Bool
    @Binding var showOptions: Bool
    let onUndo: () -> Void
    let onRedo: () -> Void

    private let presetColors: [Color] = [.black, .blue, .red, .green, .orange, .purple]

    var body: some View {
        VStack(spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isExpanded.toggle()
                }
            } label: {
                Image(systemName: isExpanded ? "chevron.right" : "pencil.tip.crop.circle")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 36, height: 32)
            }
            .buttonStyle(.plain)
            .help(isExpanded ? "ツールリストを閉じる" : "ツールリストを開く")

            if isExpanded {
                Divider()
                    .frame(width: 24)

                ForEach(DrawingTool.allCases) { tool in
                    Button {
                        if selectedTool == tool && tool != .lasso {
                            showOptions.toggle()
                        } else {
                            selectedTool = tool
                        }
                    } label: {
                        Image(systemName: tool.systemImage)
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(selectedTool == tool ? Color.white : Color.primary)
                            .frame(width: 36, height: 36)
                            .background(
                                Circle()
                                    .fill(selectedTool == tool ? Color.accentColor : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                    .help(tool.title)
                }

                Divider()
                    .frame(width: 24)

                Button {
                    showOptions.toggle()
                } label: {
                    if selectedTool == .eraser {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 15))
                            .frame(width: 36, height: 32)
                    } else {
                        Circle()
                            .fill(selectedColor)
                            .frame(width: 22, height: 22)
                            .overlay(
                                Circle()
                                    .stroke(Color.primary.opacity(0.25), lineWidth: 1)
                            )
                            .frame(width: 36, height: 32)
                    }
                }
                .buttonStyle(.plain)
                .help("設定（色・太さ）")
                .popover(isPresented: $showOptions, arrowEdge: .trailing) {
                    toolOptionsPopover
                }

                Divider()
                    .frame(width: 24)

                Button(action: onUndo) {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 15))
                        .frame(width: 36, height: 32)
                }
                .buttonStyle(.plain)
                .help("元に戻す")

                Button(action: onRedo) {
                    Image(systemName: "arrow.uturn.forward")
                        .font(.system(size: 15))
                        .frame(width: 36, height: 32)
                }
                .buttonStyle(.plain)
                .help("やり直し")
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 6)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.primary.opacity(0.1), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.12), radius: 8, x: 0, y: 3)
    }

    @ViewBuilder
    private var toolOptionsPopover: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(selectedTool.title)
                .font(.headline)

            if selectedTool == .eraser {
                Picker("消しゴムの種類", selection: $eraserMode) {
                    ForEach(EraserMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            } else if selectedTool == .lasso {
                Text("囲んだ手書き線を移動・コピーできます")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                HStack(spacing: 8) {
                    ForEach(presetColors, id: \.self) { color in
                        Button {
                            selectedColor = color
                        } label: {
                            Circle()
                                .fill(color)
                                .frame(width: 26, height: 26)
                                .overlay(
                                    Circle()
                                        .stroke(Color.accentColor, lineWidth: selectedColor == color ? 2.5 : 0)
                                        .padding(-3)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    ColorPicker("", selection: $selectedColor, supportsOpacity: false)
                        .labelsHidden()
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("太さ")
                            .font(.subheadline)
                        Spacer()
                        Text("\(Int(lineWidth)) pt")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $lineWidth, in: 1...30, step: 1)
                }
            }
        }
        .padding()
        .frame(width: 290)
        .presentationCompactAdaptation(.popover)
    }
}

// 6. 表示完了後に drawing を読み込み、内部タイルを強制更新する VC
final class CanvasViewController: UIViewController, PKCanvasViewDelegate {
    let canvasView = PKCanvasView()
    var onDrawingChange: ((Data) -> Void)?

    private(set) var currentNoteID: UUID?
    private var currentToolState: ToolState?
    private var pendingDrawing: (noteID: UUID, data: Data)?
    private var isProgrammaticUpdate = false
    private var hasAppeared = false
    private var lastLaidOutSize: CGSize = .zero

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        canvasView.translatesAutoresizingMaskIntoConstraints = false
        canvasView.drawingPolicy = .anyInput
        canvasView.backgroundColor = .systemBackground
        canvasView.delegate = self
        canvasView.contentInsetAdjustmentBehavior = .never
        canvasView.contentInset = .zero
        canvasView.contentOffset = .zero
        // スクロール自体は contentSize == bounds.size と bounces = false で抑えつつ
        // PKCanvasView 本来のタイル更新処理を有効にしておく
        canvasView.isScrollEnabled = true
        canvasView.bounces = false
        canvasView.alwaysBounceVertical = false
        canvasView.alwaysBounceHorizontal = false
        canvasView.showsVerticalScrollIndicator = false
        canvasView.showsHorizontalScrollIndicator = false
        canvasView.minimumZoomScale = 1
        canvasView.maximumZoomScale = 1

        view.addSubview(canvasView)
        NSLayoutConstraint.activate([
            canvasView.topAnchor.constraint(equalTo: view.topAnchor),
            canvasView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            canvasView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            canvasView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        hasAppeared = true
        applyPendingIfReady()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        applyPendingIfReady()

        let size = canvasView.bounds.size
        if size.width > 0, size.height > 0, size != lastLaidOutSize {
            lastLaidOutSize = size
            canvasView.contentSize = size
            canvasView.setContentOffset(.zero, animated: false)
            markSubtreeNeedsDisplay(canvasView)
        }
    }

    func applyToolIfNeeded(_ toolState: ToolState) {
        guard currentToolState != toolState else { return }
        currentToolState = toolState
        canvasView.tool = toolState.makePKTool()
    }

    func loadNoteIfNeeded(noteID: UUID, drawingData: Data) {
        guard currentNoteID != noteID else { return }
        currentNoteID = noteID
        pendingDrawing = (noteID, drawingData)
        applyPendingIfReady()
    }

    private func applyPendingIfReady() {
        guard hasAppeared,
              let pending = pendingDrawing,
              isViewLoaded,
              view.window != nil,
              canvasView.bounds.width > 0,
              canvasView.bounds.height > 0 else {
            return
        }
        pendingDrawing = nil
        applyDrawing(data: pending.data, noteID: pending.noteID)
    }

    private func applyDrawing(data: Data, noteID: UUID) {
        isProgrammaticUpdate = true
        let drawing = data.isEmpty ? PKDrawing() : ((try? PKDrawing(data: data)) ?? PKDrawing())
        lastLaidOutSize = canvasView.bounds.size
        canvasView.contentSize = canvasView.bounds.size
        canvasView.setContentOffset(.zero, animated: false)
        canvasView.drawing = drawing
        canvasView.undoManager?.removeAllActions()
        isProgrammaticUpdate = false

        print("[Load] note=\(noteID) strokes=\(drawing.strokes.count) drawingBounds=\(drawing.bounds) canvasBounds=\(canvasView.bounds) bytes=\(data.count)")

        // 表示確定後の次フレームで、回転時と同じく内部タイルの再計算を促す
        Task { @MainActor [weak self] in
            await Task.yield()
            self?.forceTileRefresh()
        }
    }

    private func forceTileRefresh() {
        guard isViewLoaded,
              view.window != nil,
              canvasView.bounds.width > 0,
              canvasView.bounds.height > 0 else { return }

        let size = canvasView.bounds.size
        lastLaidOutSize = size

        // 肉眼で見えないズーム往復（1.0 → 1.001 → 1.0）でタイル描画を強制更新する
        UIView.performWithoutAnimation {
            canvasView.maximumZoomScale = 1.001
            canvasView.setZoomScale(1.001, animated: false)
            canvasView.layoutIfNeeded()
            canvasView.setZoomScale(1.0, animated: false)
            canvasView.maximumZoomScale = 1.0
            canvasView.contentSize = size
            canvasView.setContentOffset(.zero, animated: false)
        }

        markSubtreeNeedsDisplay(canvasView)
    }

    private func markSubtreeNeedsDisplay(_ target: UIView) {
        target.setNeedsDisplay()
        target.layer.setNeedsDisplay()
        for subview in target.subviews {
            markSubtreeNeedsDisplay(subview)
        }
    }

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        guard !isProgrammaticUpdate, pendingDrawing == nil else { return }
        let data = canvasView.drawing.dataRepresentation()
        let lastBounds = canvasView.drawing.strokes.last?.renderBounds ?? .zero
        print("[Draw] strokes=\(canvasView.drawing.strokes.count) lastBounds=\(lastBounds) canvasBounds=\(canvasView.bounds) contentSize=\(canvasView.contentSize) bytes=\(data.count)")
        onDrawingChange?(data)
    }
}

struct CanvasView: UIViewControllerRepresentable {
    let noteID: UUID
    let drawingData: Data
    let toolState: ToolState
    let controller: CanvasController
    let onDrawingChange: (Data) -> Void

    func makeUIViewController(context: Context) -> CanvasViewController {
        let vc = CanvasViewController()
        vc.onDrawingChange = onDrawingChange
        vc.applyToolIfNeeded(toolState)
        vc.loadNoteIfNeeded(noteID: noteID, drawingData: drawingData)
        controller.canvasView = vc.canvasView
        return vc
    }

    func updateUIViewController(_ uiViewController: CanvasViewController, context: Context) {
        uiViewController.onDrawingChange = onDrawingChange
        controller.canvasView = uiViewController.canvasView
        uiViewController.applyToolIfNeeded(toolState)
        uiViewController.loadNoteIfNeeded(noteID: noteID, drawingData: drawingData)
    }
}

#Preview {
    ContentView()
}