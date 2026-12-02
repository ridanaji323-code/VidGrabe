import SwiftUI
import AVKit

struct FileItem: Identifiable {
    let id = UUID()
    let url: URL
}

struct DownloadsView: View {
    @ObservedObject private var manager = DownloadManager.shared
    @State private var urlText = ""
    @State private var message: String?
    @State private var playing: FileItem?
    @State private var sharing: FileItem?

    var body: some View {
        NavigationView {
            List {
                Section(header: Text("Direct video link")) {
                    TextField("https://example.com/video.mp4", text: $urlText)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                    HStack {
                        Button("Paste") { urlText = UIPasteboard.general.string ?? "" }
                        Spacer()
                        Button("Download") { addURL() }
                    }
                    .buttonStyle(.borderless)
                    if let message = message {
                        Text(message).font(.footnote).foregroundColor(.red)
                    }
                }

                if !manager.active.isEmpty {
                    Section(header: Text("In progress")) {
                        ForEach(manager.active) { item in
                            ActiveRow(item: item)
                        }
                    }
                }

                Section(header: Text("Files (\(manager.files.count))")) {
                    if manager.files.isEmpty {
                        Text("Nothing downloaded yet").foregroundColor(.secondary)
                    }
                    ForEach(manager.files, id: \.self) { url in
                        Button {
                            playing = FileItem(url: url)
                        } label: {
                            FileRow(url: url)
                        }
                        .swipeActions(edge: .leading) {
                            Button {
                                sharing = FileItem(url: url)
                            } label: {
                                Label("Share", systemImage: "square.and.arrow.up")
                            }
                            .tint(.blue)
                        }
                        .contextMenu {
                            Button {
                                sharing = FileItem(url: url)
                            } label: {
                                Label("Share / Save", systemImage: "square.and.arrow.up")
                            }
                            Button(role: .destructive) {
                                manager.delete(url)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                    .onDelete { offsets in
                        let targets = offsets.map { manager.files[$0] }
                        targets.forEach { manager.delete($0) }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("VidGrab")
            .sheet(item: $playing) { item in
                PlayerView(url: item.url)
            }
        }
        .navigationViewStyle(.stack)
        .sheet(item: $sharing) { item in
            ShareSheet(items: [item.url])
        }
    }

    private func addURL() {
        guard let url = DownloadManager.parse(urlText) else {
            message = "Invalid link. It must start with http:// or https://"
            return
        }
        message = nil
        manager.start(url)
        urlText = ""
    }
}

struct ActiveRow: View {
    @ObservedObject var item: ActiveDownload
    @ObservedObject private var manager = DownloadManager.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(item.displayName).lineLimit(1)
            if let error = item.error {
                Text(error).font(.footnote).foregroundColor(.red)
            } else {
                ProgressView(value: item.progress)
                Text(statusText).font(.caption).foregroundColor(.secondary)
            }
            Button(item.error == nil ? "Cancel" : "Remove") {
                manager.cancel(item)
            }
            .font(.footnote)
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 2)
    }

    private var statusText: String {
        let size = ByteCountFormatter.string(fromByteCount: item.bytes, countStyle: .file)
        return item.progress > 0 ? "\(size) • \(Int(item.progress * 100))%" : size
    }
}

struct FileRow: View {
    let url: URL

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "play.rectangle.fill")
                .font(.title2)
                .foregroundColor(.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text(url.lastPathComponent)
                    .lineLimit(2)
                    .foregroundColor(.primary)
                Text(sizeText)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    private var sizeText: String {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }
}

struct PlayerView: View {
    let url: URL
    @State private var player: AVPlayer

    init(url: URL) {
        self.url = url
        _player = State(initialValue: AVPlayer(url: url))
    }

    var body: some View {
        VideoPlayer(player: player)
            .ignoresSafeArea()
            .onAppear { player.play() }
            .onDisappear { player.pause() }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
