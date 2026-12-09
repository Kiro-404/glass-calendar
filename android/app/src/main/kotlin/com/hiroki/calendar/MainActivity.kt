package com.hiroki.calendar

import android.app.Activity
import android.content.Intent
import android.media.RingtoneManager
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// Hosts a small method channel ("glass_calendar/ringtone") so the Dart
/// side can open Android's own "Alarm sound" picker and read back the
/// chosen tone, instead of the app shipping (and being stuck with) a
/// single bundled sound.
class MainActivity : FlutterActivity() {
    private val channelName = "glass_calendar/ringtone"
    private val pickRequestCode = 4201
    private val cancelledFlag = "__cancelled__"
    private var pendingResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickRingtone" -> pickRingtone(call.argument<String>("current"), result)
                    "ringtoneTitle" -> ringtoneTitle(call.argument<String>("uri"), result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun pickRingtone(current: String?, result: MethodChannel.Result) {
        if (pendingResult != null) {
            result.error("busy", "A ringtone picker is already open", null)
            return
        }
        pendingResult = result
        val defaultUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
        val existing = if (!current.isNullOrEmpty()) Uri.parse(current) else defaultUri
        val intent = Intent(RingtoneManager.ACTION_RINGTONE_PICKER).apply {
            putExtra(RingtoneManager.EXTRA_RINGTONE_TYPE, RingtoneManager.TYPE_ALARM)
            putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_DEFAULT, true)
            putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_SILENT, false)
            putExtra(RingtoneManager.EXTRA_RINGTONE_DEFAULT_URI, defaultUri)
            putExtra(RingtoneManager.EXTRA_RINGTONE_EXISTING_URI, existing)
        }
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, pickRequestCode)
        } catch (e: Exception) {
            pendingResult = null
            result.error("picker_failed", e.message, null)
        }
    }

    private fun ringtoneTitle(uriString: String?, result: MethodChannel.Result) {
        if (uriString.isNullOrEmpty()) {
            result.success("Default")
            return
        }
        try {
            val ringtone = RingtoneManager.getRingtone(applicationContext, Uri.parse(uriString))
            result.success(ringtone?.getTitle(applicationContext) ?: "Default")
        } catch (e: Exception) {
            result.success("Default")
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == pickRequestCode) {
            val callback = pendingResult
            pendingResult = null
            if (resultCode != Activity.RESULT_OK) {
                // Back button / outside tap: leave whatever was chosen before.
                callback?.success(cancelledFlag)
            } else {
                val uri: Uri? = data?.getParcelableExtra(RingtoneManager.EXTRA_RINGTONE_PICKED_URI)
                // A null uri here means the person explicitly chose "Default".
                callback?.success(uri?.toString() ?: "")
            }
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }
}
