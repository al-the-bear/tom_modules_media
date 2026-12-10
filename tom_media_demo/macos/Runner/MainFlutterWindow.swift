import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    // The command line reaches main(List<String> args), as on Windows and
    // Linux: `--run-checks` runs the automatic checks unattended.
    let project = FlutterDartProject()
    project.dartEntrypointArguments = Array(CommandLine.arguments.dropFirst())
    let flutterViewController = FlutterViewController(project: project)
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    FolderBookmarks.shared.register(with: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }
}

/// Security-scoped bookmarks of folders the user picked, over the channel
/// `dev.tom.media.demo/folder_bookmarks` (`lib/storage/folder_access.dart`).
///
/// The app is sandboxed: a folder picked with the dialog may be used until
/// the app ends. A bookmark made while that permission holds gives it back
/// at the next start once it is resolved and its access started.
///
/// - `bookmark {path}` answers the bookmark's bytes.
/// - `resolve {bookmark}` answers `{path, renewed?}` with the folder's
///   access started (`renewed`: a new bookmark where the old one was stale),
///   or nil when the bookmark no longer resolves or its access is refused.
/// - `stop {path}` gives up the access `resolve` started.
///
/// Every access still held is given up when the app ends.
final class FolderBookmarks {
  static let shared = FolderBookmarks()

  private var accessed: [String: URL] = [:]

  func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "dev.tom.media.demo/folder_bookmarks",
      binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "bookmark":
      guard let path = args["path"] as? String else {
        result(FlutterError(code: "args", message: "path is missing", details: nil))
        return
      }
      do {
        let data = try URL(fileURLWithPath: path, isDirectory: true).bookmarkData(
          options: [.withSecurityScope],
          includingResourceValuesForKeys: nil,
          relativeTo: nil)
        result(FlutterStandardTypedData(bytes: data))
      } catch {
        result(FlutterError(
          code: "bookmark", message: error.localizedDescription, details: nil))
      }
    case "resolve":
      guard let typed = args["bookmark"] as? FlutterStandardTypedData else {
        result(FlutterError(code: "args", message: "bookmark is missing", details: nil))
        return
      }
      var stale = false
      guard
        let url = try? URL(
          resolvingBookmarkData: typed.data,
          options: [.withSecurityScope],
          relativeTo: nil,
          bookmarkDataIsStale: &stale),
        url.startAccessingSecurityScopedResource()
      else {
        result(nil)
        return
      }
      accessed[url.path] = url
      var answer: [String: Any] = ["path": url.path]
      if stale,
        let renewed = try? url.bookmarkData(
          options: [.withSecurityScope],
          includingResourceValuesForKeys: nil,
          relativeTo: nil)
      {
        answer["renewed"] = FlutterStandardTypedData(bytes: renewed)
      }
      result(answer)
    case "stop":
      if let path = args["path"] as? String, let url = accessed.removeValue(forKey: path) {
        url.stopAccessingSecurityScopedResource()
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// Gives up every access still held.
  func stopAll() {
    for url in accessed.values {
      url.stopAccessingSecurityScopedResource()
    }
    accessed.removeAll()
  }
}
