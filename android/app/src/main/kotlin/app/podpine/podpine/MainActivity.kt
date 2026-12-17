package app.podpine.podpine

import com.ryanheise.audioservice.AudioServiceActivity
import android.Manifest
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.content.pm.PackageManager
import android.os.BatteryManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.os.StatFs
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.nio.ByteOrder
import kotlin.math.log10
import kotlin.math.roundToInt

class MainActivity : AudioServiceActivity() {
    /** The Dart call waiting on the notification permission prompt. */
    private var pendingNotificationResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "app.podpine.podpine/notifications",
        ).setMethodCallHandler { call, result ->
            if (call.method != "request") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
                checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED
            ) {
                result.success(true)
                return@setMethodCallHandler
            }
            if (pendingNotificationResult != null) {
                result.success(false)
                return@setMethodCallHandler
            }
            pendingNotificationResult = result
            requestPermissions(
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                NOTIFICATION_PERMISSION_REQUEST,
            )
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "app.podpine.podpine/storage",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "availableBytes" -> result.success(StatFs(filesDir.absolutePath).availableBytes)
                "isCharging" -> {
                    val battery = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
                    val status = battery?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
                    result.success(
                        status == BatteryManager.BATTERY_STATUS_CHARGING ||
                            status == BatteryManager.BATTERY_STATUS_FULL
                    )
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "app.podpine.podpine/audio",
        ).setMethodCallHandler { call, result ->
            if (call.method != "scanLevels") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val path = call.argument<String>("path")
            if (path == null) {
                result.error("bad_arguments", "path", null)
                return@setMethodCallHandler
            }
            val main = Handler(Looper.getMainLooper())
            // Decoding an hour of audio takes a few seconds; keep it off the
            // main thread and below playback's priority.
            Thread {
                Process.setThreadPriority(Process.THREAD_PRIORITY_BACKGROUND)
                try {
                    val levels = AudioLevelScanner.scan(path)
                    main.post { result.success(levels) }
                } catch (error: Exception) {
                    main.post { result.error("scan_failed", error.message, null) }
                }
            }.start()
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != NOTIFICATION_PERMISSION_REQUEST) return
        val granted = grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED
        pendingNotificationResult?.success(granted)
        pendingNotificationResult = null
    }

    private companion object {
        const val NOTIFICATION_PERMISSION_REQUEST = 4101
    }
}

/**
 * Reads a local audio file's loudness for silence skipping: one byte per
 * 10 ms, the level in dBFS plus 100, clamped to 0..100. Channels are mixed
 * together.
 */
object AudioLevelScanner {
    private const val TIMEOUT_US = 10_000L

    fun scan(path: String): ByteArray {
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            extractor.setDataSource(path)
            var format: MediaFormat? = null
            for (index in 0 until extractor.trackCount) {
                val candidate = extractor.getTrackFormat(index)
                if (candidate.getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true) {
                    extractor.selectTrack(index)
                    format = candidate
                    break
                }
            }
            val input = format ?: throw IllegalStateException("No audio track")
            val decoder = MediaCodec.createDecoderByType(input.getString(MediaFormat.KEY_MIME)!!)
            codec = decoder
            decoder.configure(input, null, null, 0)
            decoder.start()

            var sampleRate = input.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            var channels = input.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            var encoding = AudioFormat.ENCODING_PCM_16BIT
            var samplesPerFrame = sampleRate / 100 * channels
            val levels = ByteArrayOutputStream()
            var sumOfSquares = 0.0
            var count = 0
            val info = MediaCodec.BufferInfo()
            var inputDone = false
            var outputDone = false

            while (!outputDone) {
                if (!inputDone) {
                    val inputIndex = decoder.dequeueInputBuffer(TIMEOUT_US)
                    if (inputIndex >= 0) {
                        val buffer = decoder.getInputBuffer(inputIndex)!!
                        val size = extractor.readSampleData(buffer, 0)
                        if (size < 0) {
                            decoder.queueInputBuffer(
                                inputIndex, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM,
                            )
                            inputDone = true
                        } else {
                            decoder.queueInputBuffer(inputIndex, 0, size, extractor.sampleTime, 0)
                            extractor.advance()
                        }
                    }
                }
                val outputIndex = decoder.dequeueOutputBuffer(info, TIMEOUT_US)
                when {
                    outputIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                        val output = decoder.outputFormat
                        sampleRate = output.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                        channels = output.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                        if (output.containsKey(MediaFormat.KEY_PCM_ENCODING)) {
                            encoding = output.getInteger(MediaFormat.KEY_PCM_ENCODING)
                        }
                        samplesPerFrame = sampleRate / 100 * channels
                    }
                    outputIndex >= 0 -> {
                        val buffer = decoder.getOutputBuffer(outputIndex)!!
                        buffer.position(info.offset)
                        buffer.limit(info.offset + info.size)
                        buffer.order(ByteOrder.nativeOrder())
                        if (encoding == AudioFormat.ENCODING_PCM_FLOAT) {
                            val samples = buffer.asFloatBuffer()
                            while (samples.hasRemaining()) {
                                val value = samples.get().toDouble()
                                sumOfSquares += value * value
                                if (++count >= samplesPerFrame) {
                                    levels.write(level(sumOfSquares / count))
                                    sumOfSquares = 0.0
                                    count = 0
                                }
                            }
                        } else {
                            val samples = buffer.asShortBuffer()
                            while (samples.hasRemaining()) {
                                val value = samples.get() / 32768.0
                                sumOfSquares += value * value
                                if (++count >= samplesPerFrame) {
                                    levels.write(level(sumOfSquares / count))
                                    sumOfSquares = 0.0
                                    count = 0
                                }
                            }
                        }
                        decoder.releaseOutputBuffer(outputIndex, false)
                        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) {
                            outputDone = true
                        }
                    }
                }
            }
            if (count > 0) levels.write(level(sumOfSquares / count))
            return levels.toByteArray()
        } finally {
            try {
                codec?.stop()
            } catch (ignored: Exception) {
            }
            codec?.release()
            extractor.release()
        }
    }

    private fun level(meanSquare: Double): Int {
        if (meanSquare <= 0) return 0
        return (10 * log10(meanSquare) + 100).roundToInt().coerceIn(0, 100)
    }
}
