package tn.sixieme.petit_animateur

import android.app.UiModeManager
import android.content.Context
import android.content.res.Configuration
import android.media.MediaPlayer
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tn.sixieme/native")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isTv" -> {
                        val ui = getSystemService(Context.UI_MODE_SERVICE) as UiModeManager
                        result.success(ui.currentModeType == Configuration.UI_MODE_TYPE_TELEVISION)
                    }
                    "chime" -> {
                        val volume = if (call.arguments == true) 0.8f else 0.35f
                        MediaPlayer.create(this, R.raw.chime)?.apply {
                            setVolume(volume, volume)
                            setOnCompletionListener { it.release() }
                            start()
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
