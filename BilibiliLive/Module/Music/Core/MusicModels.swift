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
