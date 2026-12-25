import Foundation
import SwiftUI
import Citadel
import NIOCore

struct OutputEntry: Identifiable {
    enum Kind: Equatable {
        case command
        case stdout
        case stderr
        case info
        case error
    }

    let id = UUID()
    let kind: Kind
    var text: String
}

enum ConnectionStatus: Equatable {
    case idle
    case connecting
    case connected
    case disconnected
    case failed(String)

    var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }

    var isConnecting: Bool {
        if case .connecting = self { return true }
        return false
    }

    var label: String {
        switch self {
        case .idle:
            return "未连接"
        case .connecting:
            return "连接中…"
        case .connected:
            return "已连接"
        case .disconnected:
            return "已断开"
        case .failed(let message):
            return "连接失败：\(message)"
        }
    }
}

@MainActor
final class TerminalViewModel: ObservableObject {
    @Published var entries: [OutputEntry] = []
    @Published var status: ConnectionStatus = .idle
    @Published var input: String = ""
    @Published var isRunningCommand = false
    @Published var history: [String] = []
    @Published var scrollTick = 0

    let connection: Connection
    let quickCommands: [String]

    private var client: SSHClient?
    private var connectTask: Task<Void, Never>?
    private var commandTask: Task<Void, Never>?
    private var totalCharacters = 0
    private let maxCharacters = 200_000
    private let historyKey: String

    init(connection: Connection) {
        self.connection = connection
        self.quickCommands = connection.quickCommands
        self.historyKey = "command-history-\(connection.id.uuidString)"
        self.history = UserDefaults.standard.stringArray(forKey: historyKey) ?? []
    }

    func connectIfNeeded() {
        guard client == nil, !status.isConnecting else { return }
        connect()
    }

    func connect() {
        connectTask?.cancel()
        commandTask?.cancel()
        isRunningCommand = false
        let previous = client
        client = nil
        if let previous = previous {
            Task { try? await previous.close() }
        }

        let host = connection.host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty else {
            status = .failed("主机地址为空")
            append(.error, "请先在连接设置中填写主机地址")
            return
        }
        guard (1...65535).contains(connection.port) else {
            status = .failed("端口无效")
            append(.error, "端口必须在 1 到 65535 之间")
            return
        }

        status = .connecting
        append(.info, "正在连接 \(connection.endpoint) …")

        connectTask = Task { [weak self] in
            guard let self = self else { return }
            do {
                let auth = try SSHKeyParser.authenticationMethod(for: self.connection)
                var settings = SSHClientSettings(
                    host: host,
                    port: self.connection.port,
                    authenticationMethod: { auth },
                    hostKeyValidator: .acceptAnything()
                )
                settings.connectTimeout = .seconds(15)
                let connected = try await SSHClient.connect(to: settings)
                if Task.isCancelled {
                    try? await connected.close()
                    return
                }
                connected.onDisconnect { [weak self] in
                    Task { @MainActor in
                        self?.handleUnexpectedDisconnect()
                    }
                }
                self.client = connected
                self.status = .connected
                self.append(.info, "已连接 \(self.connection.endpoint)")
            } catch {
                if Task.isCancelled { return }
                let message = SSHErrorDescriber.describe(error)
                self.status = .failed(message)
                self.append(.error, "连接失败：\(message)")
            }
        }
    }

    func disconnect() {
        connectTask?.cancel()
        commandTask?.cancel()
        isRunningCommand = false
        let current = client
        client = nil
        if status.isConnected || status.isConnecting {
            status = .disconnected
            append(.info, "已断开连接")
        }
        if let current = current {
            Task { try? await current.close() }
        }
    }

    func reconnect() {
        disconnect()
        status = .idle
        connect()
    }

    func handleForeground() {
        guard let current = client else { return }
        if !current.isConnected {
            client = nil
            isRunningCommand = false
            status = .disconnected
            append(.info, "连接已断开")
        }
    }

    func run(_ rawCommand: String) {
        let command = rawCommand.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !command.isEmpty else { return }
        guard let current = client, status.isConnected else {
            append(.error, "尚未连接，无法执行命令")
            return
        }
        guard !isRunningCommand else {
            append(.info, "上一条命令仍在执行，请先点击停止")
            return
        }

        append(.command, "$ \(command)")
        recordHistory(command)
        input = ""
        isRunningCommand = true

        commandTask = Task { [weak self] in
            guard let self = self else { return }
            do {
                let stream = try await current.executeCommandStream(command)
                for try await chunk in stream {
                    switch chunk {
                    case .stdout(let buffer):
                        let text = String(buffer: buffer)
                        if !text.isEmpty {
                            self.append(.stdout, text)
                        }
                    case .stderr(let buffer):
                        let text = String(buffer: buffer)
                        if !text.isEmpty {
                            self.append(.stderr, text)
                        }
                    }
                }
                self.append(.info, "— 命令结束 —")
            } catch is CancellationError {
                self.append(.info, "— 已停止 —")
            } catch let error as SSHClient.CommandFailed {
                self.append(.info, "— 退出码 \(error.exitCode) —")
            } catch {
                self.append(.error, "执行失败：\(SSHErrorDescriber.describe(error))")
            }
            self.isRunningCommand = false
        }
    }

    func stopCommand() {
        commandTask?.cancel()
    }

    func clearOutput() {
        entries.removeAll()
        totalCharacters = 0
        scrollTick &+= 1
    }

    private func handleUnexpectedDisconnect() {
        guard client != nil else { return }
        client = nil
        isRunningCommand = false
        status = .disconnected
        append(.info, "连接已断开")
    }

    private func recordHistory(_ command: String) {
        history.removeAll { $0 == command }
        history.insert(command, at: 0)
        if history.count > 50 {
            history = Array(history.prefix(50))
        }
        UserDefaults.standard.set(history, forKey: historyKey)
    }

    private func append(_ kind: OutputEntry.Kind, _ text: String) {
        if kind == .stdout || kind == .stderr, let last = entries.last, last.kind == kind {
            entries[entries.count - 1].text += text
        } else {
            entries.append(OutputEntry(kind: kind, text: text))
        }
        totalCharacters += text.count
        trimIfNeeded()
        scrollTick &+= 1
    }

    private func trimIfNeeded() {
        while totalCharacters > maxCharacters, entries.count > 1 {
            let removed = entries.removeFirst()
            totalCharacters -= removed.text.count
        }
    }
}
