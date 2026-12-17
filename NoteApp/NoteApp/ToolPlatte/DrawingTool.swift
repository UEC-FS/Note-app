import SwiftUI
import PencilKit

// カスタムツールリスト用の定義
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
    var eraserMode: EraserMode = .bitmap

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
            if eraserMode == .bitmap {
                return PKEraserTool(.bitmap, width: width)
            } else {
                return PKEraserTool(.vector)
            }
        case .lasso:
            return PKLassoTool()
        }
    }
}