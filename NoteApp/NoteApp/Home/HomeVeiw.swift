import SwiftUI
import PencilKit

// ホーム画面（ノート一覧グリッド・検索・新規作成・長押しメニュー）
struct HomeView: View {
    let store: NoteStore
    let onOpenNote: (UUID) -> Void
    let onCreateNote: () -> Void

    @State private var searchText: String = ""
    @State private var renamingNote: Note?
    @State private var renameText: String = ""
    @State private var deletingNote: Note?

    private let columns = [
        GridItem(.adaptive(minimum: 180, maximum: 260), spacing: 20)
    ]

    private var filteredNotes: [Note] {
        let sorted = store.notes.sorted { $0.updatedAt > $1.updatedAt }
        let keyword = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return sorted }
        return sorted.filter {
            $0.title.localizedStandardContains(keyword)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.notes.isEmpty {
                    ContentUnavailableView {
                        Label("ノートがありません", systemImage: "note.text")
                    } description: {
                        Text("右上のボタンから最初のノートを作成しましょう")
                    } actions: {
                        Button("新規ノートを作成", action: onCreateNote)
                            .buttonStyle(.borderedProminent)
                    }
                } else if filteredNotes.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 20) {
                            ForEach(filteredNotes) { note in
                                Button {
                                    onOpenNote(note.id)
                                } label: {
                                    NoteCardView(note: note)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button {
                                        onOpenNote(note.id)
                                    } label: {
                                        Label("開く", systemImage: "doc.text")
                                    }

                                    Button {
                                        renameText = note.title
                                        renamingNote = note
                                    } label: {
                                        Label("タイトルを変更", systemImage: "pencil")
                                    }

                                    Divider()

                                    Button(role: .destructive) {
                                        deletingNote = note
                                    } label: {
                                        Label("削除", systemImage: "trash")
                                    }
                                }
                            }
                        }
                        .padding(20)
                    }
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("ノート")
            .searchable(text: $searchText, prompt: "タイトルで検索")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onCreateNote) {
                        Label("新規ノート", systemImage: "square.and.pencil")
                    }
                }
            }
            .alert(
                "タイトルを変更",
                isPresented: Binding(
                    get: { renamingNote != nil },
                    set: { if !$0 { renamingNote = nil } }
                )
            ) {
                TextField("タイトルを入力", text: $renameText)
                Button("キャンセル", role: .cancel) {
                    renamingNote = nil
                }
                Button("保存") {
                    if let target = renamingNote {
                        store.updateTitle(for: target.id, title: renameText)
                    }
                    renamingNote = nil
                }
            }
            .alert(
                "このノートを削除しますか？",
                isPresented: Binding(
                    get: { deletingNote != nil },
                    set: { if !$0 { deletingNote = nil } }
                ),
                presenting: deletingNote
            ) { target in
                Button("キャンセル", role: .cancel) {
                    deletingNote = nil
                }
                Button("削除", role: .destructive) {
                    store.deleteNote(id: target.id)
                    deletingNote = nil
                }
            } message: { target in
                Text("「\(target.title.isEmpty ? "無題のノート" : target.title)」は元に戻せません。")
            }
        }
    }
}

// ホーム画面に並ぶノート1枚分のカード
private struct NoteCardView: View {
    let note: Note
    @State private var thumbnail: UIImage?

    private var thumbnailKey: String {
        "\(note.id.uuidString)-\(note.updatedAt.timeIntervalSince1970)-\(note.drawingData.count)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                Color.white

                if let thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFit()
                        .padding(12)
                } else {
                    Image(systemName: "scribble")
                        .font(.system(size: 28))
                        .foregroundStyle(Color.gray.opacity(0.3))
                }
            }
            .aspectRatio(4 / 3, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.primary.opacity(0.1), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.06), radius: 6, x: 0, y: 2)

            VStack(alignment: .leading, spacing: 2) {
                Text(note.title.isEmpty ? "無題のノート" : note.title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(note.updatedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 4)
        }
        .contentShape(Rectangle())
        .task(id: thumbnailKey) {
            thumbnail = makeThumbnail(from: note.drawingData)
        }
    }

    @MainActor
    private func makeThumbnail(from data: Data) -> UIImage? {
        guard !data.isEmpty,
              let drawing = try? PKDrawing(data: data),
              !drawing.strokes.isEmpty,
              !drawing.bounds.isNull,
              !drawing.bounds.isEmpty else {
            return nil
        }

        let rect = drawing.bounds.insetBy(dx: -24, dy: -24)
        guard rect.width > 0, rect.height > 0,
              rect.width.isFinite, rect.height.isFinite else {
            return nil
        }

        let maxDimension = max(rect.width, rect.height)
        let scale = min(2.0, max(0.25, 600.0 / maxDimension))

        var rendered: UIImage?
        let lightTrait = UITraitCollection(userInterfaceStyle: .light)
        lightTrait.performAsCurrent {
            rendered = drawing.image(from: rect, scale: scale)
        }
        return rendered
    }
}