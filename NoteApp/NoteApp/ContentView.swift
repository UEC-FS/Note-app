import SwiftUI

// アプリ全体の司令塔（将来「ホーム画面 ⇄ 編集画面」を切り替える）
struct ContentView: View {
    @State private var store = NoteStore()

    var body: some View {
        NoteEditorView(store: store)
    }
}

#Preview {
    ContentView()
}