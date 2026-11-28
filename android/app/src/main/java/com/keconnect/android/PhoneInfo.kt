package com.keconnect.android

import android.content.Context
import android.content.Intent
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.RingtoneManager
import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder

/** Data HP yang dikirim ke Mac sekali setiap tersambung. */
object PhoneInfo {
    /** Semua aplikasi yang tampil di layar utama HP, untuk daftar centang di Pengaturan Mac. */
    fun apps(context: Context): JSONObject {
        val pm = context.packageManager
        val list = JSONArray()
        pm.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), 0)
            .map { it.activityInfo.applicationInfo }
            .distinctBy { it.packageName }
            .filter { it.packageName != context.packageName }
            .forEach { list.put(JSONObject().put("package", it.packageName).put("app", pm.getApplicationLabel(it).toString())) }
        return JSONObject().put("type", "apps").put("apps", list)
    }

    /**
     * Nada notifikasi bawaan HP sebagai WAV (macOS tidak bisa memutar OGG), maks 5 detik.
     * Nada khusus per aplikasi (mis. WhatsApp) tidak bisa dibaca aplikasi lain, jadi hanya nada bawaan.
     */
    fun notificationSound(context: Context): JSONObject? {
        val uri = RingtoneManager.getActualDefaultRingtoneUri(context, RingtoneManager.TYPE_NOTIFICATION) ?: return null
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            extractor.setDataSource(context, uri, null)
            val track = (0 until extractor.trackCount).firstOrNull {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
            } ?: return null
            extractor.selectTrack(track)
            val format = extractor.getTrackFormat(track)
            var rate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            var channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            val decoder = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
            codec = decoder
            decoder.configure(format, null, null, 0)
            decoder.start()
            val pcm = ByteArrayOutputStream()
            val info = MediaCodec.BufferInfo()
            var inputDone = false
            while (pcm.size() < rate * channels * 2 * 5) {
                if (!inputDone) {
                    val i = decoder.dequeueInputBuffer(10_000)
                    if (i >= 0) {
                        val n = extractor.readSampleData(decoder.getInputBuffer(i)!!, 0)
                        if (n < 0) {
                            decoder.queueInputBuffer(i, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        } else {
                            decoder.queueInputBuffer(i, 0, n, extractor.sampleTime, 0)
                            extractor.advance()
                        }
                    }
                }
                val o = decoder.dequeueOutputBuffer(info, 10_000)
                if (o == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    rate = decoder.outputFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                    channels = decoder.outputFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                } else if (o >= 0) {
                    val bytes = ByteArray(info.size)
                    decoder.getOutputBuffer(o)!!.get(bytes)
                    pcm.write(bytes)
                    decoder.releaseOutputBuffer(o, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                }
            }
            val wav = wav(pcm.toByteArray(), rate, channels)
            return JSONObject().put("type", "sound").put("wav", Base64.encodeToString(wav, Base64.NO_WRAP))
        } catch (_: Exception) {
            return null  // nada di penyimpanan yang tidak bisa dibaca, format aneh: Mac memakai bunyi bawaannya
        } finally {
            codec?.release()
            extractor.release()
        }
    }

    /** PCM 16-bit → file WAV. */
    private fun wav(pcm: ByteArray, rate: Int, channels: Int): ByteArray {
        val header = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN)
        header.put("RIFF".toByteArray()).putInt(36 + pcm.size).put("WAVE".toByteArray())
        header.put("fmt ".toByteArray()).putInt(16).putShort(1).putShort(channels.toShort())
        header.putInt(rate).putInt(rate * channels * 2).putShort((channels * 2).toShort()).putShort(16)
        header.put("data".toByteArray()).putInt(pcm.size)
        return header.array() + pcm
    }
}
