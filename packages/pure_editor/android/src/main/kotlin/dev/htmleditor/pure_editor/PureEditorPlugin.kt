package dev.htmleditor.pure_editor

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result

/**
 * The clipboard with HTML as well as plain text, for pure_editor's
 * RichClipboard (Flutter's own clipboard only carries plain text).
 */
class PureEditorPlugin :
    FlutterPlugin,
    MethodCallHandler {
    private lateinit var channel: MethodChannel
    private lateinit var context: Context

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "pure_editor/clipboard")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
    }

    override fun onMethodCall(
        call: MethodCall,
        result: Result,
    ) {
        val clipboard =
            context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        when (call.method) {
            "write" -> {
                val text = call.argument<String>("text") ?: ""
                val html = call.argument<String>("html")
                clipboard.setPrimaryClip(
                    if (html.isNullOrEmpty()) {
                        ClipData.newPlainText("text", text)
                    } else {
                        ClipData.newHtmlText("text", text, html)
                    },
                )
                result.success(null)
            }
            "read" -> {
                val item = clipboard.primaryClip?.takeIf { it.itemCount > 0 }?.getItemAt(0)
                result.success(
                    mapOf(
                        "text" to item?.coerceToText(context)?.toString(),
                        "html" to item?.htmlText,
                    ),
                )
            }
            else -> result.notImplemented()
        }
    }
}
