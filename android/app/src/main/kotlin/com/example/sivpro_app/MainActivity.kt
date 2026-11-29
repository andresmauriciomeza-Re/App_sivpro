package com.example.sivpro_app

import android.media.AudioAttributes
import android.media.AudioManager
import android.media.Ringtone
import android.media.RingtoneManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var tonoCampana: Ringtone? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sivpro/campana_notificaciones")
            .setMethodCallHandler { call, result ->
                if (call.method != "sonar") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val audio = getSystemService(AUDIO_SERVICE) as AudioManager
                if (audio.ringerMode == AudioManager.RINGER_MODE_NORMAL &&
                    audio.getStreamVolume(AudioManager.STREAM_NOTIFICATION) > 0
                ) {
                    val uri = RingtoneManager.getActualDefaultRingtoneUri(
                        this, RingtoneManager.TYPE_NOTIFICATION
                    )
                    if (uri != null) {
                        tonoCampana?.stop()
                        tonoCampana = RingtoneManager.getRingtone(this, uri)?.apply {
                            audioAttributes = AudioAttributes.Builder()
                                .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                                .build()
                            play()
                        }
                    }
                }
                result.success(null)
            }
    }

    override fun onPause() {
        tonoCampana?.stop()
        tonoCampana = null
        super.onPause()
    }
}
