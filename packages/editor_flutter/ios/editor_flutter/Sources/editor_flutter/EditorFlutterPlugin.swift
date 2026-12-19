import Flutter
import UIKit

/// The clipboard with HTML as well as plain text, for editor_flutter's
/// RichClipboard (Flutter's own clipboard only carries plain text).
public class EditorFlutterPlugin: NSObject, FlutterPlugin {
  private static let html = "public.html"
  private static let text = "public.utf8-plain-text"
  private static let webArchive = "com.apple.webarchive"
  private static let rtfTypes = ["public.rtf", "com.apple.flat-rtfd"]

  /// The clipboard's formatted text as HTML: HTML itself, else the page
  /// inside a web archive (Safari, Mail), else RTF converted by the system
  /// (Notes, Pages).
  static func readHtml(_ pasteboard: UIPasteboard) -> String? {
    if let data = pasteboard.data(forPasteboardType: html),
      let string = String(data: data, encoding: .utf8)
    {
      return string
    }
    if let data = pasteboard.data(forPasteboardType: webArchive),
      let string = htmlFromWebArchive(data)
    {
      return string
    }
    for type in rtfTypes {
      if let data = pasteboard.data(forPasteboardType: type),
        let string = htmlFromRtf(data, rtfd: type.hasSuffix("rtfd"))
      {
        return string
      }
    }
    return nil
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "editor_flutter/clipboard", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(EditorFlutterPlugin(), channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let pasteboard = UIPasteboard.general
    switch call.method {
    case "write":
      let args = call.arguments as? [String: Any] ?? [:]
      var item: [String: Any] = [Self.text: args["text"] as? String ?? ""]
      if let html = args["html"] as? String, !html.isEmpty {
        item[Self.html] = html
      }
      pasteboard.setItems([item])
      result(nil)
    case "read":
      result(["text": pasteboard.string, "html": Self.readHtml(pasteboard)])
    default:
      result(FlutterMethodNotImplemented)
    }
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
