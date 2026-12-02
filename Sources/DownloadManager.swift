import Foundation
import SwiftUI

/// One running (or failed) download shown in the "In progress" list.
final class ActiveDownload: ObservableObject, Identifiable {
    let id = UUID()
    let url: URL
    let task: URLSessionDownloadTask
    @Published var progress: Double = 0
    @Published var bytes: Int64 = 0
    @Published var error: String?

    init(url: URL, task: URLSessionDownloadTask) {
        self.url = url
        self.task = task
    }

    var displayName: String {
        let name = url.lastPathComponent
        return name.isEmpty ? (url.host ?? url.absoluteString) : name
    }
}

final class DownloadManager: NSObject, ObservableObject, URLSessionDownloadDelegate {
    static let shared = DownloadManager()

    static let userAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 15_8 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/15.6 Mobile/15E148 Safari/604.1"

    @Published var active: [ActiveDownload] = []
    @Published var files: [URL] = []

    let folder: URL
    private var session: URLSession!

    private override init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        folder = docs.appendingPathComponent("Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        super.init()
        session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
        refresh()
    }

    // MARK: - Public API

    static func parse(_ text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host != nil else { return nil }
        return url
    }

    func start(_ url: URL, referer: URL? = nil) {
        var request = URLRequest(url: url)
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        if let referer = referer {
            request.setValue(referer.absoluteString, forHTTPHeaderField: "Referer")
        }
        let task = session.downloadTask(with: request)
        let item = ActiveDownload(url: url, task: task)
        DispatchQueue.main.async { self.active.append(item) }
        task.resume()
    }

    func cancel(_ item: ActiveDownload) {
        item.task.cancel()
        active.removeAll { $0.id == item.id }
    }

    func delete(_ file: URL) {
        try? FileManager.default.removeItem(at: file)
        refresh()
    }

    func refresh() {
        let list = (try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles])) ?? []
        files = list.sorted { a, b in
            let da = (try? a.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date.distantPast
            let db = (try? b.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date.distantPast
            return da > db
        }
    }

    // MARK: - URLSessionDownloadDelegate

    func urlSession(_ session: URLSession,
                    downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        let id = downloadTask.taskIdentifier
        DispatchQueue.main.async {
            guard let item = self.active.first(where: { $0.task.taskIdentifier == id }) else { return }
            item.bytes = totalBytesWritten
            if totalBytesExpectedToWrite > 0 {
                item.progress = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
            }
        }
    }

    func urlSession(_ session: URLSession,
                    downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        let id = downloadTask.taskIdentifier

        if let http = downloadTask.response as? HTTPURLResponse,
           !(200..<300).contains(http.statusCode) {
            fail(id, "Server answered HTTP \(http.statusCode)")
            return
        }

        let destination = uniqueDestination(for: downloadTask)
        do {
            try FileManager.default.moveItem(at: location, to: destination)
            DispatchQueue.main.async {
                self.active.removeAll { $0.task.taskIdentifier == id }
                self.refresh()
            }
        } catch {
            fail(id, error.localizedDescription)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error = error as NSError? else { return }
        if error.code == NSURLErrorCancelled { return }
        fail(task.taskIdentifier, error.localizedDescription)
    }

    // MARK: - Helpers

    private func fail(_ id: Int, _ message: String) {
        DispatchQueue.main.async {
            self.active.first(where: { $0.task.taskIdentifier == id })?.error = message
        }
    }

    private func uniqueDestination(for task: URLSessionDownloadTask) -> URL {
        var name = task.response?.suggestedFilename
            ?? task.originalRequest?.url?.lastPathComponent
            ?? "video"
        name = name.components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|")).joined(separator: "_")
        if name.isEmpty { name = "video" }

        var ext = (name as NSString).pathExtension
        if ext.isEmpty {
            let mime = task.response?.mimeType ?? ""
            if mime.contains("webm") {
                ext = "webm"
            } else if mime.contains("quicktime") {
                ext = "mov"
            } else {
                ext = "mp4"
            }
            name += "." + ext
        }

        let base = (name as NSString).deletingPathExtension
        var candidate = folder.appendingPathComponent(name)
        var i = 1
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(base) (\(i)).\(ext)")
            i += 1
        }
        return candidate
    }
}
