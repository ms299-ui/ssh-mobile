import SwiftUI

@MainActor
struct ConnectionListView: View {
    @EnvironmentObject private var store: ConnectionStore
    @State private var isCreating = false
    @State private var editingConnection: Connection?

    var body: some View {
        NavigationView {
            List {
                ForEach(store.connections) { connection in
                    NavigationLink(destination: TerminalView(connection: connection)) {
                        ConnectionRow(connection: connection)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            store.delete(id: connection.id)
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                        Button {
                            editingConnection = connection
                        } label: {
                            Label("编辑", systemImage: "pencil")
                        }
                        .tint(.blue)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("SSH 连接")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        isCreating = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .overlay(emptyState)
            .sheet(isPresented: $isCreating) {
                ConnectionEditView(connection: nil)
            }
            .sheet(item: $editingConnection) { connection in
                ConnectionEditView(connection: connection)
            }
        }
        .navigationViewStyle(.stack)
    }

    @ViewBuilder
    private var emptyState: some View {
        if store.connections.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "terminal")
                    .font(.system(size: 44))
                    .foregroundColor(.secondary)
                Text("还没有连接")
                    .font(.headline)
                Text("点击右上角 + 添加服务器")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            .padding()
        }
    }
}

struct ConnectionRow: View {
    let connection: Connection

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "server.rack")
                .font(.system(size: 18))
                .foregroundColor(.accentColor)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(connection.displayName)
                    .font(.body)
                    .lineLimit(1)
                Text(connection.endpoint)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            Text(connection.authMethod.title)
                .font(.caption2)
                .foregroundColor(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color(.secondarySystemBackground))
                .clipShape(Capsule())
        }
        .padding(.vertical, 2)
    }
}
