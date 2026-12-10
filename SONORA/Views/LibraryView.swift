import SwiftUI

// MARK: - 媒体库数据

/// 媒体库里的一首歌：来自歌单或下载，标记是否已下载
struct LibraryTrack: Identifiable {
    let track: MusicTrack
    let isDownloaded: Bool
    let addedAt: Date

    var id: String { track.id }
}

/// 媒体库聚合：把歌单歌曲和下载歌曲合并成“歌曲 / 歌手 / 专辑”三个维度
struct LibrarySnapshot {
    let songs: [LibraryTrack]

    static func build(playlists: [UserPlaylist], downloads: [DownloadRecord]) -> LibrarySnapshot {
        var order: [String] = []
        var map: [String: LibraryTrack] = [:]

        // 下载优先（带本地文件）
        for record in downloads {
            let key = record.id
            let track = record.musicTrack
            map[key] = LibraryTrack(track: track, isDownloaded: true, addedAt: record.downloadedAt)
            if !order.contains(key) { order.append(key) }
        }

        for playlist in playlists {
            for saved in playlist.tracks {
                let track = saved.musicTrack
                let key = track.id
                if let existing = map[key] {
                    map[key] = LibraryTrack(
                        track: existing.isDownloaded ? existing.track : track,
                        isDownloaded: existing.isDownloaded,
                        addedAt: existing.addedAt
                    )
                } else {
                    map[key] = LibraryTrack(track: track, isDownloaded: false, addedAt: playlist.updatedAt)
                    order.append(key)
                }
            }
        }

        let songs = order.compactMap { map[$0] }
        return LibrarySnapshot(songs: songs)
    }

    var artists: [(name: String, songs: [LibraryTrack])] {
        var groups: [String: [LibraryTrack]] = [:]
        for item in songs {
            let name = item.track.singer.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { continue }
            groups[name, default: []].append(item)
        }
        return groups
            .map { (name: $0.key, songs: $0.value) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var albums: [(name: String, artist: String, songs: [LibraryTrack])] {
        var groups: [String: [LibraryTrack]] = [:]
        for item in songs {
            let name = item.track.albumName.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { continue }
            groups[name, default: []].append(item)
        }
        return groups
            .map { (name: $0.key, artist: $0.value.first?.track.singer ?? "", songs: $0.value) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

// MARK: - 模糊匹配

enum LibrarySearch {
    /// 关键词按空格拆词，所有词都要出现在候选字段里（不区分大小写）
    static func matches(_ query: String, fields: [String]) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        let haystack = fields.joined(separator: " ").lowercased()
        let tokens = trimmed
            .lowercased()
            .split(whereSeparator: { $0 == " " || $0 == "\u{3000}" })
            .map(String.init)
        if tokens.isEmpty { return true }
        if haystack.contains(trimmed.lowercased()) { return true }
        return tokens.allSatisfy { haystack.contains($0) }
    }
}

// MARK: - 媒体库首页

enum LibraryPage: Hashable {
    case playlists
    case artists
    case albums
    case songs
    case downloads
}

struct LibraryView: View {
    @EnvironmentObject private var playlists: PlaylistStore
    @EnvironmentObject private var downloads: DownloadManager
    @EnvironmentObject private var coordinator: PlaybackCoordinator
    @State private var snapshot = LibrarySnapshot(songs: [])
    @State private var path: [LibraryPage] = []

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    NavigationLink(value: LibraryPage.playlists) {
                        LibraryCategoryRow(
                            icon: "music.note.list",
                            color: AM.accent,
                            title: "播放列表",
                            count: playlists.playlists.count
                        )
                    }
                    NavigationLink(value: LibraryPage.artists) {
                        LibraryCategoryRow(
                            icon: "music.mic",
                            color: Color(red: 0.95, green: 0.45, blue: 0.25),
                            title: "歌手",
                            count: snapshot.artists.count
                        )
                    }
                    NavigationLink(value: LibraryPage.albums) {
                        LibraryCategoryRow(
                            icon: "square.stack",
                            color: Color(red: 0.35, green: 0.55, blue: 0.95),
                            title: "专辑",
                            count: snapshot.albums.count
                        )
                    }
                    NavigationLink(value: LibraryPage.songs) {
                        LibraryCategoryRow(
                            icon: "music.note",
                            color: Color(red: 0.55, green: 0.35, blue: 0.85),
                            title: "歌曲",
                            count: snapshot.songs.count
                        )
                    }
                    NavigationLink(value: LibraryPage.downloads) {
                        LibraryCategoryRow(
                            icon: "arrow.down.circle",
                            color: Color(red: 0.25, green: 0.65, blue: 0.45),
                            title: "已下载",
                            count: downloads.records.count
                        )
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("媒体库")
            .navigationDestination(for: LibraryPage.self) { page in
                switch page {
                case .playlists: PlaylistsView()
                case .artists: LibraryArtistsView(snapshot: snapshot)
                case .albums: LibraryAlbumsView(snapshot: snapshot)
                case .songs: LibrarySongsView(snapshot: snapshot)
                case .downloads: DownloadsView()
                }
            }
            .task(id: refreshKey) {
                snapshot = LibrarySnapshot.build(
                    playlists: playlists.playlists,
                    downloads: downloads.records
                )
            }
            .task {
                #if DEBUG
                if let raw = ProcessInfo.processInfo.environment["LX_AUTO_LIBRARY_PAGE"] {
                    switch raw {
                    case "playlists": path = [.playlists]
                    case "artists": path = [.artists]
                    case "albums": path = [.albums]
                    case "songs": path = [.songs]
                    case "downloads": path = [.downloads]
                    default: break
                    }
                }
                #endif
            }
        }
    }

    private var refreshKey: String {
        let playlistPart = playlists.playlists.map { "\($0.id):\($0.tracks.count)" }.joined(separator: ",")
        let downloadPart = downloads.records.map(\.id).joined(separator: ",")
        return playlistPart + "|" + downloadPart
    }
}

struct LibraryCategoryRow: View {
    let icon: String
    let color: Color
    let title: String
    let count: Int

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(color, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            Text(title)
                .font(.system(size: 17))
            Spacer()
            Text("\(count)")
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - 歌曲

struct LibrarySongsView: View {
    let snapshot: LibrarySnapshot
    @EnvironmentObject private var coordinator: PlaybackCoordinator
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var downloads: DownloadManager
    @State private var query = ""

    private var filtered: [LibraryTrack] {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { return snapshot.songs }
        return snapshot.songs.filter {
            LibrarySearch.matches(query, fields: [$0.track.name, $0.track.singer, $0.track.albumName])
        }
    }

    var body: some View {
        Group {
            if snapshot.songs.isEmpty {
                ContentUnavailableView(
                    "媒体库还没有歌曲",
                    systemImage: "music.note",
                    description: Text("在搜索结果里添加到歌单或下载后，会出现在这里")
                )
            } else if filtered.isEmpty {
                ContentUnavailableView.search(text: query)
            } else {
                List {
                    ForEach(filtered) { item in
                        LibrarySongRow(item: item, queue: filtered.map(\.track))
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle("歌曲")
        .navigationBarTitleDisplayMode(.large)
        .searchable(text: $query, prompt: "搜索歌曲、歌手、专辑")
        .task {
            #if DEBUG
            if ProcessInfo.processInfo.environment["LX_AUTO_LIBRARY_PLAY"] == "1",
               let first = snapshot.songs.first {
                try? await Task.sleep(nanoseconds: 600_000_000)
                await coordinator.play(track: first.track, queue: snapshot.songs.map(\.track))
            }
            #endif
        }
    }
}

/// 统一的歌曲行：封面 + 歌名 + 歌手·专辑 + 已下载图标
struct LibrarySongRow: View {
    let item: LibraryTrack
    let queue: [MusicTrack]
    @EnvironmentObject private var coordinator: PlaybackCoordinator
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var downloads: DownloadManager

    private var isCurrent: Bool { player.current?.id == item.track.id }

    var body: some View {
        HStack(spacing: 12) {
            TrackCover(track: displayTrack, size: AM.rowCoverSize, cornerRadius: AM.coverCorner)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.track.name)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(isCurrent ? AM.accent : Color.primary)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if isCurrent {
                NowPlayingBars(isPlaying: player.isPlaying)
            }

            if item.isDownloaded {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(AM.accent)
                    .accessibilityLabel("已下载")
            }
        }
        .contentShape(Rectangle())
        .listRowSeparator(.hidden)
        .overlay(alignment: .bottom) {
            AMHairline().padding(.leading, AM.rowCoverSize + 12)
        }
        .onTapGesture {
            if player.current?.id == item.track.id {
                player.toggle()
            } else {
                Task { await coordinator.play(track: item.track, queue: queue) }
            }
        }
    }

    private var displayTrack: MusicTrack {
        var track = item.track
        if let record = downloads.records.first(where: {
            $0.id == track.id || ($0.platform == track.platform && $0.songmid == track.songmid)
        }) {
            track.localCoverURL = downloads.coverURL(record)
        }
        return track
    }

    private var subtitle: String {
        if item.track.albumName.isEmpty { return item.track.singer }
        return "\(item.track.singer) · \(item.track.albumName)"
    }
}

// MARK: - 歌手

struct LibraryArtistsView: View {
    let snapshot: LibrarySnapshot
    @State private var query = ""

    private var filtered: [(name: String, songs: [LibraryTrack])] {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { return snapshot.artists }
        return snapshot.artists.filter { LibrarySearch.matches(query, fields: [$0.name]) }
    }

    var body: some View {
        Group {
            if snapshot.artists.isEmpty {
                ContentUnavailableView("还没有歌手", systemImage: "music.mic")
            } else if filtered.isEmpty {
                ContentUnavailableView.search(text: query)
            } else {
                List {
                    ForEach(filtered, id: \.name) { artist in
                        NavigationLink {
                            LibrarySongsView(snapshot: LibrarySnapshot(songs: artist.songs))
                        } label: {
                            HStack(spacing: 12) {
                                Circle()
                                    .fill(Color.secondary.opacity(0.12))
                                    .frame(width: AM.rowCoverSize, height: AM.rowCoverSize)
                                    .overlay(
                                        Image(systemName: "person.fill")
                                            .foregroundStyle(.secondary)
                                    )
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(artist.name)
                                        .font(.system(size: 16, weight: .semibold))
                                        .lineLimit(1)
                                    Text("\(artist.songs.count) 首")
                                        .font(.system(size: 13))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 8)
                            }
                            .contentShape(Rectangle())
                        }
                        .listRowSeparator(.hidden)
                        .overlay(alignment: .bottom) {
                            AMHairline().padding(.leading, AM.rowCoverSize + 12)
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle("歌手")
        .searchable(text: $query, prompt: "搜索歌手")
    }
}

// MARK: - 专辑

struct LibraryAlbumsView: View {
    let snapshot: LibrarySnapshot
    @State private var query = ""

    private var filtered: [(name: String, artist: String, songs: [LibraryTrack])] {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { return snapshot.albums }
        return snapshot.albums.filter { LibrarySearch.matches(query, fields: [$0.name, $0.artist]) }
    }

    var body: some View {
        Group {
            if snapshot.albums.isEmpty {
                ContentUnavailableView("还没有专辑", systemImage: "square.stack")
            } else if filtered.isEmpty {
                ContentUnavailableView.search(text: query)
            } else {
                List {
                    ForEach(filtered, id: \.name) { album in
                        NavigationLink {
                            LibrarySongsView(snapshot: LibrarySnapshot(songs: album.songs))
                        } label: {
                            HStack(spacing: 12) {
                                TrackCover(track: album.songs[0].track, size: AM.rowCoverSize, cornerRadius: AM.coverCorner)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(album.name)
                                        .font(.system(size: 16, weight: .semibold))
                                        .lineLimit(1)
                                    Text("\(album.artist) · \(album.songs.count) 首")
                                        .font(.system(size: 13))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 8)
                            }
                            .contentShape(Rectangle())
                        }
                        .listRowSeparator(.hidden)
                        .overlay(alignment: .bottom) {
                            AMHairline().padding(.leading, AM.rowCoverSize + 12)
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle("专辑")
        .searchable(text: $query, prompt: "搜索专辑、歌手")
    }
}
