import Cocoa
import FlutterMacOS

/// The clipboard with HTML as well as plain text, for editor_flutter's
/// RichClipboard (Flutter's own clipboard only carries plain text).
public class EditorFlutterPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "editor_flutter/clipboard", binaryMessenger: registrar.messenger)
    registrar.addMethodCallDelegate(EditorFlutterPlugin(), channel: channel)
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
