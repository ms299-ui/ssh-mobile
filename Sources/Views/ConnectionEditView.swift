import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct ConnectionEditView: View {
    @EnvironmentObject private var store: ConnectionStore
    @Environment(\.dismiss) private var dismiss

    private let original: Connection?
    @State private var draft: Connection
    @State private var portText: String
    @State private var quickCommandsText: String
    @State private var showFileImporter = false
    @State private var importError: String?

    init(connection: Connection?) {
        original = connection
        let initial = connection ?? Connection()
        _draft = State(initialValue: initial)
        _portText = State(initialValue: String(initial.port))
        _quickCommandsText = State(initialValue: initial.quickCommands.joined(separator: "\n"))
    }

    var body: some View {
        NavigationView {
            Form {
                Section("基本信息") {
                    TextField("名称（可选）", text: $draft.name)
                    TextField("主机地址", text: $draft.host)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    TextField("端口", text: $portText)
                        .keyboardType(.numberPad)
                    TextField("用户名", text: $draft.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section("认证方式") {
                    Picker("认证方式", selection: $draft.authMethod) {
                        ForEach(AuthMethod.allCases) { method in
                            Text(method.title).tag(method)
                        }
                    }
                    .pickerStyle(.segmented)

                    if draft.authMethod == .privateKey {
                        SecureField("密钥口令（私钥未加密则留空）", text: $draft.passphrase)
                        Button {
                            showFileImporter = true
                        } label: {
                            Label("从文件导入私钥", systemImage: "doc.badge.plus")
                        }
                        TextEditor(text: $draft.privateKey)
                            .font(.system(size: 12, design: .monospaced))
                            .frame(minHeight: 130)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } else {
                        SecureField("密码", text: $draft.password)
                    }
                }

                Section("快捷命令（每行一条）") {
                    TextEditor(text: $quickCommandsText)
                        .font(.system(size: 12, design: .monospaced))
                        .frame(minHeight: 110)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section {
                    Button(action: save) {
                        Text("保存")
                            .frame(maxWidth: .infinity)
                            .font(.headline)
                    }
                    .disabled(!isValid)
                }
            }
            .navigationTitle(original == nil ? "新建连接" : "编辑连接")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") {
                        dismiss()
                    }
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.item],
                allowsMultipleSelection: false,
                onCompletion: handleImport
            )
            .alert("导入失败", isPresented: Binding(
                get: { importError != nil },
                set: { newValue in
                    if !newValue {
                        importError = nil
                    }
                }
            )) {
                Button("好", role: .cancel) {}
            } message: {
                Text(importError ?? "")
            }
        }
        .navigationViewStyle(.stack)
    }

    private var parsedPort: Int? {
        guard let value = Int(portText.trimmingCharacters(in: .whitespaces)), (1...65535).contains(value) else {
            return nil
        }
        return value
    }

    private var isValid: Bool {
        let host = draft.host.trimmingCharacters(in: .whitespacesAndNewlines)
        let username = draft.username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty, !username.isEmpty, parsedPort != nil else { return false }
        switch draft.authMethod {
        case .privateKey:
            return !draft.privateKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .password:
            return !draft.password.isEmpty
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let didStart = url.startAccessingSecurityScopedResource()
            defer {
                if didStart {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            do {
                let data = try Data(contentsOf: url)
                guard let text = String(data: data, encoding: .utf8) else {
                    importError = "文件不是 UTF-8 文本"
                    return
                }
                draft.privateKey = text
            } catch {
                importError = error.localizedDescription
            }
        case .failure(let error):
            importError = error.localizedDescription
        }
    }

    private func save() {
        guard let port = parsedPort else { return }
        var connection = draft
        connection.host = connection.host.trimmingCharacters(in: .whitespacesAndNewlines)
        connection.username = connection.username.trimmingCharacters(in: .whitespacesAndNewlines)
        connection.name = connection.name.trimmingCharacters(in: .whitespacesAndNewlines)
        connection.port = port
        connection.privateKey = connection.privateKey.trimmingCharacters(in: .whitespacesAndNewlines)
        connection.quickCommands = quickCommandsText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if original == nil {
            store.add(connection)
        } else {
            store.update(connection)
        }
        dismiss()
    }
}
