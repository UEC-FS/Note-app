import Foundation
import SwiftUI
import Observation

// ノート一覧の管理と端末への自動保存を行うクラス
@MainActor
@Observable
class NoteStore {
    var notes: [Note] = []
    var selectedNoteID: UUID?
    // 開いているタブはメモリ上で管理する
    var openNoteIDs: [UUID] = []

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
        openNote(id: newNote.id)
        save()
    }

    func openNote(id: UUID) {
        guard notes.contains(where: { $0.id == id }) else { return }
        if !openNoteIDs.contains(id) {
            openNoteIDs.append(id)
        }
        selectedNoteID = id
    }

    func closeOpenNote(id: UUID) {
        guard let index = openNoteIDs.firstIndex(of: id) else { return }
        openNoteIDs.remove(at: index)

        guard selectedNoteID == id else { return }
        selectedNoteID = openNoteIDs.isEmpty
            ? nil
            : openNoteIDs[min(index, openNoteIDs.count - 1)]
    }

    func deleteNotes(at offsets: IndexSet) {
        let deletingIDs = offsets.map { notes[$0].id }
        removeNotes(withIDs: deletingIDs)
    }

    func deleteNote(id: UUID) {
        removeNotes(withIDs: [id])
    }

    private func removeNotes(withIDs deletingIDs: [UUID]) {
        let deletingIDSet = Set(deletingIDs)
        let selectedID = selectedNoteID
        let selectedTabIndex = selectedID.flatMap { openNoteIDs.firstIndex(of: $0) }
        let selectedWasOpen = selectedTabIndex != nil

        notes.removeAll { deletingIDSet.contains($0.id) }
        openNoteIDs.removeAll { deletingIDSet.contains($0) }

        if let selectedID, deletingIDSet.contains(selectedID) {
            if openNoteIDs.isEmpty {
                selectedNoteID = selectedWasOpen ? nil : notes.first?.id
            } else {
                selectedNoteID = openNoteIDs[min(selectedTabIndex ?? 0, openNoteIDs.count - 1)]
            }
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