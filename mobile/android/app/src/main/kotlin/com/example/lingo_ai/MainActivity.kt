package com.example.lingo_ai

import android.Manifest
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.concurrent.thread
import kotlin.math.min
import kotlin.math.sqrt

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "lingo_ai/ptt_recorder"
        private const val SHARE_CHANNEL = "lingo_ai/victory_share"
        private const val WIDGET_CHANNEL = "lingo_ai/home_widget"
        private const val REQ_RECORD_AUDIO = 4102
        private const val SAMPLE_RATE = 16000
    }

    private var pendingPermissionResult: MethodChannel.Result? = null
    private var audioRecord: AudioRecord? = null
    private var recordingThread: Thread? = null

    @Volatile
    private var isRecording = false

    @Volatile
    private var latestAmplitude: Double = 0.0

    private val pcmLock = Any()
    private var pcmBuffer = ByteArrayOutputStream()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasPermission" -> result.success(hasAudioPermission())
                    "requestPermission" -> {
                        if (hasAudioPermission()) {
                            result.success(true)
                        } else {
                            pendingPermissionResult?.success(false)
                            pendingPermissionResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.RECORD_AUDIO),
                                REQ_RECORD_AUDIO
                            )
                        }
                    }
                    "start" -> {
                        if (!hasAudioPermission()) {
                            result.success(false)
                        } else {
                            result.success(startPcmRecording())
                        }
                    }
                    "getAmplitude" -> result.success(latestAmplitude)
                    "stop" -> result.success(stopAndBuildWav())
                    "cancel" -> {
                        cancelRecording()
                        result.success(null)
                    }
                    "openTtsSettings" -> {
                        try {
                            val intent = Intent("com.android.settings.TTS_SETTINGS")
                            intent.flags = Intent.FLAG_ACTIVITY_NEW_TASK
                            startActivity(intent)
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveImageToGallery" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        val fileName = call.argument<String>("fileName") ?: "lingo_victory.png"
                        if (bytes == null || bytes.isEmpty()) {
                            result.success(false)
                        } else {
                            result.success(savePngToGallery(bytes, fileName))
                        }
                    }
                    "shareImage" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        val fileName = call.argument<String>("fileName") ?: "lingo_victory.png"
                        val text = call.argument<String>("text") ?: "Thành tích học tiếng Anh trên LINGO AI!"
                        if (bytes == null || bytes.isEmpty()) {
                            result.success(false)
                        } else {
                            result.success(sharePngViaSheet(bytes, fileName, text))
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WIDGET_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "updateWidget" -> {
                        val streak = call.argument<Int>("streakDays") ?: 0
                        val todayXp = call.argument<Int>("todayXp") ?: 0
                        val characterCode = call.argument<String>("characterCode") ?: "bunny_gentle"
                        val wordEn = call.argument<String>("wordEn") ?: "morning"
                        val wordVi = call.argument<String>("wordVi") ?: "buổi sáng"
                        val prefs = getSharedPreferences(
                            LingoHomeWidgetProvider.PREFS_NAME,
                            MODE_PRIVATE
                        )
                        prefs.edit()
                            .putInt(LingoHomeWidgetProvider.KEY_STREAK, streak)
                            .putInt(LingoHomeWidgetProvider.KEY_TODAY_XP, todayXp)
                            .putString(LingoHomeWidgetProvider.KEY_CHARACTER, characterCode)
                            .putString(LingoHomeWidgetProvider.KEY_WORD, wordEn)
                            .putString(LingoHomeWidgetProvider.KEY_MEANING, wordVi)
                            .apply()
                        LingoHomeWidgetProvider.updateAllWidgets(applicationContext)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun savePngToGallery(bytes: ByteArray, fileName: String): Boolean {
        return try {
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, fileName)
                put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    put(
                        MediaStore.Images.Media.RELATIVE_PATH,
                        Environment.DIRECTORY_PICTURES + "/LINGO AI"
                    )
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                }
            }
            val resolver = applicationContext.contentResolver
            val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                ?: return false
            resolver.openOutputStream(uri)?.use { out ->
                out.write(bytes)
                out.flush()
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                values.clear()
                values.put(MediaStore.Images.Media.IS_PENDING, 0)
                resolver.update(uri, values, null, null)
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun sharePngViaSheet(bytes: ByteArray, fileName: String, text: String): Boolean {
        return try {
            val dir = File(cacheDir, "shared_cards")
            if (!dir.exists()) dir.mkdirs()
            val file = File(dir, fileName)
            FileOutputStream(file).use { out ->
                out.write(bytes)
                out.flush()
            }
            val uri = FileProvider.getUriForFile(
                this,
                "${applicationContext.packageName}.fileprovider",
                file
            )
            val shareIntent = Intent(Intent.ACTION_SEND).apply {
                type = "image/png"
                putExtra(Intent.EXTRA_STREAM, uri)
                putExtra(Intent.EXTRA_TEXT, text)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(Intent.createChooser(shareIntent, "Chia sẻ thành tích LINGO AI"))
            true
        } catch (_: Exception) {
            false
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_RECORD_AUDIO) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermissionResult?.success(granted)
            pendingPermissionResult = null
        }
    }

    private fun hasAudioPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun startPcmRecording(): Boolean {
        cancelRecording()
        val minBuf = AudioRecord.getMinBufferSize(
            SAMPLE_RATE,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        ).coerceAtLeast(3200)

        val recorder = try {
            AudioRecord(
                MediaRecorder.AudioSource.MIC,
                SAMPLE_RATE,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
                minBuf * 2
            )
        } catch (_: SecurityException) {
            return false
        } catch (_: IllegalArgumentException) {
            return false
        }

        if (recorder.state != AudioRecord.STATE_INITIALIZED) {
            recorder.release()
            return false
        }

        synchronized(pcmLock) {
            pcmBuffer = ByteArrayOutputStream()
        }
        latestAmplitude = 0.0
        audioRecord = recorder
        isRecording = true
        recorder.startRecording()

        recordingThread = thread(start = true, name = "lingo_ptt_record") {
            val shortBuf = ShortArray(minBuf / 2)
            val byteBuf = ByteArray(shortBuf.size * 2)
            try {
                while (isRecording) {
                    val read = recorder.read(shortBuf, 0, shortBuf.size)
                    if (read > 0) {
                        var sumSq = 0.0
                        for (i in 0 until read) {
                            val s = shortBuf[i].toInt()
                            sumSq += s * s
                            byteBuf[i * 2] = (s and 0xFF).toByte()
                            byteBuf[i * 2 + 1] = ((s shr 8) and 0xFF).toByte()
                        }
                        val rms = sqrt(sumSq / read)
                        // Normalize speech RMS into 0.0..1.0 for live waveform animation.
                        latestAmplitude = min(1.0, (rms / 6500.0))
                        synchronized(pcmLock) {
                            // Cap RAM buffer to ~32 seconds (~1MB) for safety.
                            if (pcmBuffer.size() < SAMPLE_RATE * 2 * 32) {
                                pcmBuffer.write(byteBuf, 0, read * 2)
                            }
                        }
                    }
                }
            } finally {
                isRecording = false
                latestAmplitude = 0.0
            }
        }
        return true
    }

    private fun stopAndBuildWav(): ByteArray? {
        isRecording = false
        latestAmplitude = 0.0
        try {
            audioRecord?.stop()
        } catch (_: Exception) {
        }
        try {
            recordingThread?.join(350)
        } catch (_: InterruptedException) {
        }
        audioRecord?.release()
        audioRecord = null
        recordingThread = null

        val pcmData: ByteArray
        synchronized(pcmLock) {
            pcmData = pcmBuffer.toByteArray()
            pcmBuffer.reset()
        }
        if (pcmData.isEmpty()) return null
        return wrapPcmAsWav(pcmData, SAMPLE_RATE, 1, 16)
    }

    private fun cancelRecording() {
        isRecording = false
        latestAmplitude = 0.0
        try {
            audioRecord?.stop()
        } catch (_: Exception) {
        }
        try {
            recordingThread?.join(250)
        } catch (_: InterruptedException) {
        }
        audioRecord?.release()
        audioRecord = null
        recordingThread = null
        synchronized(pcmLock) {
            pcmBuffer.reset()
        }
    }

    private fun wrapPcmAsWav(
        pcm: ByteArray,
        sampleRate: Int,
        channels: Int,
        bitsPerSample: Int
    ): ByteArray {
        val byteRate = sampleRate * channels * bitsPerSample / 8
        val blockAlign = (channels * bitsPerSample / 8).toShort()
        val header = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN)
        header.put("RIFF".toByteArray(Charsets.US_ASCII))
        header.putInt(36 + pcm.size)
        header.put("WAVE".toByteArray(Charsets.US_ASCII))
        header.put("fmt ".toByteArray(Charsets.US_ASCII))
        header.putInt(16)
        header.putShort(1) // PCM
        header.putShort(channels.toShort())
        header.putInt(sampleRate)
        header.putInt(byteRate)
        header.putShort(blockAlign)
        header.putShort(bitsPerSample.toShort())
        header.put("data".toByteArray(Charsets.US_ASCII))
        header.putInt(pcm.size)

        val out = ByteArray(44 + pcm.size)
        System.arraycopy(header.array(), 0, out, 0, 44)
        System.arraycopy(pcm, 0, out, 44, pcm.size)
        return out
    }

    override fun onDestroy() {
        cancelRecording()
        super.onDestroy()
    }
}
