import SwiftUI
import PencilKit

struct ContentView: View {
    @State private var canvasView = PKCanvasView()
    @State private var toolPicker = PKToolPicker()

    var body: some View {
        CanvasView(canvasView: $canvasView, toolPicker: $toolPicker)
            .ignoresSafeArea()
    }
}

struct CanvasView: UIViewRepresentable {
    @Binding var canvasView: PKCanvasView
    @Binding var toolPicker: PKToolPicker

    func makeUIView(context: Context) -> PKCanvasView {
        // シミュレータでもマウスやトラックパッドで描けるよう .anyInput に設定
        // （実機でApple Pencil専用にする場合は .pencilOnly に変更します）
        canvasView.drawingPolicy = .anyInput
        canvasView.backgroundColor = .systemBackground

        // 画面表示後にペン・消しゴムのツールパレットを表示する
        DispatchQueue.main.async {
            toolPicker.setVisible(true, forFirstResponder: canvasView)
            toolPicker.addObserver(canvasView)
            canvasView.becomeFirstResponder()
        }

        return canvasView
    }

    func updateUIView(_ uiView: PKCanvasView, context: Context) {}
}

#Preview {
    ContentView()
}