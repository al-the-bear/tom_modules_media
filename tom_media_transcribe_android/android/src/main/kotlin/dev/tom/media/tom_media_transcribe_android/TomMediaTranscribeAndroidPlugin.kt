package dev.tom.media.tom_media_transcribe_android

import android.annotation.TargetApi
import android.content.Context
import android.content.Intent
import android.media.AudioFormat
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.speech.RecognitionListener
import android.speech.RecognitionSupport
import android.speech.RecognitionSupportCallback
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.Executors

/**
 * Android's SpeechRecognizer over a file (Android 13 and later), on the device only.
 *
 * The Dart side streams the sound in: `begin` opens a file of 16 kHz mono 16-bit
 * samples, `append` writes to it, `finish` hands it to the on-device recognizer as
 * EXTRA_AUDIO_SOURCE in a segmented session and answers every utterance; `abort`
 * stops it. The recognizer is the on-device one, and only for a language whose
 * on-device pack is installed: never the network service.
 */
// Every call that needs Android 13 is behind the version check in support().
@TargetApi(Build.VERSION_CODES.TIRAMISU)
class TomMediaTranscribeAndroidPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private val main = Handler(Looper.getMainLooper())
    private val files = HashMap<Int, Pair<File, FileOutputStream>>()
    private val running = HashMap<Int, SpeechRecognizer>()
    private var next = 0

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "tom_media_transcribe_android")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        for (r in running.values) r.destroy()
        running.clear()
        for ((file, out) in files.values) {
            out.close()
            file.delete()
        }
        files.clear()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "capabilities" -> support(call.argument<String>("locale") ?: "en-US") { answer ->
                result.success(answer)
            }
            "begin" -> begin(result)
            "append" -> append(call, result)
            "finish" -> finish(call, result)
            "abort" -> {
                abort(call.argument<Int>("id") ?: -1)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /**
     * Whether the on-device recognizer can take a file in [locale] here: Android 13,
     * an on-device recognizer, and its pack for the language installed.
     */
    private fun support(locale: String, answer: (Map<String, Any>) -> Unit) {
        fun no(code: String, reason: String) =
            answer(mapOf("available" to false, "code" to code, "reason" to reason))
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            no("unavailable", "Recognizing speech from a file needs Android 13 or later.")
            return
        }
        if (!SpeechRecognizer.isOnDeviceRecognitionAvailable(context)) {
            no("unavailable", "This device has no on-device speech recognizer; " +
                "the network service is not used.")
            return
        }
        val recognizer = SpeechRecognizer.createOnDeviceSpeechRecognizer(context)
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, locale)
        }
        var answered = false
        fun once(map: Map<String, Any>) {
            if (answered) return
            answered = true
            recognizer.destroy()
            answer(map)
        }
        recognizer.checkRecognitionSupport(
            intent,
            Executors.newSingleThreadExecutor(),
            object : RecognitionSupportCallback {
                override fun onSupportResult(support: RecognitionSupport) {
                    main.post {
                        val installed = support.installedOnDeviceLanguages
                        val tag = locale.lowercase()
                        val language = tag.substringBefore('-').substringBefore('_')
                        val has = installed.any {
                            val l = it.lowercase()
                            l == tag || l.substringBefore('-') == language
                        }
                        when {
                            has -> once(mapOf("available" to true))
                            support.supportedOnDeviceLanguages.any {
                                it.lowercase().substringBefore('-') == language
                            } -> once(mapOf("available" to false, "code" to "unavailable",
                                "reason" to "The on-device speech pack for $locale is not " +
                                    "installed; it can be downloaded in the system's settings."))
                            else -> once(mapOf("available" to false, "code" to "unsupported",
                                "reason" to "The on-device recognizer does not support $locale."))
                        }
                    }
                }

                override fun onError(error: Int) {
                    main.post {
                        once(mapOf("available" to false, "code" to "unavailable",
                            "reason" to "The on-device recognizer cannot say what it " +
                                "supports (${errorText(error)})."))
                    }
                }
            },
        )
        main.postDelayed({
            once(mapOf("available" to false, "code" to "unavailable",
                "reason" to "The on-device recognizer did not say within 30 s whether its " +
                    "pack for $locale is installed; without it, recognition is refused."))
        }, 30_000)
    }

    private fun begin(result: MethodChannel.Result) {
        val id = next++
        val file = File.createTempFile("tom_media_transcribe_", ".pcm", context.cacheDir)
        files[id] = Pair(file, FileOutputStream(file))
        result.success(id)
    }

    private fun append(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<Int>("id") ?: -1
        val out = files[id]?.second
        val samples = call.argument<FloatArray>("samples")
        if (out == null || samples == null) {
            result.error("failed", "No sound is being written.", null)
            return
        }
        val bytes = ByteBuffer.allocate(samples.size * 2).order(ByteOrder.LITTLE_ENDIAN)
        for (s in samples) {
            bytes.putShort((s.coerceIn(-1f, 1f) * 32767f).toInt().toShort())
        }
        out.write(bytes.array())
        result.success(null)
    }

    private fun finish(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<Int>("id") ?: -1
        val locale = call.argument<String>("locale") ?: "en-US"
        val entry = files.remove(id)
        if (entry == null) {
            result.error("failed", "No sound was written.", null)
            return
        }
        val (file, out) = entry
        out.close()
        support(locale) { can ->
            if (can["available"] != true) {
                file.delete()
                result.error(can["code"] as String, can["reason"] as String, null)
                return@support
            }
            recognize(id, file, locale, result)
        }
    }

    private fun recognize(id: Int, file: File, locale: String, result: MethodChannel.Result) {
        val recognizer = SpeechRecognizer.createOnDeviceSpeechRecognizer(context)
        running[id] = recognizer
        val descriptor = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
        val texts = ArrayList<String>()
        var answered = false
        fun done(code: String?, error: String?) {
            if (answered) return
            answered = true
            running.remove(id)
            recognizer.destroy()
            descriptor.close()
            file.delete()
            if (code != null && texts.isEmpty()) {
                result.error(code, error, null)
            } else {
                result.success(mapOf("utterances" to texts))
            }
        }
        recognizer.setRecognitionListener(object : RecognitionListener {
            override fun onReadyForSpeech(params: Bundle?) {}
            override fun onBeginningOfSpeech() {}
            override fun onRmsChanged(rmsdB: Float) {}
            override fun onBufferReceived(buffer: ByteArray?) {}
            override fun onEndOfSpeech() {}
            override fun onPartialResults(partialResults: Bundle?) {}
            override fun onEvent(eventType: Int, params: Bundle?) {}
            override fun onSegmentResults(segmentResults: Bundle) {
                segmentResults.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                    ?.firstOrNull()?.let { if (it.isNotBlank()) texts.add(it) }
            }
            override fun onEndOfSegmentedSession() = done(null, null)
            override fun onResults(results: Bundle?) {
                results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                    ?.firstOrNull()?.let { if (it.isNotBlank()) texts.add(it) }
                done(null, null)
            }
            override fun onError(error: Int) {
                when (error) {
                    // No speech in the file: an empty transcript.
                    SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT ->
                        done(null, null)
                    SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS ->
                        done("permissionRefused", errorText(error))
                    SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED,
                    SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE ->
                        done("unavailable", errorText(error))
                    else -> done("failed", errorText(error))
                }
            }
        })
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, locale)
            putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
            putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE, descriptor)
            putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_ENCODING, AudioFormat.ENCODING_PCM_16BIT)
            putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_SAMPLING_RATE, 16000)
            putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_CHANNEL_COUNT, 1)
            putExtra(RecognizerIntent.EXTRA_SEGMENTED_SESSION, RecognizerIntent.EXTRA_AUDIO_SOURCE)
        }
        recognizer.startListening(intent)
        main.postDelayed({ done("failed", "The recognizer did not answer within 10 minutes.") },
            600_000)
    }

    private fun abort(id: Int) {
        files.remove(id)?.let { (file, out) ->
            out.close()
            file.delete()
        }
        running.remove(id)?.cancel()
    }
}

/** The system's words for a SpeechRecognizer error. */
@TargetApi(Build.VERSION_CODES.TIRAMISU)
private fun errorText(error: Int): String = when (error) {
    SpeechRecognizer.ERROR_AUDIO -> "audio error ($error)"
    SpeechRecognizer.ERROR_CLIENT -> "client error ($error)"
    SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "insufficient permissions ($error)"
    SpeechRecognizer.ERROR_NETWORK -> "network error ($error)"
    SpeechRecognizer.ERROR_NETWORK_TIMEOUT -> "network timeout ($error)"
    SpeechRecognizer.ERROR_NO_MATCH -> "no match ($error)"
    SpeechRecognizer.ERROR_RECOGNIZER_BUSY -> "recognizer busy ($error)"
    SpeechRecognizer.ERROR_SERVER -> "server error ($error)"
    SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "speech timeout ($error)"
    SpeechRecognizer.ERROR_TOO_MANY_REQUESTS -> "too many requests ($error)"
    SpeechRecognizer.ERROR_SERVER_DISCONNECTED -> "server disconnected ($error)"
    SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED -> "language not supported ($error)"
    SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE -> "language not available ($error)"
    SpeechRecognizer.ERROR_CANNOT_CHECK_SUPPORT -> "cannot check support ($error)"
    else -> "error $error"
}
