import SwiftUI
import SwiftData
import UIKit
import StudioKit

/// Tab 2 — Backjournal als Grid-Galerie. Free: max. 10 Brote gesamt (FreeLimit);
/// Bearbeiten/Löschen bleibt immer frei.
struct BakeListView: View {
    @Environment(\.modelContext) private var context
    @Environment(SubscriptionManager.self) private var subs
    @Query(sort: \Bake.date, order: .reverse) private var bakes: [Bake]

    @State private var showAdd = false
    @State private var editing: Bake?
    @State private var showPaywall = false

    private let columns = [
        GridItem(.flexible(), spacing: StudioSpacing.sm),
        GridItem(.flexible(), spacing: StudioSpacing.sm)
    ]

    var body: some View {
        NavigationStack {
            Group {
                if bakes.isEmpty {
                    ContentUnavailableView {
                        Label("bake.empty.title", systemImage: "birthday.cake")
                    } description: {
                        Text("bake.empty.subtitle")
                    } actions: {
                        Button("bake.empty.cta") { addTapped() }
                            .buttonStyle(.studio)
                            .accessibilityIdentifier("bake.empty.cta")
                    }
                } else {
                    ScrollView {
                        if !subs.isPro, bakes.count >= FreeLimit.maxBakesFree - 2 {
                            limitHint
                        }
                        LazyVGrid(columns: columns, spacing: StudioSpacing.sm) {
                            ForEach(bakes) { bake in
                                Button {
                                    editing = bake
                                } label: {
                                    BakeCell(bake: bake)
                                }
                                .buttonStyle(.plain)
                                // a11y-ID auf dem Button, nie auf dem Karten-Container.
                                .accessibilityIdentifier("bake.row")
                            }
                        }
                        .padding(.horizontal, StudioSpacing.md)
                        .padding(.bottom, StudioSpacing.xl)
                    }
                }
            }
            .navigationTitle("tab.bakes")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        addTapped()
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityIdentifier("bake.list.add")
                    .accessibilityLabel(Text("bake.add.title"))
                }
            }
            // Gratisversion: Werbestreifen unter der Galerie, nie hinter Paywall oder Formular.
            .crumbStrip(suppressed: showPaywall || showAdd || editing != nil)
        }
        .sheet(isPresented: $showAdd) {
            AddEditBakeView(bake: nil)
        }
        .sheet(item: $editing) { bake in
            AddEditBakeView(bake: bake)
        }
        .paywall(isPresented: $showPaywall)
    }

    private var limitHint: some View {
        Text("bake.freeLimit.hint \(bakes.count) \(FreeLimit.maxBakesFree)")
            .font(.studioCaption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, StudioSpacing.md)
            .padding(.top, StudioSpacing.xs)
    }

    private func addTapped() {
        if FreeLimit.blocksNewBake(totalBakeCount: bakes.count), !subs.isPro {
            showPaywall = true
        } else {
            showAdd = true
        }
    }
}

/// Galerie-Zelle: Foto (oder Platzhalter) + Titel + Sterne.
private struct BakeCell: View {
    let bake: Bake

    var body: some View {
        VStack(alignment: .leading, spacing: StudioSpacing.xs) {
            ZStack {
                if let data = bake.photoData, let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Rectangle()
                        .fill(Color.studioSecondaryBackground)
                    Image(systemName: "birthday.cake")
                        .font(.largeTitle)
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(height: 140)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))

            Text(verbatim: bake.title)
                .font(.studioHeadline)
                .lineLimit(1)
            HStack(spacing: 2) {
                ForEach(1...5, id: \.self) { star in
                    Image(systemName: star <= bake.rating ? "star.fill" : "star")
                        .font(.caption2)
                        .foregroundStyle(star <= bake.rating ? Color.yellow : Color.secondary)
                }
                Spacer()
                Text(bake.date.formatted(date: .abbreviated, time: .omitted))
                    .font(.studioCaption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.bottom, StudioSpacing.xs)
        .accessibilityElement(children: .combine)
    }
}
