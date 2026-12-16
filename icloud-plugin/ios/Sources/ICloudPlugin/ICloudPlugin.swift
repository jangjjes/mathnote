import Foundation
import Capacitor

/// 수학노트 iCloud 백업 — 앱의 iCloud Drive 보관함(Documents)에 백업 파일을 쓰고 읽음
@objc(ICloudPlugin)
public class ICloudPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "ICloudPlugin"
    public let jsName = "MathnoteICloud"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "available", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "list", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "write", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "read", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "remove", returnType: CAPPluginReturnPromise)
    ]

    private let containerId = "iCloud.com.jaewon.mathnote"
    private let queue = DispatchQueue(label: "mathnote.icloud", qos: .utility)

    /// iCloud 보관함의 Documents 폴더 (iCloud에 로그인하지 않았거나 권한이 없으면 nil). 느릴 수 있어 늘 뒤쪽 줄에서 부름
    private func docs() -> URL? {
        guard let base = FileManager.default.url(forUbiquityContainerIdentifier: containerId) else { return nil }
        let dir = base.appendingPathComponent("Documents", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: nil)
        }
        return dir
    }

    private func safeName(_ call: CAPPluginCall) -> String? {
        guard let n = call.getString("name"), !n.isEmpty, !n.contains("/"), !n.hasPrefix(".") else { return nil }
        return n
    }

    @objc func available(_ call: CAPPluginCall) {
        queue.async {
            let signedIn = FileManager.default.ubiquityIdentityToken != nil
            let ok = signedIn && self.docs() != nil
            call.resolve(["available": ok, "signedIn": signedIn])
        }
    }

    @objc func list(_ call: CAPPluginCall) {
        queue.async {
            guard let dir = self.docs() else { call.reject("iCloud를 쓸 수 없어요"); return }
            let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey]
            let items = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: keys, options: [])) ?? []
            var out: [[String: Any]] = []
            for u in items {
                var name = u.lastPathComponent
                var cloudOnly = false
                // 아직 이 기기로 내려받지 않은 파일은 ".이름.icloud" 꼴로 보임
                if name.hasPrefix(".") && name.hasSuffix(".icloud") {
                    name = String(name.dropFirst().dropLast(7))
                    cloudOnly = true
                } else if name.hasPrefix(".") { continue }
                let v = try? u.resourceValues(forKeys: Set(keys))
                out.append([
                    "name": name,
                    "size": v?.fileSize ?? 0,
                    "time": (v?.contentModificationDate?.timeIntervalSince1970 ?? 0) * 1000,
                    "cloudOnly": cloudOnly
                ])
            }
            call.resolve(["files": out])
        }
    }

    @objc func write(_ call: CAPPluginCall) {
        guard let name = safeName(call), let b64 = call.getString("data"), let data = Data(base64Encoded: b64) else {
            call.reject("이름이나 내용이 없어요"); return
        }
        queue.async {
            guard let dir = self.docs() else { call.reject("iCloud를 쓸 수 없어요"); return }
            let url = dir.appendingPathComponent(name)
            var coordErr: NSError?
            var writeErr: Error?
            NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: url, options: .forReplacing, error: &coordErr) { u in
                do { try data.write(to: u, options: .atomic) } catch { writeErr = error }
            }
            if let e = coordErr ?? (writeErr as NSError?) { call.reject(e.localizedDescription); return }
            call.resolve(["name": name, "size": data.count])
        }
    }

    @objc func read(_ call: CAPPluginCall) {
        guard let name = safeName(call) else { call.reject("이름이 없어요"); return }
        queue.async {
            guard let dir = self.docs() else { call.reject("iCloud를 쓸 수 없어요"); return }
            let url = dir.appendingPathComponent(name)
            let fm = FileManager.default
            if !fm.fileExists(atPath: url.path) {
                // iCloud에만 있는 파일이면 내려받기를 시작하고 최대 90초 기다림
                try? fm.startDownloadingUbiquitousItem(at: url)
                var waited = 0.0
                while !fm.fileExists(atPath: url.path) && waited < 90 {
                    Thread.sleep(forTimeInterval: 0.5); waited += 0.5
                }
            }
            guard fm.fileExists(atPath: url.path) else { call.reject("파일을 내려받지 못했어요"); return }
            var coordErr: NSError?
            var data: Data?
            NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: url, options: [], error: &coordErr) { u in
                data = try? Data(contentsOf: u)
            }
            guard let d = data else { call.reject(coordErr?.localizedDescription ?? "파일을 읽지 못했어요"); return }
            call.resolve(["data": d.base64EncodedString(), "size": d.count])
        }
    }

    @objc func remove(_ call: CAPPluginCall) {
        guard let name = safeName(call) else { call.reject("이름이 없어요"); return }
        queue.async {
            guard let dir = self.docs() else { call.reject("iCloud를 쓸 수 없어요"); return }
            let fm = FileManager.default
            let url = dir.appendingPathComponent(name)
            let ph = dir.appendingPathComponent("." + name + ".icloud")
            if fm.fileExists(atPath: url.path) { try? fm.removeItem(at: url) }
            else if fm.fileExists(atPath: ph.path) { try? fm.removeItem(at: ph) }
            call.resolve()
        }
    }
}
