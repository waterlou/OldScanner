import SwiftUI
import UniformTypeIdentifiers

struct PageThumbnailView: View {
    let page: ScannedPage
    let onTap: () -> Void
    let onDelete: () -> Void

    @State private var isHovering = false

    var body: some View {
        VStack(spacing: 4) {
            ZStack(alignment: .topTrailing) {
                Image(nsImage: page.image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(height: 200)
                    .background(Color.white)
                    .cornerRadius(4)
                    .shadow(color: .black.opacity(0.1), radius: 2, y: 1)
                    .onTapGesture { onTap() }
                    .onDrag {
                        NSItemProvider(object: page.id.uuidString as NSString)
                    }

                if isHovering {
                    Button {
                        onDelete()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.red)
                            .font(.title3)
                    }
                    .buttonStyle(.borderless)
                    .padding(4)
                }
            }
            .onHover { hovering in
                isHovering = hovering
            }

            Text(page.displayLabel)
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: 200)
    }
}

struct PagePreviewView: View {
    let page: ScannedPage
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack {
            HStack {
                Text(page.displayLabel).font(.headline)
                Spacer()
                Button("Close") { dismiss() }
                    .keyboardShortcut(.escape, modifiers: [])
            }
            .padding()

            ScrollView([.horizontal, .vertical]) {
                Image(nsImage: page.image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .padding()
            }
        }
        .frame(width: 700, height: 600)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
