import SwiftUI

private final class BGTask: @unchecked Sendable {
    var id = UIBackgroundTaskIdentifier.invalid
}

/// Looks up album covers online for whatever the watch says is playing, and sends them back.
final class ArtworkManager: ObservableObject {

    private weak var ble: BluetoothManager?
    private var cache: [String: Data] = [:]
    private var inFlight: [String: Date] = [:]

    func attach(ble: BluetoothManager) {
        self.ble = ble
        ble.onFrame = { [weak self] type, payload in
            self?.handle(type: type, payload: payload)
        }
    }

    private func handle(type: UInt8, payload: Data) {
        guard type == 0x51, let text = String(data: payload, encoding: .utf8) else { return }
        let parts = text.components(separatedBy: "\n")
        let title = parts.first ?? ""
        let artist = parts.count > 1 ? parts[1] : ""
        if title.isEmpty { return }
        let key = (title + "|" + artist).lowercased()
        if let cached = cache[key] {
            reply(title: title, jpeg: cached)
            return
        }
        if let started = inFlight[key], Date().timeIntervalSince(started) < 15 { return }
        inFlight[key] = Date()
        let bg = BGTask()
        bg.id = UIApplication.shared.beginBackgroundTask(withName: "cover") {
            UIApplication.shared.endBackgroundTask(bg.id)
            bg.id = .invalid
        }
        lookup(title: title, artist: artist) { [weak self] data in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.inFlight[key] = nil
                if let data = data {
                    self.cache[key] = data
                }
                self.reply(title: title, jpeg: data ?? Data())
                if bg.id != .invalid {
                    UIApplication.shared.endBackgroundTask(bg.id)
                    bg.id = .invalid
                }
            }
        }
    }

    private func reply(title: String, jpeg: Data) {
        var payload = Data(title.utf8)
        payload.append(10)
        payload.append(jpeg)
        ble?.sendMessage(type: 0x42, payload: payload)
    }

    private func tokens(_ s: String) -> Set<String> {
        var t = s.lowercased()
        t = t.replacingOccurrences(of: "\\(.*?\\)|\\[.*?\\]", with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: "\\b(feat|ft|featuring)\\b.*", with: " ", options: .regularExpression)
        let parts = t.components(separatedBy: CharacterSet.alphanumerics.inverted)
        return Set(parts.filter { !$0.isEmpty })
    }

    private func score(wantTitle: Set<String>, wantArtist: Set<String>, title: String, artist: String) -> Double {
        let ct = tokens(title)
        if wantTitle.isEmpty || ct.isEmpty { return 0 }
        let common = Double(wantTitle.intersection(ct).count)
        let ts = common / Double(wantTitle.count) * 0.7 + common / Double(ct.count) * 0.3
        if ts < 0.6 { return 0 }
        var a = 0.0
        if !wantArtist.isEmpty {
            let ca = tokens(artist)
            if !ca.isEmpty {
                a = Double(wantArtist.intersection(ca).count) / Double(min(wantArtist.count, ca.count))
            }
            if a == 0 && ts < 0.95 { return 0 }
        }
        return ts * 2 + a + 0.01
    }

    private func smallJPEG(_ image: UIImage) -> Data? {
        let target = CGSize(width: 120, height: 120)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: target, format: format)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: 0.6)
    }

    private func fetchJSON(_ url: URL, completion: @escaping ([String: Any]?) -> Void) {
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        URLSession.shared.dataTask(with: req) { data, _, _ in
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                completion(nil)
                return
            }
            completion(json)
        }.resume()
    }

    private func fetchImage(_ urlString: String, completion: @escaping (Data?) -> Void) {
        guard let url = URL(string: urlString) else {
            completion(nil)
            return
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        URLSession.shared.dataTask(with: req) { data, _, _ in
            guard let data = data, let image = UIImage(data: data) else {
                completion(nil)
                return
            }
            completion(self.smallJPEG(image))
        }.resume()
    }

    private func lookup(title: String, artist: String, completion: @escaping (Data?) -> Void) {
        itunes(title: title, artist: artist) { [weak self] data in
            if let data = data {
                completion(data)
                return
            }
            guard let self = self else {
                completion(nil)
                return
            }
            self.deezer(title: title, artist: artist, completion: completion)
        }
    }

    private func itunes(title: String, artist: String, completion: @escaping (Data?) -> Void) {
        guard var comps = URLComponents(string: "https://itunes.apple.com/search") else {
            completion(nil)
            return
        }
        comps.queryItems = [
            URLQueryItem(name: "term", value: (artist + " " + title).trimmingCharacters(in: .whitespaces)),
            URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "15")
        ]
        guard let url = comps.url else {
            completion(nil)
            return
        }
        fetchJSON(url) { json in
            guard let results = json?["results"] as? [[String: Any]] else {
                completion(nil)
                return
            }
            let wt = self.tokens(title)
            let wa = self.tokens(artist)
            var best: String? = nil
            var bestScore = 0.0
            for item in results {
                guard let art = item["artworkUrl100"] as? String else { continue }
                let s = self.score(
                    wantTitle: wt,
                    wantArtist: wa,
                    title: item["trackName"] as? String ?? "",
                    artist: item["artistName"] as? String ?? ""
                )
                if s > bestScore {
                    bestScore = s
                    best = art
                }
            }
            guard let found = best else {
                completion(nil)
                return
            }
            self.fetchImage(found.replacingOccurrences(of: "100x100", with: "300x300"), completion: completion)
        }
    }

    private func deezer(title: String, artist: String, completion: @escaping (Data?) -> Void) {
        guard var comps = URLComponents(string: "https://api.deezer.com/search") else {
            completion(nil)
            return
        }
        comps.queryItems = [
            URLQueryItem(name: "q", value: (artist + " " + title).trimmingCharacters(in: .whitespaces)),
            URLQueryItem(name: "limit", value: "15")
        ]
        guard let url = comps.url else {
            completion(nil)
            return
        }
        fetchJSON(url) { json in
            guard let list = json?["data"] as? [[String: Any]] else {
                completion(nil)
                return
            }
            let wt = self.tokens(title)
            let wa = self.tokens(artist)
            var best: String? = nil
            var bestScore = 0.0
            for item in list {
                let album = item["album"] as? [String: Any]
                guard let art = album?["cover_medium"] as? String else { continue }
                let by = (item["artist"] as? [String: Any])?["name"] as? String ?? ""
                let s = self.score(wantTitle: wt, wantArtist: wa, title: item["title"] as? String ?? "", artist: by)
                if s > bestScore {
                    bestScore = s
                    best = art
                }
            }
            guard let found = best else {
                completion(nil)
                return
            }
            self.fetchImage(found, completion: completion)
        }
    }
}
