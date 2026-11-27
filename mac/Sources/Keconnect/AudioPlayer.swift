import AudioToolbox
import Foundation
import KeconnectCore

/// Paket AAC dari scrcpy (48 kHz stereo, tanpa header ADTS) → AudioQueue (dekoder Apple) → speaker Mac.
/// Paket config = AudioSpecificConfig, dibungkus ESDS jadi magic cookie. Dipanggil dari satu antrean (socket audio).
final class AudioPlayer: @unchecked Sendable {  // aman: dipakai dari satu antrean + lock untuk callback
    private var queue: AudioQueueRef?
    private var cookie: Data?
    private let lock = NSLock()
    private var free: [AudioQueueBufferRef] = []
    private var queued = 0
    private var started = false
    /// Posisi akhir suara yang sudah diantrekan, dalam sampel di jam pemutar.
    private var scheduledEnd: Double = 0

    // 1 paket AAC = 1024 sampel ≈ 21 ms. Mulai setelah 3 paket (≈64 ms).
    // Lewat Wi-Fi paket datang menggumpal (sampai ±1 dtk sekaligus), jadi yang dibatasi adalah jeda nyata menurut jam
    // pemutar, bukan jumlah antrean (AudioQueue mengembalikan buffer begitu didekode, bukan saat diputar).
    private let startAfter = 3, maxLatency: Double = 0.5 * 48000

    func enqueue(config: Bool, data: Data) {
        if config {
            if cookie != data { cookie = data; makeQueue() }
            return
        }
        guard let queue, !data.isEmpty else { return }
        if started {
            var time = AudioTimeStamp()
            if AudioQueueGetCurrentTime(queue, nil, &time, nil) == noErr {
                // Saat kehabisan suara, jam pemutar tetap berjalan: jangan hitung celah itu sebagai jeda.
                scheduledEnd = max(scheduledEnd, time.mSampleTime)
                if scheduledEnd - time.mSampleTime > maxLatency { return }  // tertinggal: lompati agar tetap sinkron
            }
        }
        lock.lock()
        let reuse = free.popLast()
        lock.unlock()

        var buffer = reuse
        if buffer == nil || buffer!.pointee.mAudioDataBytesCapacity < UInt32(data.count) {
            if let buffer { AudioQueueFreeBuffer(queue, buffer) }
            AudioQueueAllocateBufferWithPacketDescriptions(queue, UInt32(max(data.count, 2048)), 1, &buffer)
        }
        guard let buffer else { return }
        data.withUnsafeBytes { buffer.pointee.mAudioData.copyMemory(from: $0.baseAddress!, byteCount: data.count) }
        buffer.pointee.mAudioDataByteSize = UInt32(data.count)
        buffer.pointee.mPacketDescriptions![0] = AudioStreamPacketDescription(
            mStartOffset: 0, mVariableFramesInPacket: 0, mDataByteSize: UInt32(data.count))
        buffer.pointee.mPacketDescriptionCount = 1

        guard AudioQueueEnqueueBuffer(queue, buffer, 0, nil) == noErr else {
            lock.lock(); free.append(buffer); lock.unlock()
            return
        }
        scheduledEnd += 1024
        lock.lock()
        queued += 1
        let ready = !started && queued >= startAfter
        if ready { started = true }
        lock.unlock()
        if ready { AudioQueueStart(queue, nil) }
    }

    func stop() {
        if let queue { AudioQueueDispose(queue, true) }
        queue = nil
    }

    private func makeQueue() {
        stop()
        lock.lock(); free = []; queued = 0; started = false; lock.unlock()
        scheduledEnd = 0
        var format = AudioStreamBasicDescription(
            mSampleRate: 48000, mFormatID: kAudioFormatMPEG4AAC, mFormatFlags: 0, mBytesPerPacket: 0,
            mFramesPerPacket: 1024, mBytesPerFrame: 0, mChannelsPerFrame: 2, mBitsPerChannel: 0, mReserved: 0)
        var newQueue: AudioQueueRef?
        // Callback di thread internal AudioQueue: buffer selesai diputar → kembali ke stok.
        let status = AudioQueueNewOutput(&format, { user, _, buffer in
            let player = Unmanaged<AudioPlayer>.fromOpaque(user!).takeUnretainedValue()
            player.lock.lock(); player.free.append(buffer); player.queued -= 1; player.lock.unlock()
        }, Unmanaged.passUnretained(self).toOpaque(), nil, nil, 0, &newQueue)
        guard status == noErr, let newQueue, let cookie else { return log.error("Gagal membuat pemutar suara: \(status)") }
        let esds = aacMagicCookie(cookie)
        let cookieStatus = esds.withUnsafeBytes {
            AudioQueueSetProperty(newQueue, kAudioQueueProperty_MagicCookie, $0.baseAddress!, UInt32(esds.count))
        }
        if cookieStatus != noErr { log.error("Magic cookie AAC ditolak: \(cookieStatus)") }
        queue = newQueue
    }

    deinit { stop() }
}
