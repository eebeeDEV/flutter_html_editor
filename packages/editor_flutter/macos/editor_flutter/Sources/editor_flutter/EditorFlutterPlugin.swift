import Cocoa
import FlutterMacOS

/// The clipboard with HTML as well as plain text, for editor_flutter's
/// RichClipboard (Flutter's own clipboard only carries plain text), and
/// files dropped on the app (see FileDropHandler).
public class EditorFlutterPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "editor_flutter/clipboard", binaryMessenger: registrar.messenger)
    registrar.addMethodCallDelegate(EditorFlutterPlugin(), channel: channel)
    let drops = FlutterMethodChannel(
      name: "editor_flutter/drop", binaryMessenger: registrar.messenger)
    let dropHandler = FileDropHandler(registrar: registrar, channel: drops)
    drops.setMethodCallHandler(dropHandler.handle)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let pasteboard = NSPasteboard.general
    switch call.method {
    case "write":
      let args = call.arguments as? [String: Any] ?? [:]
      pasteboard.clearContents()
      pasteboard.setString(args["text"] as? String ?? "", forType: .string)
      if let html = args["html"] as? String, !html.isEmpty {
        pasteboard.setString(html, forType: .html)
      }
      result(nil)
    case "read":
      result([
        "text": pasteboard.string(forType: .string),
        "html": Self.readHtml(pasteboard),
      ])
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// The clipboard's formatted text as HTML: HTML itself, else the page
  /// inside a web archive (Safari, Mail), else RTF converted by the system
  /// (TextEdit, Notes, Pages).
  static func readHtml(_ pasteboard: NSPasteboard) -> String? {
    if let html = pasteboard.string(forType: .html) { return html }
    let webArchive = NSPasteboard.PasteboardType("com.apple.webarchive")
    if let data = pasteboard.data(forType: webArchive),
      let html = htmlFromWebArchive(data)
    {
      return html
    }
    for (type, rtfd) in [(NSPasteboard.PasteboardType.rtf, false), (.rtfd, true)] {
      if let data = pasteboard.data(forType: type),
        let html = htmlFromRtf(data, rtfd: rtfd)
      {
        return html
      }
    }
    return nil
  }
}

/// The main page of a web archive (a property list), as text.
func htmlFromWebArchive(_ data: Data) -> String? {
  guard
    let plist = try? PropertyListSerialization.propertyList(from: data, format: nil)
      as? [String: Any],
    let main = plist["WebMainResource"] as? [String: Any],
    let bytes = main["WebResourceData"] as? Data
  else { return nil }
  let encoding = (main["WebResourceTextEncodingName"] as? String)?.lowercased()
  if encoding == "utf-16" || encoding == "utf-16le" {
    return String(data: bytes, encoding: .utf16)
  }
  return String(data: bytes, encoding: .utf8)
    ?? String(data: bytes, encoding: .isoLatin1)
}

/// RTF (or RTFD) converted to HTML by the system's text system.
func htmlFromRtf(_ data: Data, rtfd: Bool) -> String? {
  let type: NSAttributedString.DocumentType = rtfd ? .rtfd : .rtf
  guard
    let text = try? NSAttributedString(
      data: data, options: [.documentType: type], documentAttributes: nil),
    let html = try? text.data(
      from: NSRange(location: 0, length: text.length),
      documentAttributes: [.documentType: NSAttributedString.DocumentType.html])
  else { return nil }
  return String(data: html, encoding: .utf8)
}

/// Files dragged onto the Flutter view from other apps (Finder, a browser)
/// and dropped, for editor_flutter's EditorView: reported on the
/// "editor_flutter/drop" channel while Dart has asked for them.
class FileDropHandler {
  init(registrar: FlutterPluginRegistrar, channel: FlutterMethodChannel) {
    self.registrar = registrar
    self.channel = channel
  }

  private weak var registrar: FlutterPluginRegistrar?
  private let channel: FlutterMethodChannel
  private var target: FileDropView?

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "start":
      if target == nil, let view = registrar?.view {
        let target = FileDropView(frame: view.bounds, channel: channel)
        target.autoresizingMask = [.width, .height]
        view.addSubview(target)
        self.target = target
      }
      result(nil)
    case "stop":
      target?.removeFromSuperview()
      target = nil
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

/// A transparent view over the Flutter view that takes dragged files.
/// Mouse events go through it to Flutter (see hitTest).
class FileDropView: NSView {
  init(frame: NSRect, channel: FlutterMethodChannel) {
    self.channel = channel
    super.init(frame: frame)
    registerForDraggedTypes([.fileURL, .png, .tiff])
  }

  required init?(coder: NSCoder) { nil }

  private let channel: FlutterMethodChannel

  /// Files larger than this aren't read (the editor takes up to 10 MB).
  static let maxBytes = 20 * 1024 * 1024

  // Clicks, scrolling and the pointer belong to Flutter. Drags find their
  // destination by the types a view registered, not by hitTest.
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    draggingUpdated(sender)
  }

  override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
    guard Self.carriesFiles(sender.draggingPasteboard) else { return [] }
    channel.invokeMethod("over", arguments: position(sender))
    return .copy
  }

  override func draggingExited(_ sender: NSDraggingInfo?) {
    channel.invokeMethod("left", arguments: nil)
  }

  override func draggingEnded(_ sender: NSDraggingInfo) {
    channel.invokeMethod("left", arguments: nil)
  }

  override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    let files = Self.files(sender.draggingPasteboard)
    guard !files.isEmpty else { return false }
    var arguments = position(sender)
    arguments["files"] = files
    channel.invokeMethod("drop", arguments: arguments)
    return true
  }

  /// Where the drag is, in Flutter's logical pixels from the view's top
  /// left.
  private func position(_ sender: NSDraggingInfo) -> [String: Any] {
    let point = convert(sender.draggingLocation, from: nil)
    return ["x": point.x, "y": isFlipped ? point.y : bounds.height - point.y]
  }

  static func carriesFiles(_ pasteboard: NSPasteboard) -> Bool {
    pasteboard.canReadObject(
      forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
      || pasteboard.availableType(from: [.png, .tiff]) != nil
  }

  /// The dropped files' names and bytes; a picture dragged from a browser
  /// or another app's window, when no file comes with it.
  static func files(_ pasteboard: NSPasteboard) -> [[String: Any]] {
    let urls =
      pasteboard.readObjects(
        forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
      as? [URL] ?? []
    var files: [[String: Any]] = []
    for url in urls {
      let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
      guard size <= maxBytes, let data = try? Data(contentsOf: url) else { continue }
      files.append([
        "name": url.lastPathComponent,
        "bytes": FlutterStandardTypedData(bytes: data),
      ])
    }
    if files.isEmpty {
      let png =
        pasteboard.data(forType: .png)
        ?? pasteboard.data(forType: .tiff).flatMap {
          NSBitmapImageRep(data: $0)?.representation(using: .png, properties: [:])
        }
      if let png, png.count <= maxBytes {
        files.append(["name": "image.png", "bytes": FlutterStandardTypedData(bytes: png)])
      }
    }
    return files
  }
}
