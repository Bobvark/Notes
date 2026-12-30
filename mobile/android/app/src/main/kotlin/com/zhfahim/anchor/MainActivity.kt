package com.zhfahim.anchor

import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.net.Uri
import android.os.Build
import android.os.Bundle
import com.zhfahim.anchor.appearance.AppearancePlugin
import com.zhfahim.anchor.language.LanguageSettingsPlugin
import com.zhfahim.anchor.photos.PhotoConverterPlugin
import com.zhfahim.anchor.share.ShareFolderPlugin
import com.zhfahim.anchor.textmenu.TextMenuFlutterActivity
import com.zhfahim.anchor.widget.WidgetStore
import com.zhfahim.anchor.widget.WidgetsPlugin
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : TextMenuFlutterActivity() {
    private var lastConfiguration: Configuration? = null
    private var markupChannel: MethodChannel? = null
    private var pendingMarkupPath: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // A widget's link opens once. Android brings back a killed app, or one reopened from Recents, with the
        // intent that first started it, which would start that recording or new note again.
        val isRestored = savedInstanceState != null || (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0
        if (isRestored && intent.action == HomeWidgetLaunchIntent.HOME_WIDGET_LAUNCH_ACTION) {
            intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER).setClass(this, MainActivity::class.java)
        }
        super.onCreate(savedInstanceState)
        lastConfiguration = Configuration(resources.configuration)
        preferFastestRefreshRate()
        if (!isRestored) {
            handleMarkupIntent(intent)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleMarkupIntent(intent)
    }

    override fun onResume() {
        super.onResume()
        AppearancePlugin.restore(this)
    }

    // Widgets draw their words and, before Android 12, their colors when they update.
    override fun onConfigurationChanged(newConfig: Configuration) {
        val changes = lastConfiguration?.diff(newConfig) ?: 0
        lastConfiguration = Configuration(newConfig)
        super.onConfigurationChanged(newConfig)
        if (changes and (ActivityInfo.CONFIG_LOCALE or ActivityInfo.CONFIG_UI_MODE) != 0) WidgetStore.reload(this)
    }

    // SystemNavigator.pop moves the app to the background.
    override fun popSystemNavigator(): Boolean = moveTaskToBack(true)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.plugins.add(PhotoConverterPlugin())
        flutterEngine.plugins.add(LanguageSettingsPlugin())
        flutterEngine.plugins.add(AppearancePlugin())
        flutterEngine.plugins.add(ShareFolderPlugin(listens = true))
        flutterEngine.plugins.add(WidgetsPlugin())

        markupChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "anchor/markup_intent",
        ).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "takePending") {
                    val pending = pendingMarkupPath
                    pendingMarkupPath = null
                    result.success(pending)
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    private fun handleMarkupIntent(intent: Intent?) {
        if (intent == null) return
        val action = intent.action
        if (action != Intent.ACTION_SEND && action != Intent.ACTION_VIEW) return
        val uri: Uri? = if (action == Intent.ACTION_SEND) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
            } else {
                @Suppress("DEPRECATION")
                intent.getParcelableExtra(Intent.EXTRA_STREAM)
            }
        } else {
            intent.data
        }
        if (uri == null) return

        val copiedPath = copyIncomingImage(uri) ?: return
        val channel = markupChannel
        if (channel != null) {
            channel.invokeMethod("onImage", copiedPath)
        } else {
            pendingMarkupPath = copiedPath
        }
    }

    private fun copyIncomingImage(uri: Uri): String? {
        return try {
            val outFile = File(cacheDir, "markup_intent_${System.currentTimeMillis()}.png")
            contentResolver.openInputStream(uri)?.use { input ->
                outFile.outputStream().use { output ->
                    input.copyTo(output)
                }
            } ?: return null
            if (outFile.length() == 0L) {
                outFile.delete()
                return null
            }
            outFile.absolutePath
        } catch (_: Exception) {
            null
        }
    }

    private fun preferFastestRefreshRate() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        @Suppress("DEPRECATION")
        val display = (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) display else windowManager.defaultDisplay)
            ?: return
        val current = display.mode
        val fastest = display.supportedModes
            .filter { it.physicalWidth == current.physicalWidth && it.physicalHeight == current.physicalHeight }
            .maxByOrNull { it.refreshRate } ?: return
        window.attributes = window.attributes.apply { preferredDisplayModeId = fastest.modeId }
    }
}
