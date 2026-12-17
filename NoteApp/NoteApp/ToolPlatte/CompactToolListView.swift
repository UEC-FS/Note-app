import SwiftUI

// コンパクトなアイコンリスト型ツールバー
struct CompactToolListView: View {
    @Binding var selectedTool: DrawingTool
    @Binding var selectedColor: Color
    @Binding var lineWidth: CGFloat
    @Binding var eraserMode: EraserMode
    @Binding var isExpanded: Bool
    @Binding var showOptions: Bool
    let onUndo: () -> Void
    let onRedo: () -> Void

    private let presetColors: [Color] = [.black, .blue, .red, .green, .orange, .purple]

    var body: some View {
        VStack(spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isExpanded.toggle()
                }
            } label: {
                Image(systemName: isExpanded ? "chevron.right" : "pencil.tip.crop.circle")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 36, height: 32)
            }
            .buttonStyle(.plain)
            .help(isExpanded ? "ツールリストを閉じる" : "ツールリストを開く")

            if isExpanded {
                Divider()
                    .frame(width: 24)

                ForEach(DrawingTool.allCases) { tool in
                    Button {
                        if selectedTool == tool && tool != .lasso {
                            showOptions.toggle()
                        } else {
                            selectedTool = tool
                        }
                    } label: {
                        Image(systemName: tool.systemImage)
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(selectedTool == tool ? Color.white : Color.primary)
                            .frame(width: 36, height: 36)
                            .background(
                                Circle()
                                    .fill(selectedTool == tool ? Color.accentColor : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                    .help(tool.title)
                }

                Divider()
                    .frame(width: 24)

                Button {
                    showOptions.toggle()
                } label: {
                    if selectedTool == .eraser {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 15))
                            .frame(width: 36, height: 32)
                    } else {
                        Circle()
                            .fill(selectedColor)
                            .frame(width: 22, height: 22)
                            .overlay(
                                Circle()
                                    .stroke(Color.primary.opacity(0.25), lineWidth: 1)
                            )
                            .frame(width: 36, height: 32)
                    }
                }
                .buttonStyle(.plain)
                .help("設定（色・太さ）")
                .popover(isPresented: $showOptions, arrowEdge: .trailing) {
                    toolOptionsPopover
                }

                Divider()
                    .frame(width: 24)

                Button(action: onUndo) {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 15))
                        .frame(width: 36, height: 32)
                }
                .buttonStyle(.plain)
                .help("元に戻す")

                Button(action: onRedo) {
                    Image(systemName: "arrow.uturn.forward")
                        .font(.system(size: 15))
                        .frame(width: 36, height: 32)
                }
                .buttonStyle(.plain)
                .help("やり直し")
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 6)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.primary.opacity(0.1), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.12), radius: 8, x: 0, y: 3)
    }

    @ViewBuilder
    private var toolOptionsPopover: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(selectedTool.title)
                .font(.headline)

if selectedTool == .eraser {
                Picker("消しゴムの種類", selection: $eraserMode) {
                    ForEach(EraserMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                if eraserMode == .bitmap {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("太さ")
                                .font(.subheadline)
                            Spacer()
                            Text("\(Int(lineWidth)) pt")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $lineWidth, in: 4...60, step: 1)

                        // 消しゴムサイズの目安プレビュー
                        Circle()
                            .fill(Color.primary.opacity(0.08))
                            .overlay(
                                Circle()
                                    .stroke(Color.primary.opacity(0.4), lineWidth: 1)
                            )
                            .frame(width: lineWidth, height: lineWidth)
                            .frame(maxWidth: .infinity, minHeight: 60)
                    }
                } else {
                    Text("触れた線（一筆書き）を丸ごと消します")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else if selectedTool == .lasso {
                Text("囲んだ手書き線を移動・コピーできます")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                HStack(spacing: 8) {
                    ForEach(presetColors, id: \.self) { color in
                        Button {
                            selectedColor = color
                        } label: {
                            Circle()
                                .fill(color)
                                .frame(width: 26, height: 26)
                                .overlay(
                                    Circle()
                                        .stroke(Color.accentColor, lineWidth: selectedColor == color ? 2.5 : 0)
                                        .padding(-3)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    ColorPicker("", selection: $selectedColor, supportsOpacity: false)
                        .labelsHidden()
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("太さ")
                            .font(.subheadline)
                        Spacer()
                        Text("\(Int(lineWidth)) pt")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $lineWidth, in: 1...30, step: 1)
                }
            }
        }
        .padding()
        .frame(width: 290)
        .presentationCompactAdaptation(.popover)
    }
}