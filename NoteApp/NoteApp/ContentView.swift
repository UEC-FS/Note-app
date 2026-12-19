import SwiftUI

private enum AppScreen: Equatable {
    case home
    case editing
}

// アプリ全体の司令塔（「ホーム画面 ⇄ 編集画面」を切り替え）
struct ContentView: View {
    @State private var store = NoteStore()
    @State private var currentScreen: AppScreen = .home

    var body: some View {
        Group {
            switch currentScreen {
            case .home:
                HomeView(
                    store: store,
                    onOpenNote: { noteID in
                        store.selectedNoteID = noteID
                        withAnimation(.easeInOut(duration: 0.2)) {
                            currentScreen = .editing
                        }
                    },
                    onCreateNote: {
                        store.addNote()
                        withAnimation(.easeInOut(duration: 0.2)) {
                            currentScreen = .editing
                        }
                    }
                )
            case .editing:
                NoteEditorView(
                    store: store,
                    onBackToHome: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            currentScreen = .home
                        }
                    }
                )
            }
        }
    }
}

#Preview {
    ContentView()
}