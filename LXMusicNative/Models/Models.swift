import Foundation
import Combine

// MARK: - Platform / quality

enum MusicPlatform: String, CaseIterable, Identifiable, Codable {
    case kw
    case kg

    var id: String { rawValue }

    var title: String {
        switch self {
        case .kw: return "酷我"
        case .kg: return "酷狗"
        }
    }
}

enum AudioQuality: String, CaseIterable, Identifiable, Codable {
    case k128 = "128k"
    case k320 = "320k"
    case flac = "flac"
    case flac24bit = "flac24bit"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .k128: return "标准 128k"
        case .k320: return "高品 320k"
        case .flac: return "无损 FLAC"
        case .flac24bit: return "Hi-Res 无损"
        }
    }

    var rank: Int {
        switch self {
        case .k128: return 0
        case .k320: return 1
        case .flac: return 2
        case .flac24bit: return 3
        }
    }
}

// MARK: - Track

struct MusicTrack: Identifiable {
    let platform: MusicPlatform
    let songmid: String
    let name: String
    let singer: String
    let albumName: String
    let albumId: String
    let interval: String
    var imageURL: URL?
    /// 下载歌曲的本地封面文件（离线可用）。
    var localCoverURL: URL? = nil
    /// 完整 LX musicInfo，播放时原样交给音源脚本。
    let payload: [String: Any]

    var id: String { "\(platform.rawValue)_\(songmid)" }

    var subtitle: String {
        albumName.isEmpty ? singer : "\(singer) · \(albumName)"
    }

    var duration: TimeInterval {
        if let value = payload["_interval"] as? NSNumber {
            return value.doubleValue
        }
        let parts = interval.split(separator: ":").compactMap { Double($0) }
        if parts.count == 3 { return parts[0] * 3600 + parts[1] * 60 + parts[2] }
        if parts.count == 2 { return parts[0] * 60 + parts[1] }
        return 0
    }

    var qualityOptions: [AudioQuality] {
        let types = (payload["types"] as? [[String: Any]])?.compactMap { $0["type"] as? String } ?? []
        let set = Set(types)
        let options = AudioQuality.allCases.filter { set.contains($0.rawValue) }
        return options.isEmpty ? [.k128] : options
    }

    /// 优先使用偏好音质；没有对应音质时，使用当前歌曲可用的最高音质。
    /// allowed 用于进一步限制音源实际支持的音质。
    func effectiveQuality(preferred: AudioQuality, allowed: Set<AudioQuality>? = nil) -> AudioQuality {
        var options = qualityOptions
        if let allowed, !allowed.isEmpty {
            let filtered = options.filter { allowed.contains($0) }
            if !filtered.isEmpty { options = filtered }
        }
        if options.contains(preferred) { return preferred }
        return options.max(by: { $0.rank < $1.rank }) ?? .k128
    }
}

// MARK: - Source metadata

struct LXSourceCapability: Equatable {
    var actions: [String]
    var qualities: [String]
}

struct LXSourceInfo: Equatable {
    var name: String
    var version: String
    var author: String
    var sources: [String: LXSourceCapability]

    var supportedPlatforms: [MusicPlatform] {
        MusicPlatform.allCases.filter { sources[$0.rawValue] != nil }
    }

    var qualitySummary: String {
        let all = sources.values.flatMap(\.qualities)
        let unique = Array(Set(all)).sorted()
        return unique.joined(separator: " / ")
    }
}

struct StoredSource: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var version: String
    var author: String
    var fileName: String
    var createdAt: Date = Date()
}

// MARK: - Errors

enum AppError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        }
    }
}

// MARK: - JSON helpers

func stringValue(_ value: Any?) -> String {
    if let text = value as? String { return text }
    if let number = value as? NSNumber { return number.stringValue }
    return ""
}

func intValue(_ value: Any?) -> Int {
    if let number = value as? NSNumber { return number.intValue }
    if let text = value as? String { return Int(text) ?? 0 }
    return 0
}

func doubleValue(_ value: Any?) -> Double {
    if let number = value as? NSNumber { return number.doubleValue }
    if let text = value as? String { return Double(text) ?? 0 }
    return 0
}

// MARK: - Debug log (DEBUG only)

enum DebugLog {
    static func write(_ text: String) {
        #if DEBUG
        guard let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let url = directory.appendingPathComponent("lx-debug.log")
        let line = "\(Date().timeIntervalSince1970) \(text)\n"
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            try? handle.close()
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }
        #endif
    }
}


// MARK: - Downloads

struct DownloadRecord: Codable, Identifiable, Equatable {
    var id: String
    var platform: MusicPlatform
    var songmid: String
    var name: String
    var singer: String
    var albumName: String
    var albumId: String
    var interval: String
    var quality: String
    var fileName: String
    var coverFileName: String?
    var fileSize: Int64
    var downloadedAt: Date

    var musicTrack: MusicTrack {
        let payload: [String: Any] = [
            "source": platform.rawValue,
            "songmid": songmid,
            "name": name,
            "singer": singer,
            "albumName": albumName,
            "albumId": albumId,
            "interval": interval,
            "types": [["type": quality]],
            "_types": [quality: [String: Any]()],
            "typeUrl": [String: Any](),
        ]
        return MusicTrack(
            platform: platform,
            songmid: songmid,
            name: name,
            singer: singer,
            albumName: albumName,
            albumId: albumId,
            interval: interval,
            imageURL: nil,
            localCoverURL: nil,
            payload: payload
        )
    }
}

@MainActor
final class DownloadManager: ObservableObject {
    @Published private(set) var records: [DownloadRecord] = []
    @Published private(set) var activeIDs: Set<String> = []
    @Published var errorMessage: String?

    private let directory: URL
    private let metadataURL: URL
    private let fileManager = FileManager.default

    init() {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        directory = base.appendingPathComponent("LXMusicDownloads", isDirectory: true)
        metadataURL = directory.appendingPathComponent("downloads.json")
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        load()
    }

    func isDownloaded(_ track: MusicTrack) -> Bool {
        records.contains { $0.id == track.id }
    }

    func isDownloading(_ track: MusicTrack) -> Bool {
        activeIDs.contains(track.id)
    }

    func fileURL(_ record: DownloadRecord) -> URL {
        directory.appendingPathComponent(record.fileName)
    }

    func coverURL(_ record: DownloadRecord) -> URL? {
        guard let name = record.coverFileName else { return nil }
        let url = directory.appendingPathComponent(name)
        return fileManager.fileExists(atPath: url.path) ? url : nil
    }

    func download(track: MusicTrack, source: SourceManager) async {
        guard !activeIDs.contains(track.id) else { return }
        guard source.info != nil else {
            errorMessage = "请先在「音源」页加载音源"
            return
        }
        activeIDs.insert(track.id)
        errorMessage = nil
        defer { activeIDs.remove(track.id) }

        do {
            let preferredRaw = UserDefaults.standard.string(forKey: "lx.downloadQuality") ?? AudioQuality.k320.rawValue
            let preferred = AudioQuality(rawValue: preferredRaw) ?? .k320
            let allowed = source.supportedQualities(for: track.platform)
            let quality = track.effectiveQuality(preferred: preferred, allowed: allowed)
            let urlString = try await source.musicURL(for: track, quality: quality)
            guard let remoteURL = URL(string: urlString) else {
                throw AppError.message("音源返回的下载地址无效")
            }
            let (tempURL, response) = try await URLSession.shared.download(from: remoteURL)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw AppError.message("下载失败（HTTP \((response as? HTTPURLResponse)?.statusCode ?? -1)）")
            }
            let fileExtension = Self.fileExtension(for: remoteURL, mimeType: http.mimeType)
            let fileName = "\(track.id).\(fileExtension)"
            let destination = directory.appendingPathComponent(fileName)
            if fileManager.fileExists(atPath: destination.path) {
                try? fileManager.removeItem(at: destination)
            }
            try fileManager.moveItem(at: tempURL, to: destination)
            let attributes = try? fileManager.attributesOfItem(atPath: destination.path)
            let size = (attributes?[.size] as? NSNumber)?.int64Value ?? 0

            var coverFileName: String?
            let coverSource: URL?
            if let imageURL = track.imageURL {
                coverSource = imageURL
            } else {
                coverSource = await CoverService.shared.coverURL(for: track)
            }
            if let coverURL = coverSource {
                if let (data, _) = try? await URLSession.shared.data(from: coverURL), !data.isEmpty {
                    let name = "\(track.id).jpg"
                    try? data.write(to: directory.appendingPathComponent(name), options: [.atomic])
                    coverFileName = name
                }
            }

            if let old = records.first(where: { $0.id == track.id }) {
                try? fileManager.removeItem(at: fileURL(old))
                if let oldCover = old.coverFileName {
                    try? fileManager.removeItem(at: directory.appendingPathComponent(oldCover))
                }
            }
            let record = DownloadRecord(
                id: track.id,
                platform: track.platform,
                songmid: track.songmid,
                name: track.name,
                singer: track.singer,
                albumName: track.albumName,
                albumId: track.albumId,
                interval: track.interval,
                quality: quality.rawValue,
                fileName: fileName,
                coverFileName: coverFileName,
                fileSize: size,
                downloadedAt: Date()
            )
            records.removeAll { $0.id == track.id }
            records.insert(record, at: 0)
            save()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func remove(_ record: DownloadRecord) {
        try? fileManager.removeItem(at: fileURL(record))
        if let cover = record.coverFileName {
            try? fileManager.removeItem(at: directory.appendingPathComponent(cover))
        }
        records.removeAll { $0.id == record.id }
        save()
    }

    func remove(at offsets: IndexSet) {
        let targets = offsets.compactMap { records.indices.contains($0) ? records[$0] : nil }
        targets.forEach { remove($0) }
    }

    func dismissError() { errorMessage = nil }

    private func load() {
        guard let data = try? Data(contentsOf: metadataURL),
              let decoded = try? JSONDecoder().decode([DownloadRecord].self, from: data) else { return }
        records = decoded.filter { fileManager.fileExists(atPath: fileURL($0).path) }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(records) else { return }
        try? data.write(to: metadataURL, options: [.atomic])
    }

    private static func fileExtension(for url: URL, mimeType: String?) -> String {
        let pathExtension = url.pathExtension.lowercased()
        if ["mp3", "flac", "m4a", "aac"].contains(pathExtension) { return pathExtension }
        if let mimeType {
            if mimeType.contains("flac") { return "flac" }
            if mimeType.contains("mpeg") || mimeType.contains("mp3") { return "mp3" }
            if mimeType.contains("mp4") || mimeType.contains("aac") { return "m4a" }
        }
        return "mp3"
    }
}
