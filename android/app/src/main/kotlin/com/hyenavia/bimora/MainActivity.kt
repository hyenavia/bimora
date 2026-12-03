package com.hyenavia.bimora

import android.content.Intent
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.net.Uri
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteBuffer

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "id.bimora/audio_splitter",
        ).setMethodCallHandler { call, result ->
            if (call.method != "splitAudio") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val inputPath = call.argument<String>("inputPath")
            val outputDir = call.argument<String>("outputDir")
            val chunkSeconds = call.argument<Int>("chunkSeconds") ?: 600
            val prefix = call.argument<String>("prefix") ?: "chunk"

            if (inputPath.isNullOrBlank() || outputDir.isNullOrBlank() || chunkSeconds <= 0) {
                result.error("INVALID_ARGS", "Parameter pemotongan audio tidak valid.", null)
                return@setMethodCallHandler
            }

            Thread {
                try {
                    val chunks = splitAudioNoReencode(inputPath, outputDir, chunkSeconds, prefix)
                    runOnUiThread { result.success(chunks) }
                } catch (e: Exception) {
                    runOnUiThread {
                        result.error(
                            "SPLIT_FAILED",
                            e.message ?: "Format audio belum didukung untuk pemotongan otomatis.",
                            null,
                        )
                    }
                }
            }.start()
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "id.bimora/device_settings",
        ).setMethodCallHandler { call, result ->
            if (call.method == "openBatterySettings") {
                try {
                    val intent = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                    startActivity(intent)
                    result.success(true)
                } catch (_: Exception) {
                    try {
                        val fallback = Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.fromParts("package", packageName, null),
                        )
                        startActivity(fallback)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SETTINGS_FAILED", e.message, null)
                    }
                }
            } else {
                result.notImplemented()
            }
        }
    }

    // Splits M4A/MP4/AAC audio without re-encoding via MediaExtractor + MediaMuxer.
    private fun splitAudioNoReencode(
        inputPath: String,
        outputDirPath: String,
        chunkSeconds: Int,
        prefix: String,
    ): List<Map<String, Any>> {
        val outDir = File(outputDirPath)
        if (!outDir.exists()) outDir.mkdirs()

        val extractor = MediaExtractor()
        extractor.setDataSource(inputPath)
        try {
            var audioTrackIndex = -1
            var audioFormat: MediaFormat? = null
            for (i in 0 until extractor.trackCount) {
                val format = extractor.getTrackFormat(i)
                val mime = format.getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("audio/")) {
                    audioTrackIndex = i
                    audioFormat = format
                    break
                }
            }
            if (audioTrackIndex < 0 || audioFormat == null) {
                throw IllegalArgumentException("Track audio tidak ditemukan di berkas.")
            }

            extractor.selectTrack(audioTrackIndex)
            val maxInputSize = if (audioFormat.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
                audioFormat.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE).coerceAtLeast(256 * 1024)
            } else {
                512 * 1024
            }
            val buffer = ByteBuffer.allocate(maxInputSize)
            val bufferInfo = MediaCodec.BufferInfo()
            val chunkDurationUs = chunkSeconds.toLong() * 1_000_000L

            val results = mutableListOf<Map<String, Any>>()
            var chunkIndex = 1
            var muxer: MediaMuxer? = null
            var muxerTrack = -1
            var currentFile: File? = null
            var chunkStartUs = -1L
            var lastSampleUs = 0L

            fun closeCurrentChunk() {
                val activeMuxer = muxer ?: return
                val activeFile = currentFile
                try {
                    activeMuxer.stop()
                } finally {
                    activeMuxer.release()
                }
                muxer = null
                if (activeFile != null && activeFile.exists()) {
                    val durSec = ((lastSampleUs - chunkStartUs) / 1_000_000L).coerceAtLeast(1L).toInt()
                    results.add(
                        mapOf(
                            "path" to activeFile.absolutePath,
                            "durationSec" to durSec,
                            "sizeBytes" to activeFile.length().toInt(),
                        ),
                    )
                }
            }

            fun openNextChunk(firstSampleUs: Long) {
                val file = File(outDir, "${prefix}_part${chunkIndex}.m4a")
                val m = MediaMuxer(file.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
                muxerTrack = m.addTrack(audioFormat)
                m.start()
                muxer = m
                currentFile = file
                chunkStartUs = firstSampleUs
                lastSampleUs = firstSampleUs
                chunkIndex++
            }

            while (true) {
                val sampleSize = extractor.readSampleData(buffer, 0)
                if (sampleSize < 0) break

                val sampleTimeUs = extractor.sampleTime
                if (muxer == null) {
                    openNextChunk(sampleTimeUs)
                } else if (sampleTimeUs - chunkStartUs >= chunkDurationUs) {
                    closeCurrentChunk()
                    openNextChunk(sampleTimeUs)
                }

                bufferInfo.offset = 0
                bufferInfo.size = sampleSize
                bufferInfo.presentationTimeUs = (sampleTimeUs - chunkStartUs).coerceAtLeast(0L)
                bufferInfo.flags = extractor.sampleFlags
                muxer!!.writeSampleData(muxerTrack, buffer, bufferInfo)
                lastSampleUs = sampleTimeUs
                extractor.advance()
            }

            closeCurrentChunk()
            return results
        } finally {
            extractor.release()
        }
    }
}
