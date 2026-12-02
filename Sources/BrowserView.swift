import SwiftUI
import WebKit

/// Owns the WKWebView and collects direct video URLs that pages load.
final class BrowserModel: NSObject, ObservableObject, WKNavigationDelegate, WKScriptMessageHandler {
    @Published var address = "https://www.google.com"
    @Published var found: [URL] = []
    @Published var canGoBack = false
    @Published var isLoading = false

    let webView: WKWebView

    override init() {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true

        let controller = WKUserContentController()
        controller.addUserScript(
            WKUserScript(source: BrowserModel.sniffer,
                         injectionTime: .atDocumentStart,
                         forMainFrameOnly: false))
        config.userContentController = controller

        webView = WKWebView(frame: .zero, configuration: config)
        super.init()

        controller.add(self, name: "media")
        webView.navigationDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        load(address)
    }

    func load(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }

        var url: URL?
        if t.hasPrefix("http://") || t.hasPrefix("https://") {
            url = URL(string: t)
        } else if t.contains(".") && !t.contains(" ") {
            url = URL(string: "https://" + t)
        }
        if url == nil {
            var comps = URLComponents(string: "https://www.google.com/search")!
            comps.queryItems = [URLQueryItem(name: "q", value: t)]
            url = comps.url
        }
        if let url = url {
            webView.load(URLRequest(url: url))
        }
    }

    // MARK: WKNavigationDelegate

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        isLoading = true
        found.removeAll()
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        sync()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoading = false
        sync()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        isLoading = false
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        isLoading = false
    }

    private func sync() {
        canGoBack = webView.canGoBack
        if let url = webView.url {
            address = url.absoluteString
        }
    }

    // MARK: WKScriptMessageHandler

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard let string = message.body as? String, let url = URL(string: string) else { return }
        let lower = string.lowercased()
        // Streaming playlists are not plain files, so they are skipped.
        if lower.contains(".m3u8") || lower.contains(".mpd") { return }
        if !found.contains(url) {
            found.append(url)
        }
    }

    // JavaScript injected into every page/frame: reports <video>/<source> URLs
    // and XHR/fetch requests that point to plain video files.
    static let sniffer = #"""
    (function () {
      if (window.__vgInstalled) return;
      window.__vgInstalled = true;

      function post(u) {
        try {
          if (!u || typeof u !== 'string') return;
          var abs = new URL(u, location.href).href;
          if (/^https?:/i.test(abs)) {
            window.webkit.messageHandlers.media.postMessage(abs);
          }
        } catch (e) {}
      }

      var FILE = /\.(mp4|m4v|mov|webm)(\?|#|$)/i;
      function check(u) {
        try { if (typeof u === 'string' && FILE.test(u)) post(u); } catch (e) {}
      }

      function scan() {
        document.querySelectorAll('video, audio, source').forEach(function (el) {
          post(el.currentSrc || el.src);
        });
      }

      var open = XMLHttpRequest.prototype.open;
      XMLHttpRequest.prototype.open = function (m, u) {
        check(u);
        return open.apply(this, arguments);
      };

      var f = window.fetch;
      if (f) {
        window.fetch = function (input) {
          try { check(typeof input === 'string' ? input : input.url); } catch (e) {}
          return f.apply(this, arguments);
        };
      }

      setInterval(scan, 1500);
    })();
    """#
}

struct WebContainer: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

struct BrowserView: View {
    @StateObject private var model = BrowserModel()
    @State private var showFound = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    model.webView.goBack()
                } label: {
                    Image(systemName: "chevron.left")
                }
                .disabled(!model.canGoBack)

                TextField("Search or enter address", text: $model.address, onCommit: {
                    model.load(model.address)
                })
                .textFieldStyle(.roundedBorder)
                .keyboardType(.webSearch)
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)

                Button {
                    if model.isLoading {
                        model.webView.stopLoading()
                    } else {
                        model.webView.reload()
                    }
                } label: {
                    Image(systemName: model.isLoading ? "xmark" : "arrow.clockwise")
                }
            }
            .padding(8)

            WebContainer(webView: model.webView)
        }
        .overlay(alignment: .bottomTrailing) {
            if !model.found.isEmpty {
                Button {
                    showFound = true
                } label: {
                    Label("\(model.found.count)", systemImage: "arrow.down.circle.fill")
                        .font(.headline)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(Color.accentColor)
                        .foregroundColor(.white)
                        .clipShape(Capsule())
                }
                .padding(16)
            }
        }
        .sheet(isPresented: $showFound) {
            FoundSheet(model: model)
        }
    }
}

struct FoundSheet: View {
    @ObservedObject var model: BrowserModel
    @Environment(\.dismiss) private var dismiss
    @State private var started = Set<URL>()

    var body: some View {
        NavigationView {
            List(model.found, id: \.self) { url in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(url.lastPathComponent.isEmpty ? "video" : url.lastPathComponent)
                            .lineLimit(1)
                        Text(url.host ?? "")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button(started.contains(url) ? "Added" : "Download") {
                        DownloadManager.shared.start(url, referer: model.webView.url)
                        started.insert(url)
                    }
                    .buttonStyle(.borderless)
                    .disabled(started.contains(url))
                }
            }
            .navigationTitle("Videos found")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
