import Foundation
import KeconnectCore

/// Menjalankan adb yang dibundel di dalam Keconnect.app.
final class ADBService {
    let adbPath: String = {
        if let bundled = Bundle.main.path(forResource: "adb", ofType: nil) { return bundled }
        // Saat dijalankan langsung dari `swift run` (tanpa .app).
        return NSHomeDirectory() + "/Library/Android/sdk/platform-tools/adb"
    }()

    /// Menjalankan satu perintah adb dan mengembalikan outputnya.
    // shortcut: tanpa batas waktu, perintah yang macet hanya menahan task-nya sendiri; tambah timeout bila mulai dipakai untuk hal penting.
    func run(_ args: [String]) async -> (ok: Bool, output: String) {
        await Task.detached { [adbPath] in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: adbPath)
            process.arguments = args
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            do { try process.run() } catch { return (false, "\(error)") }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return (process.terminationStatus == 0, String(decoding: data, as: UTF8.self))
        }.value
    }

    /// Menjalankan adb yang berjalan lama (misalnya scrcpy-server); setiap baris output diteruskan ke onLine.
    func spawn(_ args: [String], onLine: @escaping (String) -> Void, onExit: @escaping () -> Void) -> Process? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: adbPath)
        process.arguments = args
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        var pending = ""
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty else { handle.readabilityHandler = nil; return }
            pending += String(decoding: data, as: UTF8.self)
            while let newline = pending.firstIndex(of: "\n") {
                onLine(String(pending[..<newline]).trimmingCharacters(in: .whitespacesAndNewlines))
                pending = String(pending[pending.index(after: newline)...])
            }
        }
        process.terminationHandler = { _ in onExit() }
        do { try process.run() } catch { return nil }
        return process
    }

    private var trackProcess: Process?

    /// Memantau HP yang tersambung terus-menerus. Bila adb berhenti, otomatis dijalankan lagi.
    func trackDevices(onChange: @escaping ([DeviceEntry]) -> Void) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: adbPath)
        process.arguments = ["track-devices"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        var parser = TrackDevicesParser()
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty else { handle.readabilityHandler = nil; return }
            for list in parser.feed(data) {
                DispatchQueue.main.async { onChange(list) }
            }
        }
        process.terminationHandler = { [weak self] _ in
            log.warning("adb track-devices berhenti, menjalankan ulang")
            DispatchQueue.main.async { onChange([]) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self?.trackDevices(onChange: onChange) }
        }
        do {
            try process.run()
            trackProcess = process
        } catch {
            log.error("Gagal menjalankan adb: \(error.localizedDescription)")
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.trackDevices(onChange: onChange) }
        }
    }
}
