import Foundation

// ノート内の1ページ分のデータ構造
struct NotePage: Identifiable, Codable, Hashable {
    let id: UUID
    var drawingData: Data

    init(id: UUID = UUID(), drawingData: Data = Data()) {
        self.id = id
        self.drawingData = drawingData
    }
}

// ノート1件分のデータ構造（複数ページ対応）
struct Note: Identifiable, Codable, Hashable {
    let id: UUID
    var title: String
    var pages: [NotePage]
    var updatedAt: Date

    // HomeView のサムネイル表示用（1ページ目を代表として返す）
    var drawingData: Data {
        pages.first?.drawingData ?? Data()
    }

    init(
        id: UUID = UUID(),
        title: String = "新規ノート",
        pages: [NotePage] = [NotePage()],
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.pages = pages.isEmpty ? [NotePage()] : pages
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, pages, drawingData, updatedAt
    }

    // 旧形式（drawingData のみ保存された notes.json）を1ページ構成として読み込む
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)

        if let decodedPages = try container.decodeIfPresent([NotePage].self, forKey: .pages),
           !decodedPages.isEmpty {
            pages = decodedPages
        } else {
            let legacyData = try container.decodeIfPresent(Data.self, forKey: .drawingData) ?? Data()
            pages = [NotePage(drawingData: legacyData)]
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(pages, forKey: .pages)
        try container.encode(updatedAt, forKey: .updatedAt)
    }
}