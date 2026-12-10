package uz.lookly.app

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.segmentation.subject.SubjectSegmentation
import com.google.mlkit.vision.segmentation.subject.SubjectSegmenterOptions
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.ByteArrayOutputStream
import java.util.concurrent.TimeUnit
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Background removal for wardrobe photos, on the phone (ML Kit subject
 * segmentation). Answers the garment on a transparent background (PNG);
 * the Dart side (StudioCutout) places it on the cut-out colour with its
 * shadow and crops it, the same as on iOS (ADR 0015). No subject answers
 * null; a failure (no model yet, a timeout, an unreadable photo) answers an
 * error with its kind. Either way the Dart side keeps the original photo.
 */
object SubjectCutout {
    private const val CHANNEL = "uz.lookly.app/subject_cutout"
    // Segmentation input: large enough for a sharp result, small enough for memory.
    private const val MAX_SIDE = 2048
    private const val TIMEOUT_SECONDS = 20L

    /** The channel the Dart side calls ([MainActivity]). */
    fun attach(messenger: BinaryMessenger) {
        // Off the main thread: decoding and segmentation take a moment.
        val queue = messenger.makeBackgroundTaskQueue()
        MethodChannel(messenger, CHANNEL, StandardMethodCodec.INSTANCE, queue).setMethodCallHandler { call, result ->
            when (call.method) {
                "foreground" -> runCatching { foreground(call.arguments as ByteArray) }.fold(
                    onSuccess = { result.success(it) },
                    // The kind of failure only: never the photo.
                    onFailure = { result.error("segmentation", it.javaClass.simpleName, null) },
                )
                else -> result.notImplemented()
            }
        }
    }

    private fun foreground(bytes: ByteArray): ByteArray? {
        val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: return null
        val scale = MAX_SIDE.toFloat() / max(decoded.width, decoded.height)
        val source = if (scale < 1f) {
            Bitmap.createScaledBitmap(decoded, (decoded.width * scale).roundToInt(), (decoded.height * scale).roundToInt(), true)
        } else {
            decoded
        }
        val segmenter = SubjectSegmentation.getClient(
            SubjectSegmenterOptions.Builder().enableForegroundBitmap().build(),
        )
        try {
            val result = Tasks.await(segmenter.process(InputImage.fromBitmap(source, 0)), TIMEOUT_SECONDS, TimeUnit.SECONDS)
            val foreground = result.foregroundBitmap ?: return null
            return ByteArrayOutputStream().use { stream ->
                foreground.compress(Bitmap.CompressFormat.PNG, 100, stream)
                stream.toByteArray()
            }
        } finally {
            segmenter.close()
        }
    }
}
