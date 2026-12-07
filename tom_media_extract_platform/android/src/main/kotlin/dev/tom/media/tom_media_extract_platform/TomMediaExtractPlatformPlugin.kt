package dev.tom.media.tom_media_extract_platform

import android.content.Context
import android.graphics.Bitmap
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.UUID
import java.util.concurrent.Executors

/** A failure with the code the Dart side maps to a typed error. */
private class ExtractException(val code: String, message: String) : Exception(message)

// AudioFormat's names for these from API 31; the values hold on every API.
private const val ENCODING_PCM_24BIT_PACKED = 21
private const val ENCODING_PCM_32BIT = 22

/**
 * Sound and still frames out of media files with the platform's own classes,
 * on a thread of its own; readers stay open between calls under a handle.
 *
 * - Sound: [MediaExtractor] and [MediaCodec] decode it at the track's own
 *   rate and channel count, each block placed by its presentation time; the
 *   Dart side mixes and resamples.
 * - Frames: [MediaMetadataRetriever], an exact frame decoded by its index
 *   (`OPTION_CLOSEST` returned key frames for WebM and MKV), a key frame by
 *   `OPTION_CLOSEST_SYNC`.
 */
class TomMediaExtractPlatformPlugin : FlutterPlugin, MethodCallHandler {
    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private val executor = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var nextHandle = 1
    private val audioReaders = HashMap<Int, AudioReader>()
    private val frameReaders = HashMap<Int, FrameReader>()
    private val wavFiles = HashMap<Int, WavFile>()

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "tom_media_extract_platform")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
    }

    override fun onMethodCall(call: MethodCall, result: Result) {
        executor.execute {
            try {
                val value = run(call)
                main.post { result.success(value) }
            } catch (error: ExtractException) {
                main.post { result.error(error.code, error.message, null) }
            } catch (error: Throwable) {
                main.post { result.error("failed", error.toString(), null) }
            }
        }
    }

    private fun handle(call: MethodCall): Int = call.argument<Int>("handle") ?: 0

    private fun path(call: MethodCall): String {
        val path = call.argument<String>("path")
            ?: throw ExtractException("failed", "path is missing")
        if (!path.contains("://") && !File(path).exists()) {
            throw ExtractException("notFound", "there is no file at $path")
        }
        return path
    }

    private fun run(call: MethodCall): Any? = when (call.method) {
        "capabilities" -> mapOf("requirements" to emptyList<String>())
        "stage" -> {
            val bytes = call.argument<ByteArray>("bytes")
                ?: throw ExtractException("failed", "bytes are missing")
            val name = (call.argument<String>("name") ?: "media").replace('/', '_')
            val folder = File(context.cacheDir, "tom_media_extract_platform").apply { mkdirs() }
            val file = File(folder, "${UUID.randomUUID()}_$name")
            file.writeBytes(bytes)
            mapOf("path" to file.path)
        }
        "info" -> info(path(call))
        "audioOpen" -> {
            val reader = AudioReader(
                path(call),
                (call.argument<Number>("startUs") ?: 0).toLong(),
            )
            val id = nextHandle++
            audioReaders[id] = reader
            mapOf(
                "handle" to id,
                "sampleRate" to reader.rate,
                "channels" to reader.channels,
                "granule" to reader.granule,
                // The movie's timeline, or the container's own times.
                "edits" to if (reader.movieTimes) "applied" else "ignored",
            )
        }
        "audioRead" -> {
            val reader = audioReaders[handle(call)]
                ?: throw ExtractException("failed", "the sound reader is closed")
            val block = reader.read(call.argument<Int>("frames") ?: 16000)
            if (block == null) {
                emptyMap<String, Any>()
            } else {
                mapOf("position" to block.first, "samples" to block.second)
            }
        }
        "audioClose" -> {
            audioReaders.remove(handle(call))?.close()
            null
        }
        "framesOpen" -> {
            val reader = FrameReader(path(call))
            val id = nextHandle++
            frameReaders[id] = reader
            mapOf("handle" to id)
        }
        "frameAt" -> {
            val reader = frameReaders[handle(call)]
                ?: throw ExtractException("failed", "the frame reader is closed")
            reader.frame(
                (call.argument<Number>("timeUs") ?: 0).toLong(),
                call.argument<Boolean>("exact") ?: true,
                call.argument<Int>("maxWidth") ?: 0,
                call.argument<Boolean>("png") ?: false,
            )
        }
        "framesClose" -> {
            frameReaders.remove(handle(call))?.close()
            null
        }
        "wavOpen" -> {
            val path = call.argument<String>("path")
                ?: throw ExtractException("failed", "path is missing")
            val id = nextHandle++
            wavFiles[id] = WavFile(path)
            mapOf("handle" to id)
        }
        "wavWrite" -> {
            val wav = wavFiles[handle(call)]
                ?: throw ExtractException("failed", "the WAV file is closed")
            wav.write(call.argument<ByteArray>("bytes")!!)
            null
        }
        "wavClose" -> {
            val wav = wavFiles.remove(handle(call))
            mapOf(
                "size" to (
                    wav?.close(
                        call.argument<Int>("sampleRate") ?: 16000,
                        call.argument<Int>("channels") ?: 1,
                    ) ?: 0L
                    ),
            )
        }
        else -> throw ExtractException("failed", "no method ${call.method}")
    }

    private fun info(path: String): Map<String, Any> {
        val extractor = openExtractor(path)
        try {
            val out = HashMap<String, Any>()
            out["hasVideo"] = false
            out["hasAudio"] = false
            out["container"] = containerOf(path)
            if (!path.contains("://")) out["sizeBytes"] = File(path).length()
            var durationUs = 0L
            for (i in 0 until extractor.trackCount) {
                val format = extractor.getTrackFormat(i)
                val mime = format.getString(MediaFormat.KEY_MIME) ?: continue
                if (format.containsKey(MediaFormat.KEY_DURATION)) {
                    durationUs = maxOf(durationUs, format.getLong(MediaFormat.KEY_DURATION))
                }
                if (mime.startsWith("video/") && out["hasVideo"] == false) {
                    out["hasVideo"] = true
                    out["videoCodec"] = mime.removePrefix("video/")
                    var width = format.getInteger(MediaFormat.KEY_WIDTH)
                    var height = format.getInteger(MediaFormat.KEY_HEIGHT)
                    val rotation = if (format.containsKey(MediaFormat.KEY_ROTATION)) {
                        format.getInteger(MediaFormat.KEY_ROTATION)
                    } else {
                        0
                    }
                    if (rotation == 90 || rotation == 270) {
                        val swap = width
                        width = height
                        height = swap
                    }
                    out["width"] = width
                    out["height"] = height
                    if (format.containsKey(MediaFormat.KEY_FRAME_RATE)) {
                        out["frameRate"] = format.getNumber(MediaFormat.KEY_FRAME_RATE)?.toDouble() ?: 0.0
                    }
                } else if (mime.startsWith("audio/") && out["hasAudio"] == false) {
                    out["hasAudio"] = true
                    out["audioCodec"] = mime.removePrefix("audio/")
                    out["sampleRate"] = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                    out["channels"] = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                }
            }
            if (out["hasVideo"] == false && out["hasAudio"] == false) {
                throw ExtractException("unsupported", "MediaExtractor finds no audio or video track")
            }
            out["durationUs"] = durationUs
            return out
        } finally {
            extractor.release()
        }
    }
}

private fun containerOf(path: String): String =
    when (val ext = path.substringAfterLast('.', "").lowercase()) {
        "m4a", "m4v", "mp4", "3gp" -> "mp4"
        "mov", "qt" -> "mov"
        "mkv" -> "matroska"
        "" -> "unknown"
        else -> ext
    }

private fun openExtractor(path: String): MediaExtractor {
    val extractor = MediaExtractor()
    try {
        extractor.setDataSource(path)
    } catch (error: Throwable) {
        extractor.release()
        throw ExtractException(
            "unsupported",
            "MediaExtractor cannot open this file (${containerOf(path)}): ${error.message}",
        )
    }
    return extractor
}

/**
 * The sound of a file, decoded at the track's own rate and channel count.
 * The decoder's first output is taken while opening, so that the rate and
 * channel count it really gives are known.
 */
private class AudioReader(path: String, startUs: Long) {
    private val extractor = openExtractor(path)
    private val codec: MediaCodec
    private val info = MediaCodec.BufferInfo()
    private var inputDone = false
    private var outputDone = false
    private var pending = FloatArray(0)
    private var pendingFrames = 0
    private var pendingPosition = 0L
    var rate = 0
        private set
    var channels = 0
        private set
    /** The PCM encoding of the decoder's output (`AudioFormat.ENCODING_*`). */
    private var encoding = AudioFormat.ENCODING_PCM_16BIT
    private var trackRate = 0
    private var mime = ""

    /**
     * AAC's frame length at the rate decoded (1024 samples, twice that when
     * the decoder doubles the rate for HE-AAC), on whose grid the blocks lie;
     * null for other codecs.
     */
    val granule: Int?
        get() = if (mime == "audio/mp4a-latm" && trackRate > 0) 1024 * rate / trackRate else null

    /**
     * Whether the times are the movie's (the codec's priming dropped, an
     * empty edit put in front): they are where MediaExtractor states the
     * encoder delay (an MP4's or QuickTime file's edit list). AAC in
     * Matroska comes with its priming at the container's times; Opus in WebM
     * with the container's times, its `CodecDelay` not taken off (the
     * decoder cuts the first packet after a start or a seek to 648 of its
     * 960 samples).
     */
    var movieTimes = true
        private set

    /** A block that did not follow the pending ones. */
    private var split: Pair<Long, FloatArray>? = null

    init {
        val index = (0 until extractor.trackCount).firstOrNull {
            extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)
                ?.startsWith("audio/") == true
        }
        if (index == null) {
            extractor.release()
            throw ExtractException("unsupported", "the file has no audio track MediaExtractor can read")
        }
        val format = extractor.getTrackFormat(index)
        mime = format.getString(MediaFormat.KEY_MIME)!!
        // MediaFormat.KEY_ENCODER_DELAY from API 30.
        movieTimes = format.containsKey("encoder-delay")
        extractor.selectTrack(index)
        if (startUs > 0) extractor.seekTo(startUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
        rate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
        trackRate = rate
        channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
        codec = try {
            MediaCodec.createDecoderByType(mime)
        } catch (error: Throwable) {
            extractor.release()
            throw ExtractException("unsupported", "Android has no decoder for $mime: ${error.message}")
        }
        // Float output asked for where a decoder decodes. Not for `audio/raw`
        // (a WAV file, and FLAC on Android 16, whose MediaExtractor decodes it
        // itself): there the format describes the samples the extractor
        // hands over, and the raw decoder passes them through unchanged, so
        // asking for float would label 16-bit samples as float (measured on
        // the API 36 emulator: noise and NaN).
        if (Build.VERSION.SDK_INT >= 24 && format.containsKey(MediaFormat.KEY_PCM_ENCODING)) {
            encoding = format.getInteger(MediaFormat.KEY_PCM_ENCODING)
        }
        if (Build.VERSION.SDK_INT >= 24 && mime != MediaFormat.MIMETYPE_AUDIO_RAW) {
            format.setInteger(MediaFormat.KEY_PCM_ENCODING, AudioFormat.ENCODING_PCM_FLOAT)
        }
        try {
            codec.configure(format, null, null, 0)
            codec.start()
        } catch (error: Throwable) {
            codec.release()
            extractor.release()
            throw ExtractException("unsupported", "the decoder for $mime does not start: ${error.message}")
        }
        decodeUntil { pendingFrames > 0 || outputDone }
    }

    /** Feeds and drains the decoder until [enough] holds or the sound ends. */
    private fun decodeUntil(enough: () -> Boolean) {
        while (!enough() && !outputDone) {
            if (!inputDone) {
                val input = codec.dequeueInputBuffer(10_000)
                if (input >= 0) {
                    val buffer = codec.getInputBuffer(input)!!
                    val size = extractor.readSampleData(buffer, 0)
                    if (size < 0) {
                        codec.queueInputBuffer(input, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                        inputDone = true
                    } else {
                        codec.queueInputBuffer(input, 0, size, extractor.sampleTime, 0)
                        extractor.advance()
                    }
                }
            }
            val output = codec.dequeueOutputBuffer(info, 10_000)
            if (output == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                val changed = codec.outputFormat
                rate = changed.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                channels = changed.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                encoding = if (Build.VERSION.SDK_INT >= 24 &&
                    changed.containsKey(MediaFormat.KEY_PCM_ENCODING)
                ) {
                    changed.getInteger(MediaFormat.KEY_PCM_ENCODING)
                } else {
                    AudioFormat.ENCODING_PCM_16BIT
                }
            } else if (output >= 0) {
                if (info.size > 0) take(codec.getOutputBuffer(output)!!, info.presentationTimeUs)
                codec.releaseOutputBuffer(output, false)
                if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) outputDone = true
            }
        }
    }

    private fun take(buffer: ByteBuffer, timeUs: Long) {
        buffer.position(info.offset)
        buffer.limit(info.offset + info.size)
        buffer.order(ByteOrder.LITTLE_ENDIAN)
        val samples = when (encoding) {
            AudioFormat.ENCODING_PCM_FLOAT ->
                FloatArray(info.size / 4).also { buffer.asFloatBuffer().get(it) }
            AudioFormat.ENCODING_PCM_16BIT -> {
                val shorts = ShortArray(info.size / 2).also { buffer.asShortBuffer().get(it) }
                FloatArray(shorts.size) { shorts[it] / 32768f }
            }
            AudioFormat.ENCODING_PCM_8BIT -> {
                val bytes = ByteArray(info.size).also { buffer.get(it) }
                FloatArray(bytes.size) { ((bytes[it].toInt() and 0xff) - 128) / 128f }
            }
            ENCODING_PCM_24BIT_PACKED -> {
                val bytes = ByteArray(info.size).also { buffer.get(it) }
                FloatArray(bytes.size / 3) {
                    val at = it * 3
                    val value = (bytes[at].toInt() and 0xff) or
                        ((bytes[at + 1].toInt() and 0xff) shl 8) or
                        (bytes[at + 2].toInt() shl 16)
                    value / 8388608f
                }
            }
            ENCODING_PCM_32BIT -> {
                val ints = IntArray(info.size / 4).also { buffer.asIntBuffer().get(it) }
                FloatArray(ints.size) { (ints[it] / 2147483648.0).toFloat() }
            }
            else -> throw ExtractException(
                "unsupported",
                "the decoder for $mime gives PCM encoding $encoding, which this package does not read",
            )
        }
        val frames = samples.size / channels
        val position = Math.round(timeUs * rate / 1_000_000.0)
        if (pendingFrames == 0) {
            pendingPosition = position
        } else if (Math.abs(position - (pendingPosition + pendingFrames)) > 1) {
            // Not contiguous: kept apart, handed on after what is pending.
            split = Pair(position, samples)
            return
        }
        if ((pendingFrames + frames) * channels > pending.size) {
            pending = pending.copyOf(maxOf(pending.size * 2, (pendingFrames + frames) * channels))
        }
        System.arraycopy(samples, 0, pending, pendingFrames * channels, frames * channels)
        pendingFrames += frames
    }

    fun read(frames: Int): Pair<Long, FloatArray>? {
        decodeUntil { pendingFrames >= frames || split != null }
        if (pendingFrames == 0) {
            val next = split ?: return null
            split = null
            return next
        }
        val block = Pair(pendingPosition, pending.copyOf(pendingFrames * channels))
        pendingFrames = 0
        val next = split
        if (next != null) {
            split = null
            pendingPosition = next.first
            pending = next.second.copyOf()
            pendingFrames = next.second.size / channels
        }
        return block
    }

    fun close() {
        try {
            codec.stop()
        } catch (_: Throwable) {
        }
        codec.release()
        extractor.release()
    }
}

/**
 * Frames of one file. A key frame comes from [MediaMetadataRetriever]
 * (`OPTION_CLOSEST_SYNC`), kept open for a strip; an exact frame is decoded
 * to the position with [MediaCodec], since the retriever's `OPTION_CLOSEST`
 * returned key frames for WebM and MKV and the nearest, not the shown, frame
 * for MP4.
 */
private class FrameReader(private val path: String) {
    private val retriever = MediaMetadataRetriever()

    init {
        try {
            retriever.setDataSource(path)
        } catch (error: Throwable) {
            retriever.release()
            throw ExtractException(
                "unsupported",
                "MediaMetadataRetriever cannot open this file (${containerOf(path)}): ${error.message}",
            )
        }
        if (retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_HAS_VIDEO) != "yes") {
            retriever.release()
            throw ExtractException("unsupported", "the file has no video track")
        }
    }

    fun frame(timeUs: Long, exact: Boolean, maxWidth: Int, png: Boolean): Map<String, Any> {
        var shownUs: Long? = null
        var bitmap: Bitmap?
        if (exact) {
            val decoded = decodeTo(timeUs)
            bitmap = decoded.first
            shownUs = decoded.second
        } else {
            val scaled = maxWidth > 0 && Build.VERSION.SDK_INT >= 27
            bitmap = if (scaled) {
                val width = retriever
                    .extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toInt() ?: 0
                val height = retriever
                    .extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toInt() ?: 0
                if (width > 0 && maxWidth < width) {
                    retriever.getScaledFrameAtTime(
                        timeUs, MediaMetadataRetriever.OPTION_CLOSEST_SYNC,
                        maxWidth, height * maxWidth / width,
                    )
                } else {
                    retriever.getFrameAtTime(timeUs, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                }
            } else {
                retriever.getFrameAtTime(timeUs, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
            }
        }
        if (bitmap == null) throw ExtractException("failed", "no frame at ${timeUs / 1e6} s")
        if (maxWidth in 1 until bitmap.width) {
            val scaled = Bitmap.createScaledBitmap(
                bitmap, maxWidth, bitmap.height * maxWidth / bitmap.width, true,
            )
            bitmap.recycle()
            bitmap = scaled
        }
        val out = ByteArrayOutputStream()
        bitmap.compress(if (png) Bitmap.CompressFormat.PNG else Bitmap.CompressFormat.JPEG, 80, out)
        val answer = HashMap<String, Any>()
        answer["bytes"] = out.toByteArray()
        answer["width"] = bitmap.width
        answer["height"] = bitmap.height
        if (shownUs != null) answer["timeUs"] = shownUs
        bitmap.recycle()
        return answer
    }

    /**
     * The frame shown at [timeUs]: the last one whose presentation time is
     * not after it, decoded from the key frame before.
     */
    private fun decodeTo(timeUs: Long): Pair<Bitmap, Long> {
        val extractor = openExtractor(path)
        var codec: MediaCodec? = null
        try {
            val index = (0 until extractor.trackCount).firstOrNull {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)
                    ?.startsWith("video/") == true
            } ?: throw ExtractException("unsupported", "the file has no video track")
            val format = extractor.getTrackFormat(index)
            val mime = format.getString(MediaFormat.KEY_MIME)!!
            val rotation = if (format.containsKey(MediaFormat.KEY_ROTATION)) {
                format.getInteger(MediaFormat.KEY_ROTATION)
            } else {
                0
            }
            extractor.selectTrack(index)
            extractor.seekTo(timeUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
            codec = try {
                MediaCodec.createDecoderByType(mime)
            } catch (error: Throwable) {
                throw ExtractException("unsupported", "Android has no decoder for $mime: ${error.message}")
            }
            format.setInteger(
                MediaFormat.KEY_COLOR_FORMAT,
                android.media.MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible,
            )
            codec.configure(format, null, null, 0)
            codec.start()
            val info = MediaCodec.BufferInfo()
            var inputDone = false
            var held = -1
            var heldUs = 0L
            while (true) {
                if (!inputDone) {
                    val input = codec.dequeueInputBuffer(10_000)
                    if (input >= 0) {
                        val size = extractor.readSampleData(codec.getInputBuffer(input)!!, 0)
                        if (size < 0) {
                            codec.queueInputBuffer(input, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        } else {
                            codec.queueInputBuffer(input, 0, size, extractor.sampleTime, 0)
                            extractor.advance()
                        }
                    }
                }
                val output = codec.dequeueOutputBuffer(info, 10_000)
                if (output < 0) continue
                val end = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                if (info.size > 0 && info.presentationTimeUs <= timeUs) {
                    if (held >= 0) codec.releaseOutputBuffer(held, false)
                    held = output
                    heldUs = info.presentationTimeUs
                } else {
                    // Past the time (or the end): the frame held is the one
                    // shown; the first frame when none came before.
                    if (held < 0 && info.size > 0) {
                        held = output
                        heldUs = info.presentationTimeUs
                    } else {
                        codec.releaseOutputBuffer(output, false)
                    }
                    if (held >= 0) break
                }
                if (end) break
            }
            if (held < 0) throw ExtractException("failed", "no frame at ${timeUs / 1e6} s")
            val image = codec.getOutputImage(held)
                ?: throw ExtractException("failed", "the decoder gives no picture")
            var bitmap = yuvToBitmap(image)
            image.close()
            codec.releaseOutputBuffer(held, false)
            if (rotation != 0) {
                val matrix = android.graphics.Matrix().apply { postRotate(rotation.toFloat()) }
                val rotated = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
                bitmap.recycle()
                bitmap = rotated
            }
            return Pair(bitmap, heldUs)
        } finally {
            try {
                codec?.stop()
            } catch (_: Throwable) {
            }
            codec?.release()
            extractor.release()
        }
    }

    fun close() = retriever.release()
}

/** A YUV 4:2:0 picture of the decoder as a bitmap (BT.601, limited range). */
private fun yuvToBitmap(image: android.media.Image): Bitmap {
    val crop = image.cropRect
    val width = crop.width()
    val height = crop.height()
    val planes = image.planes
    val y = planes[0].buffer
    val u = planes[1].buffer
    val v = planes[2].buffer
    val yRow = planes[0].rowStride
    val yPixel = planes[0].pixelStride
    val uvRow = planes[1].rowStride
    val uvPixel = planes[1].pixelStride
    val pixels = IntArray(width * height)
    for (row in 0 until height) {
        val py = crop.top + row
        for (col in 0 until width) {
            val px = crop.left + col
            val luma = (y.get(py * yRow + px * yPixel).toInt() and 0xff) - 16
            val at = (py / 2) * uvRow + (px / 2) * uvPixel
            val cb = (u.get(at).toInt() and 0xff) - 128
            val cr = (v.get(at).toInt() and 0xff) - 128
            val c = 1.164f * luma
            val r = (c + 1.596f * cr).toInt().coerceIn(0, 255)
            val g = (c - 0.392f * cb - 0.813f * cr).toInt().coerceIn(0, 255)
            val b = (c + 2.017f * cb).toInt().coerceIn(0, 255)
            pixels[row * width + col] = (0xff shl 24) or (r shl 16) or (g shl 8) or b
        }
    }
    return Bitmap.createBitmap(pixels, width, height, Bitmap.Config.ARGB_8888)
}

/** A WAV file written as the sound arrives, its header written last. */
private class WavFile(path: String) {
    private val file = RandomAccessFile(path, "rw").apply {
        setLength(0)
        write(ByteArray(44))
    }
    private var bytes = 0L

    fun write(data: ByteArray) {
        file.write(data)
        bytes += data.size
    }

    fun close(rate: Int, channels: Int): Long {
        val header = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN)
        header.put("RIFF".toByteArray())
        header.putInt((36 + bytes).toInt())
        header.put("WAVEfmt ".toByteArray())
        header.putInt(16)
        header.putShort(1)
        header.putShort(channels.toShort())
        header.putInt(rate)
        header.putInt(rate * channels * 2)
        header.putShort((channels * 2).toShort())
        header.putShort(16)
        header.put("data".toByteArray())
        header.putInt(bytes.toInt())
        file.seek(0)
        file.write(header.array())
        file.close()
        return 44 + bytes
    }
}
