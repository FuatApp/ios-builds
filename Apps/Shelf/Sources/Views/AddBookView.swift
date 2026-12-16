import SwiftUI
import SwiftData
import StudioKit

struct AddBookView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var author = ""
    @State private var totalPages = ""
    @State private var isbn = ""
    @State private var status: ReadingStatus = .reading
    @State private var showScanner = false

    private var canSave: Bool { !title.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        showScanner = true
                    } label: {
                        Label("addbook.scan", systemImage: "barcode.viewfinder")
                    }
                    if !isbn.isEmpty {
                        LabeledContent("addbook.isbn", value: isbn)
                    }
                }

                Section("addbook.details") {
                    TextField("addbook.title", text: $title)
                    TextField("addbook.author", text: $author)
                    TextField("addbook.pages", text: $totalPages)
                        .keyboardType(.numberPad)
                }

                Section {
                    Picker("addbook.status", selection: $status) {
                        Text("status.reading").tag(ReadingStatus.reading)
                        Text("status.want").tag(ReadingStatus.wantToRead)
                        Text("status.finished").tag(ReadingStatus.finished)
                    }
                }
            }
            .navigationTitle("addbook.title.nav")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.save") { save() }.disabled(!canSave)
                }
            }
            .sheet(isPresented: $showScanner) {
                ScannerContainer(onScan: { code in
                    isbn = code
                    showScanner = false
                }, onCancel: {
                    showScanner = false
                })
            }
        }
    }

    private func save() {
        let book = Book(
            title: title.trimmingCharacters(in: .whitespaces),
            author: author.trimmingCharacters(in: .whitespaces),
            totalPages: Int(totalPages) ?? 0,
            isbn: isbn.isEmpty ? nil : isbn,
            status: status,
            dateAdded: .now
        )
        if status == .finished { book.dateFinished = .now }
        context.insert(book)
        Haptics.success()
        dismiss()
    }
}
