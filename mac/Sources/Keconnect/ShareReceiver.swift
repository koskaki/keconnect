import AppKit
import KeconnectCore
import UserNotifications

/// Terima "Kirim ke Mac" dari HP: file → ~/Downloads/Keconnect/, link → browser, teks → clipboard.
@MainActor
final class ShareReceiver {
    static let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads/Keconnect")

    private struct Transfer {
        let phone: String
        let part: URL, final: URL
        let handle: FileHandle
        let size: Int
        var written = 0
        let last: Bool
    }
    private var transfers: [String: Transfer] = [:]
    private var received: [URL] = []  // file selesai dalam kiriman yang sedang berjalan

    /// Pesan dari HP yang sudah lolos token.
    func handle(_ message: [String: Any], from phone: String) {
        let id = message["transfer"] as? String ?? ""
        switch message["type"] as? String {
        case "share.text": text(message["text"] as? String ?? "")
        case "share.file.begin": begin(id, message, phone: phone)
        case "share.file.chunk":
            guard var t = transfers[id], t.phone == phone,
                  let data = (message["data"] as? String).flatMap({ Data(base64Encoded: $0) }) else { return }
            t.written += data.count
            // HP mengirim lebih dari ukuran yang dijanjikan (0 = tidak diketahui, batas 4 GB).
            guard t.written <= (t.size > 0 ? t.size : 4 << 30) else { fail(id); return }
            do { try t.handle.write(contentsOf: data) } catch { fail(id); return }
            transfers[id] = t
        case "share.file.end": end(id, phone: phone)
        default: break
        }
    }

    /// HP terputus: buang file yang belum selesai.
    func abort(phone: String) {
        for (id, t) in transfers where t.phone == phone { fail(id) }
    }

    private func text(_ text: String) {
        if let url = singleWebURL(text) {
            NSWorkspace.shared.open(url)
            return
        }
        guard !text.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        notify("Teks dari HP disalin", String(text.prefix(200)), reveal: [])
    }

    private func begin(_ id: String, _ message: [String: Any], phone: String) {
        guard !id.isEmpty, transfers[id] == nil else { return }
        let name = safeFileName(message["name"] as? String ?? "")
        let fm = FileManager.default
        try? fm.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        // Nama sudah dipakai → "foto (2).jpg".
        var final = Self.folder.appendingPathComponent(name)
        let base = final.deletingPathExtension().lastPathComponent, ext = final.pathExtension
        var n = 2
        while fm.fileExists(atPath: final.path) || transfers.values.contains(where: { $0.final == final }) {
            final = Self.folder.appendingPathComponent(ext.isEmpty ? "\(base) (\(n))" : "\(base) (\(n)).\(ext)")
            n += 1
        }
        let part = Self.folder.appendingPathComponent(".\(UUID().uuidString).part")
        guard fm.createFile(atPath: part.path, contents: nil), let handle = try? FileHandle(forWritingTo: part) else {
            notify("Gagal menerima \(name)", "Folder Downloads/Keconnect tidak bisa ditulis.", reveal: [])
            return
        }
        if (message["index"] as? Int ?? 0) == 0 { received = [] }
        let index = message["index"] as? Int ?? 0, count = message["count"] as? Int ?? 1
        transfers[id] = Transfer(phone: phone, part: part, final: final, handle: handle,
                                 size: message["size"] as? Int ?? 0, last: index >= count - 1)
    }

    private func end(_ id: String, phone: String) {
        guard let t = transfers.removeValue(forKey: id), t.phone == phone else { return }
        try? t.handle.close()
        do { try FileManager.default.moveItem(at: t.part, to: t.final) } catch {
            try? FileManager.default.removeItem(at: t.part)
            return
        }
        received.append(t.final)
        guard t.last else { return }
        let names = received.map(\.lastPathComponent)
        notify("Diterima dari HP", names.count == 1 ? names[0] : "\(names.count) file di Downloads/Keconnect", reveal: received)
        received = []
    }

    private func fail(_ id: String) {
        guard let t = transfers.removeValue(forKey: id) else { return }
        try? t.handle.close()
        try? FileManager.default.removeItem(at: t.part)
        notify("Gagal menerima \(t.final.lastPathComponent)", "Sambungan ke HP terputus.", reveal: [])
    }

    private func notify(_ title: String, _ body: String, reveal: [URL]) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if !reveal.isEmpty {
            content.categoryIdentifier = PhoneNotifications.receivedCategory
            content.userInfo = ["reveal": reveal.map(\.path)]
        }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }
}
