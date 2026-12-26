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

enum MusicAudioQuality: String, Codable, CaseIterable {
    case auto
    case lossless
    case high
    case medium
    case low

    var title: String {
        switch self {
        case .auto: return "自动"
        case .lossless: return "无损/杜比"
        case .high: return "高音质 AAC"
        case .medium: return "标准 AAC"
        case .low: return "低音质 AAC"
        }
    }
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

struct MusicQueueState: Codable {
    let items: [MusicQueueItem]
    let currentIndex: Int
}

enum MusicQueueStore {
    private static let key = "BiliMusic.queueState"

    static func save(items: [MusicQueueItem], currentIndex: Int) {
        guard !items.isEmpty else { return }
        let state = MusicQueueState(items: items, currentIndex: min(max(0, currentIndex), items.count - 1))
        guard let data = try? JSONEncoder().encode(state) else { return }
        UserDefaults.standard.set(data, forKey: key)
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
