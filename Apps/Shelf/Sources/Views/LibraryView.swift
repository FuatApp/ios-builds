import SwiftUI
import SwiftData
import StudioKit
import UIKit   // UIImage(data:) wird namentlich verwendet.

struct LibraryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Book.dateAdded, order: .reverse) private var books: [Book]
    @State private var showAdd = false

    private var currentlyReading: [Book] { books.filter { $0.status == .reading } }
    private var finished: [Book] { books.filter { $0.status == .finished } }
    private var wantToRead: [Book] { books.filter { $0.status == .wantToRead } }

    var body: some View {
        NavigationStack {
            Group {
                if books.isEmpty {
                    ContentUnavailableView {
                        Label("library.empty.title", systemImage: "books.vertical")
                    } description: {
                        Text("library.empty.message")
                    } actions: {
                        Button("library.add") { showAdd = true }
                            .buttonStyle(.studio)
                            .frame(maxWidth: 260)
                    }
                } else {
                    List {
                        section("library.section.reading", currentlyReading)
                        section("library.section.want", wantToRead)
                        section("library.section.finished", finished)
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { MarginStrip(paused: showAdd) }
            .navigationTitle("tab.library")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAdd = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $showAdd) { AddBookView() }
        }
    }

    @ViewBuilder
    private func section(_ titleKey: LocalizedStringKey, _ items: [Book]) -> some View {
        if !items.isEmpty {
            Section(titleKey) {
                ForEach(items) { book in
                    NavigationLink {
                        BookDetailView(book: book)
                    } label: {
                        BookRow(book: book)
                    }
                }
                .onDelete { offsets in
                    for index in offsets { context.delete(items[index]) }
                }
            }
        }
    }
}

struct BookRow: View {
    let book: Book
    var body: some View {
        HStack(spacing: StudioSpacing.md) {
            CoverThumbnail(data: book.coverData)
            VStack(alignment: .leading, spacing: 2) {
                Text(book.title).font(.studioHeadline).lineLimit(2)
                if !book.author.isEmpty {
                    Text(book.author).font(.studioCaption).foregroundStyle(.secondary)
                }
                if book.status == .reading && book.totalPages > 0 {
                    ProgressView(value: book.progress).tint(.accentColor)
                        // Fortschritt federt nach einer Lesesession sichtbar nach.
                        .animation(.spring(response: 0.5, dampingFraction: 0.7), value: book.progress)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

struct CoverThumbnail: View {
    let data: Data?
    var body: some View {
        Group {
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.studioSecondaryBackground)
                    .overlay { Image(systemName: "book.closed").foregroundStyle(.secondary) }
            }
        }
        .frame(width: 44, height: 64)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}
