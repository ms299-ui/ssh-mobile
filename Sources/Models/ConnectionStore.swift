import Foundation
import SwiftUI

final class ConnectionStore: ObservableObject {
    @Published var connections: [Connection] = [] {
        didSet { save() }
    }

    private let fileURL: URL
    private var isLoading = false

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let directory = base.appendingPathComponent("SSHMobile", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        fileURL = directory.appendingPathComponent("connections.json")
        load()
    }

    func connection(withID id: UUID) -> Connection? {
        connections.first { $0.id == id }
    }

    func add(_ connection: Connection) {
        connections.append(connection)
    }

    func update(_ connection: Connection) {
        guard let index = connections.firstIndex(where: { $0.id == connection.id }) else { return }
        connections[index] = connection
    }

    func delete(id: UUID) {
        connections.removeAll { $0.id == id }
    }

    func delete(at offsets: IndexSet) {
        connections.remove(atOffsets: offsets)
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let decoded = try? decoder.decode([Connection].self, from: data) else { return }
        isLoading = true
        connections = decoded
        isLoading = false
    }

    private func save() {
        guard !isLoading else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(connections) else { return }
        try? data.write(to: fileURL, options: [.atomic, .completeFileProtection])
    }
}
