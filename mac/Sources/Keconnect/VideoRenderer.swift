import AVFoundation
import VideoToolbox
import KeconnectCore

/// Paket H.264 dari scrcpy → VTDecompressionSession (hardware) → AVSampleBufferDisplayLayer.
/// Didekode sendiri, bukan oleh layer: layer menahan beberapa frame untuk diurutkan ulang sehingga telat dan tersendat.
/// Dipanggil hanya dari satu antrean (queue socket video).
final class VideoRenderer {
    let layer = AVSampleBufferDisplayLayer()
    private var format: CMVideoFormatDescription?
    private var decoder: VTDecompressionSession?
    private var frames = 0
    private var decodeTime: Double = 0
    private var lastReport = Date()

    init() {
        layer.videoGravity = .resizeAspect
        layer.backgroundColor = .black
    }

    func enqueue(config: Bool, data: Data) {
        let units = annexBUnits(data)
        if config {
            if let new = Self.makeFormat(units), format.map({ !CMFormatDescriptionEqual($0, otherFormatDescription: new) }) ?? true {
                format = new
                makeDecoder(new)
            }
            return
        }
        guard let format, let decoder, let sample = Self.makeSample(avcc(units), format: format) else { return }
        let start = Date()
        // flags kosong = dekode sinkron, keluar sesuai urutan masuk, tanpa ditahan.
        let status = VTDecompressionSessionDecodeFrame(decoder, sampleBuffer: sample, flags: [], infoFlagsOut: nil) {
            [weak self] status, _, image, _, _ in
            guard status == noErr, let image else { return }
            self?.show(image)
        }
        if status != noErr {
            log.error("Dekode gagal: \(status)")
            if status == kVTInvalidSessionErr { makeDecoder(format) }
        }
        report(Date().timeIntervalSince(start))
    }

    private func makeDecoder(_ format: CMVideoFormatDescription) {
        if let decoder { VTDecompressionSessionInvalidate(decoder) }
        decoder = nil
        let attributes = [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary
        var session: VTDecompressionSession?
        let status = VTDecompressionSessionCreate(allocator: nil, formatDescription: format, decoderSpecification: nil,
                                                  imageBufferAttributes: attributes, outputCallback: nil,
                                                  decompressionSessionOut: &session)
        guard status == noErr, let session else { return log.error("Gagal membuat decoder: \(status)") }
        VTSessionSetProperty(session, key: kVTDecompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        decoder = session
    }

    private func show(_ image: CVImageBuffer) {
        var format: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: image, formatDescriptionOut: &format)
        var timing = CMSampleTimingInfo.invalid
        var sample: CMSampleBuffer?
        guard let format, CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: image, formatDescription: format,
                                                                   sampleTiming: &timing, sampleBufferOut: &sample) == noErr,
              let sample
        else { return }
        Self.displayImmediately(sample)
        if #available(macOS 14, *) {
            let renderer = layer.sampleBufferRenderer
            if renderer.status == .failed { renderer.flush() }
            renderer.enqueue(sample)
        } else {
            if layer.status == .failed { layer.flush() }
            layer.enqueue(sample)
        }
    }

    /// Log tiap 5 detik: jumlah frame dan rata-rata waktu dekode, untuk melacak patah-patah.
    private func report(_ seconds: Double) {
        frames += 1
        decodeTime += seconds
        guard Date().timeIntervalSince(lastReport) >= 5 else { return }
        log.info("Dekode: \(self.frames) frame/5 dtk, rata-rata \(String(format: "%.1f", self.decodeTime / Double(self.frames) * 1000), privacy: .public) ms")
        frames = 0
        decodeTime = 0
        lastReport = Date()
    }

    deinit {
        if let decoder { VTDecompressionSessionInvalidate(decoder) }
    }

    private static func makeFormat(_ units: [Data]) -> CMVideoFormatDescription? {
        // Jenis NAL ada di 5 bit terbawah byte pertama: 7 = SPS, 8 = PPS.
        guard let sps = units.first(where: { $0.first.map { $0 & 0x1f == 7 } ?? false }).map(Array.init),
              let pps = units.first(where: { $0.first.map { $0 & 0x1f == 8 } ?? false }).map(Array.init)
        else { return nil }
        var format: CMVideoFormatDescription?
        sps.withUnsafeBufferPointer { s in
            pps.withUnsafeBufferPointer { p in
                _ = CMVideoFormatDescriptionCreateFromH264ParameterSets(
                    allocator: nil, parameterSetCount: 2,
                    parameterSetPointers: [s.baseAddress!, p.baseAddress!],
                    parameterSetSizes: [sps.count, pps.count],
                    nalUnitHeaderLength: 4, formatDescriptionOut: &format)
            }
        }
        return format
    }

    private static func makeSample(_ data: Data, format: CMVideoFormatDescription) -> CMSampleBuffer? {
        var size = data.count
        guard size > 0 else { return nil }
        var block: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(
                allocator: nil, memoryBlock: nil, blockLength: size, blockAllocator: nil, customBlockSource: nil,
                offsetToData: 0, dataLength: size, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block) == noErr,
              let block,
              data.withUnsafeBytes({ CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block,
                                                                   offsetIntoDestination: 0, dataLength: size) }) == noErr
        else { return nil }
        var sample: CMSampleBuffer?
        guard CMSampleBufferCreateReady(
                allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: 1,
                sampleTimingEntryCount: 0, sampleTimingArray: nil, sampleSizeEntryCount: 1, sampleSizeArray: &size,
                sampleBufferOut: &sample) == noErr,
              let sample
        else { return nil }
        return sample
    }

    /// Tampilkan segera (tanpa jadwal waktu) agar jeda sekecil mungkin.
    private static func displayImmediately(_ sample: CMSampleBuffer) {
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true) as? [NSMutableDictionary] {
            attachments.first?[kCMSampleAttachmentKey_DisplayImmediately] = true
        }
    }
}
