import SwiftUI

@MainActor
struct TerminalView: View {
    @StateObject private var viewModel: TerminalViewModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var showHistory = false

    init(connection: Connection) {
        _viewModel = StateObject(wrappedValue: TerminalViewModel(connection: connection))
    }

    var body: some View {
        VStack(spacing: 0) {
            statusBar
            outputView
            Divider()
            quickCommandsBar
            inputBar
        }
        .background(Color(.systemBackground))
        .navigationTitle(viewModel.connection.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    if viewModel.status.isConnected {
                        Button {
                            viewModel.disconnect()
                        } label: {
                            Label("断开连接", systemImage: "bolt.slash")
                        }
                    } else {
                        Button {
                            viewModel.reconnect()
                        } label: {
                            Label("连接", systemImage: "bolt")
                        }
                    }
                    Button {
                        viewModel.reconnect()
                    } label: {
                        Label("重新连接", systemImage: "arrow.clockwise")
                    }
                    Button {
                        viewModel.clearOutput()
                    } label: {
                        Label("清空屏幕", systemImage: "trash")
                    }
                    Button {
                        showHistory = true
                    } label: {
                        Label("命令历史", systemImage: "clock")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .onAppear {
            viewModel.connectIfNeeded()
        }
        .onDisappear {
            viewModel.disconnect()
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                viewModel.handleForeground()
            }
        }
        .sheet(isPresented: $showHistory) {
            CommandHistoryView(history: viewModel.history) { command in
                viewModel.input = command
                showHistory = false
            }
        }
    }

    private var statusBar: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)
            Text(viewModel.status.label)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(viewModel.connection.endpoint)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(.secondarySystemBackground))
    }

    private var statusColor: Color {
        switch viewModel.status {
        case .idle:
            return .gray
        case .connecting:
            return .orange
        case .connected:
            return .green
        case .disconnected:
            return .gray
        case .failed:
            return .red
        }
    }

    private var outputView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 3) {
                    ForEach(viewModel.entries) { entry in
                        Text(entry.text)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundColor(color(for: entry.kind))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                            .id(entry.id)
                    }
                    Color.clear
                        .frame(height: 1)
                        .id("bottom")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .onChange(of: viewModel.scrollTick) { _ in
                proxy.scrollTo("bottom", anchor: .bottom)
            }
        }
    }

    private func color(for kind: OutputEntry.Kind) -> Color {
        switch kind {
        case .command:
            return .accentColor
        case .stdout:
            return .primary
        case .stderr:
            return .orange
        case .info:
            return .secondary
        case .error:
            return .red
        }
    }

    private var quickCommandsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(viewModel.quickCommands, id: \.self) { command in
                    Button {
                        viewModel.run(command)
                    } label: {
                        Text(command)
                            .font(.system(size: 12, design: .monospaced))
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color(.secondarySystemBackground))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(!viewModel.status.isConnected || viewModel.isRunningCommand)
                    .opacity(viewModel.status.isConnected && !viewModel.isRunningCommand ? 1 : 0.4)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            Text("$")
                .font(.system(size: 15, weight: .bold, design: .monospaced))
                .foregroundColor(.secondary)
            TextField("输入命令…", text: $viewModel.input)
                .font(.system(size: 14, design: .monospaced))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.send)
                .onSubmit {
                    viewModel.run(viewModel.input)
                }
            if viewModel.isRunningCommand {
                Button {
                    viewModel.stopCommand()
                } label: {
                    Image(systemName: "stop.circle.fill")
                        .font(.system(size: 24))
                        .foregroundColor(.red)
                }
            } else {
                Button {
                    viewModel.run(viewModel.input)
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 24))
                        .foregroundColor(canSend ? .accentColor : .gray)
                }
                .disabled(!canSend)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(.secondarySystemBackground))
    }

    private var canSend: Bool {
        viewModel.status.isConnected && !viewModel.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

struct CommandHistoryView: View {
    let history: [String]
    let onSelect: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            List {
                if history.isEmpty {
                    Text("暂无历史记录")
                        .foregroundColor(.secondary)
                } else {
                    ForEach(history, id: \.self) { command in
                        Button {
                            onSelect(command)
                        } label: {
                            Text(command)
                                .font(.system(.footnote, design: .monospaced))
                                .foregroundColor(.primary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
            .navigationTitle("命令历史")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") {
                        dismiss()
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}
