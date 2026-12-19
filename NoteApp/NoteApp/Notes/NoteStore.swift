import Foundation
import SwiftUI
import Observation

// ノート一覧の管理と端末への自動保存を行うクラス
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

    func deleteNote(id: UUID) {
        notes.removeAll { $0.id == id }
        if selectedNoteID == id {
            selectedNoteID = notes.first?.id
        }
        save()
    }

    @discardableResult
    func addPage(to noteID: UUID) -> Int? {
        guard let index = notes.firstIndex(where: { $0.id == noteID }) else { return nil }
        notes[index].pages.append(NotePage())
        notes[index].updatedAt = Date()
        save()
        return notes[index].pages.count - 1
    }

    func updateDrawing(for noteID: UUID, pageID: UUID, data: Data) {
        guard let noteIndex = notes.firstIndex(where: { $0.id == noteID }),
              let pageIndex = notes[noteIndex].pages.firstIndex(where: { $0.id == pageID }) else {
            return
        }
        notes[noteIndex].pages[pageIndex].drawingData = data
        notes[noteIndex].updatedAt = Date()
        save()
    }

    // 互換用（1ページ目を更新）
    func updateDrawing(for id: UUID, data: Data) {
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return }
        if notes[index].pages.isEmpty {
            notes[index].pages = [NotePage()]
        }
        notes[index].pages[0].drawingData = data
        notes[index].updatedAt = Date()
        save()
    }

    func updateTitle(for id: UUID, title: String) {
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[index].title = title
        notes[index].updatedAt = Date()
        save()
    }

    // JSON形式で保存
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