import SwiftUI
import SwiftData
import StudioKit

struct BookDetailView: View {
    @Environment(\.modelContext) private var context
    @Bindable var book: Book
    @State private var showLogSession = false

    var body: some View {
        List {
            Section {
                HStack(alignment: .top, spacing: StudioSpacing.md) {
                    CoverThumbnail(data: book.coverData)
                        .frame(width: 80, height: 116)
                    VStack(alignment: .leading, spacing: StudioSpacing.xs) {
                        Text(book.title).font(.studioTitle)
                        if !book.author.isEmpty {
                            Text(book.author).foregroundStyle(.secondary)
                        }
                        RatingView(rating: $book.rating)
                        // Feier-Moment: Sparkles springen auf, wenn das Buch abgeschlossen ist.
                        if book.status == .finished {
                            Image(systemName: "sparkles")
                                .foregroundStyle(.yellow)
                                .symbolEffect(.bounce, value: book.status)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                }
                .animation(.spring(response: 0.4, dampingFraction: 0.6), value: book.status)
            }

            Section("detail.progress") {
                if book.totalPages > 0 {
                    ProgressView(value: book.progress) {
                        Text("detail.pages \(book.currentPage) \(book.totalPages)")
                            .font(.studioCaption)
                            .contentTransition(.numericText(value: Double(book.currentPage)))
                    }
                    // Fortschrittsbalken federt bei jeder Seiten-Änderung mit.
                    .animation(.spring(response: 0.5, dampingFraction: 0.7), value: book.currentPage)
                    Stepper("detail.currentPage \(book.currentPage)",
                            value: $book.currentPage, in: 0...max(book.totalPages, 1))
                }
                Picker("addbook.status", selection: $book.status) {
                    Text("status.reading").tag(ReadingStatus.reading)
                    Text("status.want").tag(ReadingStatus.wantToRead)
                    Text("status.finished").tag(ReadingStatus.finished)
                }
                .onChange(of: book.status) { _, newValue in
                    book.dateFinished = (newValue == .finished) ? .now : nil
                }
            }

            Section("detail.sessions") {
                Button {
                    showLogSession = true
                } label: {
                    Label("detail.logSession", systemImage: "plus.circle.fill")
                }
                ForEach(book.sessions.sorted { $0.date > $1.date }) { session in
                    HStack {
                        Text(session.date, style: .date)
                        Spacer()
                        Text("detail.session.summary \(session.pagesRead) \(session.minutes)")
                            .foregroundStyle(.secondary)
                            .font(.studioCaption)
                    }
                }
            }
        }
        .navigationTitle(book.title)
        .navigationBarTitleDisplayMode(.inline)
        // Erfolgs-Haptik beim Abschließen eines Buchs.
        .sensoryFeedback(.success, trigger: book.status) { _, new in new == .finished }
        .sheet(isPresented: $showLogSession) {
            LogSessionView(book: book)
        }
    }
}

struct RatingView: View {
    @Binding var rating: Int
    var body: some View {
        HStack(spacing: 4) {
            ForEach(1...5, id: \.self) { star in
                Image(systemName: star <= rating ? "star.fill" : "star")
                    .foregroundStyle(.yellow)
                    // Sterne springen beim Bewerten — kleiner Feier-Moment.
                    .symbolEffect(.bounce, value: rating)
                    .onTapGesture {
                        rating = (rating == star) ? 0 : star
                        Haptics.selection()
                    }
            }
        }
    }
}

struct LogSessionView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let book: Book
    @State private var pages = ""
    @State private var minutes = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("session.pages", text: $pages).keyboardType(.numberPad)
                TextField("session.minutes", text: $minutes).keyboardType(.numberPad)
            }
            .navigationTitle("detail.logSession")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.save") { save() }
                }
            }
        }
    }

    private func save() {
        let pagesRead = Int(pages) ?? 0
        let session = ReadingSession(date: .now, pagesRead: pagesRead, minutes: Int(minutes) ?? 0, book: book)
        context.insert(session)
        book.currentPage = min(book.totalPages == 0 ? book.currentPage + pagesRead : book.totalPages,
                               book.currentPage + pagesRead)
        Haptics.success()
        dismiss()
    }
}
