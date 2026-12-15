import SwiftUI
import StudioKit
import UIKit

/// Horizontale Foto-Galerie im Detail-Screen: `TabView(.page)` der Beleg-Fotos,
/// Tap → Vollbild mit einfachem Zoom. Fehlende Bilddateien zeigen einen Platzhalter — nie Crash.
struct PhotoGalleryView: View {
    let item: PurchaseItem
    var onAddPhoto: () -> Void

    @State private var fullscreenPhoto: ReceiptPhoto?

    private var sortedPhotos: [ReceiptPhoto] {
        item.photos.sorted { $0.createdAt < $1.createdAt }
    }

    var body: some View {
        Group {
            if sortedPhotos.isEmpty {
                emptyPlaceholder
            } else {
                TabView {
                    ForEach(sortedPhotos) { photo in
                        photoView(photo)
                            .onTapGesture { fullscreenPhoto = photo }
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: sortedPhotos.count > 1 ? .always : .never))
                .frame(height: 260)
                .fullScreenCover(item: $fullscreenPhoto) { photo in
                    FullscreenPhotoView(itemID: item.id, photo: photo)
                }
            }
        }
    }

    @ViewBuilder
    private func photoView(_ photo: ReceiptPhoto) -> some View {
        if let image = ReceiptImageStore.load(itemID: item.id, fileName: photo.fileName) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity)
                .padding(.bottom, StudioSpacing.md)
        } else {
            missingPlaceholder
        }
    }

    private var missingPlaceholder: some View {
        VStack(spacing: StudioSpacing.sm) {
            Image(systemName: "photo.badge.exclamationmark")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("photo.missing")
                .font(.studioCaption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyPlaceholder: some View {
        VStack(spacing: StudioSpacing.sm) {
            Image(systemName: "doc.text.image")
                .font(.system(size: 36))
                .foregroundStyle(.secondary)
            Button("detail.addPhoto") { onAddPhoto() }
                .font(.studioCaption.weight(.semibold))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, StudioSpacing.lg)
        .background(Color.studioSecondaryBackground)
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
    }
}

/// Vollbild-Ansicht mit einfachem MagnifyGesture-Zoom.
struct FullscreenPhotoView: View {
    let itemID: UUID
    let photo: ReceiptPhoto

    @Environment(\.dismiss) private var dismiss
    @State private var zoomScale: CGFloat = 1
    @GestureState private var magnification: CGFloat = 1

    var body: some View {
        NavigationStack {
            Group {
                if let image = ReceiptImageStore.load(itemID: itemID, fileName: photo.fileName) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .scaleEffect(zoomScale * magnification)
                        .gesture(
                            MagnifyGesture()
                                .updating($magnification) { value, state, _ in
                                    state = value.magnification
                                }
                                .onEnded { value in
                                    zoomScale = min(max(zoomScale * value.magnification, 1), 5)
                                }
                        )
                } else {
                    VStack(spacing: StudioSpacing.sm) {
                        Image(systemName: "photo.badge.exclamationmark")
                            .font(.system(size: 48))
                            .foregroundStyle(.secondary)
                        Text("photo.missing")
                            .font(.studioCaption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.opacity(0.9).ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.done") { dismiss() }
                }
            }
        }
    }
}
