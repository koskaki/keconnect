import Foundation
import KeconnectCore

struct Phone: Identifiable {
    let serial: String
    let state: String
    let isWireless: Bool
    var name: String?
    var androidVersion: String?
    var id: String { serial }

    var statusText: String {
        let label = name ?? "HP"
        switch state {
        case "device": return "\(label) — Tersambung (\(isWireless ? "Wi-Fi" : "USB"))"
        case "unauthorized": return "HP terdeteksi — Buka HP dan ketuk Izinkan"
        default: return "HP terdeteksi — sedang menyambung…"
        }
    }
}

/// Daftar HP yang tersambung, diperbarui otomatis.
@MainActor
final class DeviceManager: ObservableObject {
    @Published private(set) var phones: [Phone] = []
    let adb = ADBService()
    private var info: [String: (name: String, version: String)] = [:]

    init() {
        adb.trackDevices { [weak self] entries in
            MainActor.assumeIsolated { self?.update(entries) }
        }
    }

    private func update(_ entries: [DeviceEntry]) {
        let old = Set(phones.map(\.serial))
        phones = entries.map { e in
            Phone(serial: e.serial, state: e.state, isWireless: e.isWireless,
                  name: info[e.serial]?.name, androidVersion: info[e.serial]?.version)
        }
        let new = Set(phones.map(\.serial))
        if old != new { log.info("HP tersambung: \(new.count)") }
        for phone in phones where phone.state == "device" && info[phone.serial] == nil {
            Task { await fetchInfo(phone.serial) }
        }
    }

    private func fetchInfo(_ serial: String) async {
        let result = await adb.run(["-s", serial, "shell",
            "getprop ro.product.marketname; getprop ro.product.brand; getprop ro.product.model; getprop ro.build.version.release"])
        guard result.ok else { return }
        let lines = result.output.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard lines.count >= 4 else { return }
        let name = lines[0].isEmpty ? "\(lines[1].capitalized) \(lines[2])" : lines[0]
        info[serial] = (name, lines[3])
        if let i = phones.firstIndex(where: { $0.serial == serial }) {
            phones[i].name = name
            phones[i].androidVersion = lines[3]
        }
    }
}
