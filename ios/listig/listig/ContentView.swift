//
//  ContentView.swift
//  listig
//
//  Created by Axel Larsson on 2025-07-15.
//

import SwiftUI
import GRDB

struct Database {
    static let shared = Database()
    let dbQueue: DatabaseQueue
    
    private init() {
        do {
            let fileManager = FileManager.default
            let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
            let directoryURL = documentsURL.appending(path: "MyDatabase", directoryHint: .isDirectory)
            try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            let databaseURL = directoryURL.appendingPathComponent("db.sqlite")
            if fileManager.fileExists(atPath: databaseURL.path) {
                try fileManager.removeItem(at: databaseURL)
            }
            var config = Configuration()
            config.foreignKeysEnabled = true
            self.dbQueue = try DatabaseQueue(path: databaseURL.path, configuration: config)
            try migrator.migrate(dbQueue)
            try dbQueue.write { db in
                let item = Item(id: UUID().uuidString, text: "ctestitem1", completed: false)
                try item.insert(db)
                let item2 = Item(id: UUID().uuidString, text: "btestitem2", completed: true)
                try item2.insert(db)
                let item3 = Item(id: UUID().uuidString, text: "atestitem3", completed: true)
                try item3.insert(db)
            }
        } catch {
            fatalError("Failed to init db: \(error)")
        }
    }
    
    private var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("createTables") { db in
            try db.create(table: "item", withoutRowID: true) { t in
                t.column("id", .text).primaryKey()
                t.column("text", .text).notNull().check(sql: "LENGTH(text) > 0").unique()
                t.column("completed", .boolean).notNull().defaults(to: false)
                t.column("lastUpdatedAt", .datetime)
            }
        }
        migrator.registerMigration("createTriggers") { db in
            try db.execute(literal:"""
                CREATE TRIGGER update_timestamp
                AFTER UPDATE ON item
                FOR EACH ROW
                BEGIN
                    UPDATE item SET lastUpdatedAt = CURRENT_TIMESTAMP WHERE id = OLD.id;
                END;
            """)
        }
        return migrator
    }
}

struct Item: FetchableRecord, PersistableRecord, TableRecord, Encodable, Decodable, Identifiable {
    var id: String
    var text: String
    var completed: Bool = false
    var lastUpdatedAt: Date

    init(id: String, text: String, completed: Bool) {
        self.id = id
        self.text = text
        self.completed = completed
        self.lastUpdatedAt = Date()
    }
}

enum sortCols: String, CaseIterable, Identifiable {
    case lastUpdatedAt = "Last Updated"
    case text = "Alphabetical"
    
    var id: String { self.rawValue }
}

struct ContentView: SwiftUI.View {
    private var dbQueue = Database.shared.dbQueue
    @State private var loading: Bool = true
    @State private var fatalError: Error?
    @State private var items: [Item] = []
    @State private var descending: Bool = false
    @State private var sortBy: sortCols = .text
    
    var body: some SwiftUI.View {
        VStack {
            Text("Todo List").font(.largeTitle).bold()
            if loading {
                ProgressView().progressViewStyle(.circular).padding()
            } else if fatalError != nil {
                Text("Error: \(fatalError!)")
            } else {
                Menu {
                    Picker("Sort by", selection: $sortBy) {
                        ForEach(sortCols.allCases) { opt in
                            Text(opt.rawValue).tag(opt)
                        }
                    }
                    .pickerStyle(.inline)
                    Divider()
                    Picker("Order", selection: $descending) {
                        Text("Ascending").tag(false)
                        Text("Descending").tag(true)
                    }
                    .pickerStyle(.inline)
                } label: {
                    Text("Sorting options")
                }
                List(items) { item in
                    HStack {
                        if item.completed {
                            Image(systemName: "checkmark.square")
                        } else {
                            Image(systemName: "square")
                        }
                        Text(item.text)
                    }
                }.listStyle(.plain).listRowSeparator(.visible)
            }
        }
        .task {
            fetchItems()
        }
        .onChange(of: sortBy) { _, _ in
            fetchItems()
        }
        .onChange(of: descending) { _, _ in
            fetchItems()
        }
    }
    
    private func fetchItems() {
        Task {
            do {
                loading = true
                defer { loading = false }
                items = try dbQueue.read { db in
                    var request = Item.all()
                    request = if sortBy == .lastUpdatedAt, descending {
                         request.order(Column("lastUpdatedAt").desc)
                    } else if sortBy == .lastUpdatedAt, !descending {
                        request.order(Column("lastUpdatedAt").asc)
                    } else if sortBy == .text, descending {
                        request.order(Column("text").desc)
                    } else {
                        request.order(Column("text").asc)
                    }
                    return try request.fetchAll(db)
                }
            } catch {
                fatalError = error
            }
        }
    }
}

#Preview {
    ContentView()
}
