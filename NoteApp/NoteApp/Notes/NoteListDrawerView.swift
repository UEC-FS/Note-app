import SwiftUI

// 編集画面内のハンバーガーメニュー（スライド式ノート一覧）
struct NoteListDrawerView: View {
    let store: NoteStore
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("ノート一覧")
                    .font(.title3.weight(.bold))
                Spacer()
                Button {
                    store.addNote()
                    onClose()
                } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 18, weight: .semibold))
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("新規ノート")

                Button {
                    onClose()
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
                        onClose()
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
}