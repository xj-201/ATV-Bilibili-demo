//
//  MusicModels.swift
//  BilibiliLive
//
//  BiliMusic 并入 ATV-Bilibili-demo 的领域模型：只放音乐模式相关类型，不复用/改动原有视频模型。
//

import Foundation

struct MusicTrack: Codable, Hashable {
    let aid: Int
    let cid: Int
    let bvid: String?
    let title: String
    let videoTitle: String
    let artist: String
    let duration: TimeInterval
    let coverURL: URL?
}

struct MusicQueueItem: Codable, Hashable {
    let aid: Int
    var cid: Int?
    var page: Int?
    var title: String
    var videoTitle: String?
    var artist: String
    var duration: TimeInterval?
    var coverURL: URL?

    init(aid: Int,
         cid: Int? = nil,
         page: Int? = nil,
         title: String,
         videoTitle: String? = nil,
         artist: String,
         duration: TimeInterval? = nil,
         coverURL: URL? = nil)
    {
        self.aid = aid
        self.cid = cid
        self.page = page
        self.title = title
        self.videoTitle = videoTitle
        self.artist = artist
        self.duration = duration
        self.coverURL = coverURL
    }

    var displayTitle: String {
        title.isEmpty ? (videoTitle ?? "未知歌曲") : title
    }
}

/// 播放队列来源上下文（资料库列表/搜索/直达链接等）。
struct MusicQueueSource: Codable, Hashable {
    enum Kind: String, Codable, Equatable {
        case favorite
        case toView
        case upSubmissions
        case history
        case collectedSeason
        case ugcSeason
        case search
        case link
        case unknown
    }

    let kind: String
    let id: String?
    let title: String?
    let page: Int?
    let cursor: String?

    init(kind: Kind,
         id: String? = nil,
         title: String? = nil,
         page: Int? = nil,
         cursor: String? = nil)
    {
        self.kind = kind.rawValue
        self.id = id
        self.title = title
        self.page = page
        self.cursor = cursor
    }

    var kindValue: Kind {
        return Kind(rawValue: kind) ?? .unknown
    }

    /// 用于「继续播放」建议项等 UI 展示的来源名称。
    var displayKindName: String? {
        switch kindValue {
        case .favorite: return "收藏夹"
        case .toView: return "稍后再看"
        case .upSubmissions: return "UP 投稿"
        case .history: return "历史记录"
        case .collectedSeason: return "收藏合集"
        case .ugcSeason: return "合集"
        case .search: return "搜索"
        case .link: return "直达链接"
        case .unknown: return nil
        }
    }
}

struct MusicQueueState: Codable {
    let items: [MusicQueueItem]
    let currentIndex: Int
    var source: MusicQueueSource?
    var lastPosition: TimeInterval?
    var updatedAt: Date?

    init(items: [MusicQueueItem],
         currentIndex: Int,
         source: MusicQueueSource? = nil,
         lastPosition: TimeInterval? = nil,
         updatedAt: Date? = nil)
    {
        self.items = items
        self.currentIndex = currentIndex
        self.source = source
        self.lastPosition = lastPosition
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case items
        case currentIndex
        case source
        case lastPosition
        case updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        items = try container.decode([MusicQueueItem].self, forKey: .items)
        currentIndex = try container.decode(Int.self, forKey: .currentIndex)
        source = try container.decodeIfPresent(MusicQueueSource.self, forKey: .source)
        lastPosition = try container.decodeIfPresent(TimeInterval.self, forKey: .lastPosition)
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(items, forKey: .items)
        try container.encode(currentIndex, forKey: .currentIndex)
        try container.encodeIfPresent(source, forKey: .source)
        try container.encodeIfPresent(lastPosition, forKey: .lastPosition)
        try container.encodeIfPresent(updatedAt, forKey: .updatedAt)
    }
}

enum MusicQueueStore {
    private static let key = "BiliMusic.queueState"
    private static let maxItemCount = 200
    private static let throttleInterval: TimeInterval = 5
    private static var lastWriteDate: Date?

    static func save(items: [MusicQueueItem],
                     currentIndex: Int,
                     source: MusicQueueSource? = nil,
                     lastPosition: TimeInterval? = nil,
                     throttle: Bool = false)
    {
        guard !items.isEmpty else { return }
        let now = Date()
        if throttle, let lastWriteDate, now.timeIntervalSince(lastWriteDate) < throttleInterval {
            return
        }
        var limitedItems = items
        var limitedIndex = min(max(0, currentIndex), items.count - 1)
        if limitedItems.count > maxItemCount {
            let start = min(max(0, limitedIndex - maxItemCount / 2), limitedItems.count - maxItemCount)
            limitedItems = Array(limitedItems[start..<(start + maxItemCount)])
            limitedIndex -= start
        }
        let normalizedPosition: TimeInterval?
        if let lastPosition, lastPosition.isFinite {
            normalizedPosition = max(0, lastPosition)
        } else {
            normalizedPosition = nil
        }
        let state = MusicQueueState(items: limitedItems,
                                    currentIndex: limitedIndex,
                                    source: source,
                                    lastPosition: normalizedPosition,
                                    updatedAt: now)
        guard let data = try? JSONEncoder().encode(state) else { return }
        UserDefaults.standard.set(data, forKey: key)
        lastWriteDate = now
    }

    static func save(items: [MusicQueueItem], currentIndex: Int) {
        let existing = load()
        save(items: items,
             currentIndex: currentIndex,
             source: existing?.source,
             lastPosition: existing?.lastPosition)
    }

    static func load() -> MusicQueueState? {
        guard let data = UserDefaults.standard.data(forKey: key),
              let state = try? JSONDecoder().decode(MusicQueueState.self, from: data),
              !state.items.isEmpty
        else { return nil }
        return state
    }
}

struct LyricWord: Codable, Hashable {
    let start: TimeInterval
    let end: TimeInterval?
    let text: String
}

struct LyricLine: Codable, Hashable {
    var start: TimeInterval
    var end: TimeInterval?
    var text: String
    var translation: String?
    var romanization: String?
    var words: [LyricWord]?
}

struct LyricDoc: Codable {
    var lines: [LyricLine]
    var source: String
    var providerID: String?
    var providerOffset: TimeInterval
    var isSynced: Bool
    var fetchedAt: Date
    var matchedTitle: String?
    var matchedArtist: String?
    var matchedDuration: TimeInterval?
}

protocol LyricProvider {
    var name: String { get }
    func fetchLyrics(for track: MusicTrack) async throws -> LyricDoc?
}
