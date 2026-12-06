import Foundation
import UIKit

struct SearchService {
    static let shared = SearchService()

    private let session: URLSession

    private init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 30
        configuration.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 27_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) lx-music-mobile/2.0.0",
            "Accept": "application/json, text/plain, */*",
        ]
        session = URLSession(configuration: configuration)
    }

    func search(platform: MusicPlatform, keyword: String, page: Int, limit: Int = 30) async throws -> [MusicTrack] {
        switch platform {
        case .kw:
            return try await searchKW(keyword: keyword, page: page, limit: limit)
        case .kg:
            return try await searchKG(keyword: keyword, page: page, limit: limit)
        case .tx, .wy, .mg:
            throw AppError.message("同步歌单中的 \(platform.title) 歌曲可播放，但当前搜索只支持 KW/KG")
        }
    }

    // MARK: - 酷我

    private func searchKW(keyword: String, page: Int, limit: Int) async throws -> [MusicTrack] {
        var components = URLComponents(string: "http://search.kuwo.cn/r.s")
        components?.queryItems = [
            URLQueryItem(name: "client", value: "kt"),
            URLQueryItem(name: "all", value: keyword),
            URLQueryItem(name: "pn", value: String(max(0, page - 1))),
            URLQueryItem(name: "rn", value: String(limit)),
            URLQueryItem(name: "uid", value: "794762570"),
            URLQueryItem(name: "ver", value: "kwplayer_ar_9.2.2.1"),
            URLQueryItem(name: "vipver", value: "1"),
            URLQueryItem(name: "show_copyright_off", value: "1"),
            URLQueryItem(name: "newver", value: "1"),
            URLQueryItem(name: "ft", value: "music"),
            URLQueryItem(name: "cluster", value: "0"),
            URLQueryItem(name: "strategy", value: "2012"),
            URLQueryItem(name: "encoding", value: "utf8"),
            URLQueryItem(name: "rformat", value: "json"),
            URLQueryItem(name: "vermerge", value: "1"),
            URLQueryItem(name: "mobi", value: "1"),
            URLQueryItem(name: "issubtitle", value: "1"),
        ]
        guard let url = components?.url else { throw AppError.message("酷我搜索地址无效") }
        let data = try await request(url)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AppError.message("酷我搜索返回格式不正确")
        }
        let list = root["abslist"] as? [[String: Any]] ?? []
        return list.compactMap { item -> MusicTrack? in
            let rawID = stringValue(item["MUSICRID"])
            let songmid = rawID.replacingOccurrences(of: "MUSIC_", with: "")
            guard !songmid.isEmpty else { return nil }
            let name = stringValue(item["SONGNAME"]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return nil }
            let singer = stringValue(item["ARTIST"]).replacingOccurrences(of: "&", with: "、")
            let albumName = stringValue(item["ALBUM"])
            let albumId = stringValue(item["ALBUMID"])
            let seconds = Int(doubleValue(item["DURATION"]))
            let interval = Self.formatTime(seconds)
            let quality = Self.parseKWQuality(stringValue(item["N_MINFO"]))
            let payload: [String: Any] = [
                "source": "kw",
                "songmid": songmid,
                "name": name,
                "singer": singer,
                "albumName": albumName,
                "albumId": albumId,
                "interval": interval,
                "img": "",
                "types": quality.types,
                "_types": quality.details,
                "typeUrl": [String: Any](),
            ]
            return MusicTrack(
                platform: .kw,
                songmid: songmid,
                name: name,
                singer: singer,
                albumName: albumName,
                albumId: albumId,
                interval: interval,
                imageURL: nil,
                payload: payload
            )
        }
    }

    private static func parseKWQuality(_ text: String) -> (types: [[String: Any]], details: [String: Any]) {
        var types: [[String: Any]] = []
        var details: [String: Any] = [:]
        var seen = Set<String>()
        for part in text.split(separator: ";") {
            let fields = part.split(separator: ",")
            var bitrate = 0
            var size = ""
            for field in fields {
                let pair = field.split(separator: ":", maxSplits: 1).map(String.init)
                guard pair.count == 2 else { continue }
                if pair[0] == "bitrate" { bitrate = Int(pair[1]) ?? 0 }
                if pair[0] == "size" { size = pair[1] }
            }
            let type: String
            switch bitrate {
            case 4000: type = "flac24bit"
            case 2000: type = "flac"
            case 320: type = "320k"
            case 128: type = "128k"
            default: continue
            }
            guard seen.insert(type).inserted else { continue }
            types.append(["type": type, "size": size])
            details[type] = ["size": size]
        }
        if types.isEmpty {
            types = [["type": "128k", "size": ""]]
            details["128k"] = ["size": ""]
        }
        return (types, details)
    }

    // MARK: - 酷狗

    private func searchKG(keyword: String, page: Int, limit: Int) async throws -> [MusicTrack] {
        var components = URLComponents(string: "http://songsearch.kugou.com/song_search_v2")
        components?.queryItems = [
            URLQueryItem(name: "platform", value: "AndroidFilter"),
            URLQueryItem(name: "iscorrection", value: "1"),
            URLQueryItem(name: "keyword", value: keyword),
            URLQueryItem(name: "hifiquality", value: "0"),
            URLQueryItem(name: "pagesize", value: String(limit)),
            URLQueryItem(name: "PrivilegeFilter", value: "0"),
            URLQueryItem(name: "page", value: String(max(1, page))),
        ]
        guard let url = components?.url else { throw AppError.message("酷狗搜索地址无效") }
        let data = try await request(url)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let payload = root["data"] as? [String: Any],
              let list = payload["lists"] as? [[String: Any]] else {
            throw AppError.message("酷狗搜索返回格式不正确")
        }
        return list.compactMap { item -> MusicTrack? in
            let songmid = stringValue(item["Audioid"])
            guard !songmid.isEmpty else { return nil }
            let name = stringValue(item["OriSongName"]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return nil }
            let singers = (item["Singers"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
            let singer = singers.isEmpty ? stringValue(item["SingerName"]) : singers.joined(separator: "、")
            let albumName = stringValue(item["AlbumName"])
            let albumId = stringValue(item["AlbumID"])
            let seconds = Int(doubleValue(item["Duration"]))
            let interval = Self.formatTime(seconds)
            let hash = stringValue(item["FileHash"]).uppercased()
            let quality = Self.parseKGQuality(item)
            var imageText = stringValue(item["Image"]).replacingOccurrences(of: "{size}", with: "500")
            if imageText.hasPrefix("http://") {
                imageText = "https://" + String(imageText.dropFirst(7))
            }
            let imageURL = URL(string: imageText)
            var payload: [String: Any] = [
                "source": "kg",
                "songmid": songmid,
                "name": name,
                "singer": singer,
                "albumName": albumName,
                "albumId": albumId,
                "interval": interval,
                "img": imageText,
                "hash": hash,
                "albumAudioId": stringValue(item["MixSongID"]),
                "types": quality.types,
                "_types": quality.details,
                "typeUrl": [String: Any](),
            ]
            if let image = payload["img"] as? String, image.isEmpty {
                payload["img"] = ""
            }
            return MusicTrack(
                platform: .kg,
                songmid: songmid,
                name: name,
                singer: singer,
                albumName: albumName,
                albumId: albumId,
                interval: interval,
                imageURL: imageURL,
                payload: payload
            )
        }
    }

    private static func parseKGQuality(_ item: [String: Any]) -> (types: [[String: Any]], details: [String: Any]) {
        var types: [[String: Any]] = []
        var details: [String: Any] = [:]
        func add(_ type: String, hash: String, size: Int) {
            guard !hash.isEmpty, details[type] == nil else { return }
            let sizeText = size > 0 ? String(format: "%.1fM", Double(size) / 1_048_576) : ""
            types.append(["type": type, "size": sizeText])
            details[type] = ["hash": hash.uppercased(), "size": sizeText]
        }
        add("128k", hash: stringValue(item["FileHash"]), size: intValue(item["FileSize"]))
        add("320k", hash: stringValue(item["HQFileHash"]), size: intValue(item["HQFileSize"]))
        add("flac", hash: stringValue(item["SQFileHash"]), size: intValue(item["SQFileSize"]))
        add("flac24bit", hash: stringValue(item["ResFileHash"]), size: intValue(item["ResFileSize"]))
        if types.isEmpty {
            types = [["type": "128k", "size": ""]]
            details["128k"] = ["hash": stringValue(item["FileHash"]).uppercased(), "size": ""]
        }
        return (types, details)
    }

    // MARK: - HTTP

    private func request(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw AppError.message("搜索请求失败（HTTP \(code)）")
        }
        return data
    }

    private static func formatTime(_ seconds: Int) -> String {
        guard seconds > 0 else { return "00:00" }
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        let secs = seconds % 60
        if hours > 0 {
            return String(format: "%02d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }
}


@MainActor
final class CoverService {
    static let shared = CoverService()

    private var cache: [String: URL] = [:]
    private var failed: Set<String> = []
    private let imageCache = NSCache<NSString, UIImage>()
    private let session: URLSession

    private init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 15
        session = URLSession(configuration: configuration)
    }

    func clearCache() {
        cache.removeAll()
        failed.removeAll()
        imageCache.removeAllObjects()
    }

    func image(for track: MusicTrack) async -> UIImage? {
        let key = track.id as NSString
        if let cached = imageCache.object(forKey: key) { return cached }
        if let local = track.localCoverURL, let image = UIImage(contentsOfFile: local.path) {
            imageCache.setObject(image, forKey: key)
            return image
        }
        let sourceURL: URL?
        if let imageURL = track.imageURL {
            sourceURL = imageURL
        } else {
            sourceURL = await coverURL(for: track)
        }
        guard let url = sourceURL else { return nil }
        guard let (data, response) = try? await session.data(from: url),
              let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let image = UIImage(data: data) else { return nil }
        imageCache.setObject(image, forKey: key)
        return image
    }

    /// KW 搜索结果没有封面字段，需要通过 rid 换取图片地址；KG 已在结果里。
    func coverURL(for track: MusicTrack) async -> URL? {
        if track.platform == .kg {
            return track.imageURL
        }
        if let cached = cache[track.id] { return cached }
        if failed.contains(track.id) { return nil }
        var components = URLComponents(string: "http://artistpicserver.kuwo.cn/pic.web")
        components?.queryItems = [
            URLQueryItem(name: "corp", value: "kuwo"),
            URLQueryItem(name: "type", value: "rid_pic"),
            URLQueryItem(name: "pictype", value: "500"),
            URLQueryItem(name: "size", value: "500"),
            URLQueryItem(name: "rid", value: track.songmid),
        ]
        guard let url = components?.url else { return nil }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let text = String(data: data, encoding: .utf8) else {
                failed.insert(track.id)
                return nil
            }
            let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard value.hasPrefix("http"), let imageURL = URL(string: value) else {
                failed.insert(track.id)
                return nil
            }
            cache[track.id] = imageURL
            return imageURL
        } catch {
            failed.insert(track.id)
            return nil
        }
    }
}
