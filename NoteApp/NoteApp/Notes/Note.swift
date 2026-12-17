import Foundation

// ノート1件分のデータ構造
struct Note: Identifiable, Codable, Hashable {
    let id: UUID
    var title: String
    var drawingData: Data
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        title: String = "新規ノート",
        drawingData: Data = Data(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.drawingData = drawingData
        self.updatedAt = updatedAt
    }
}