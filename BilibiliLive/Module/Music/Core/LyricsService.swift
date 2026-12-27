//
//  LyricsService.swift
//  BilibiliLive
//
//  歌词 Provider 调度 + 本地 JSON 缓存。后续 QQ/酷狗/酷我 Provider 只需实现 LyricProvider 并加入 providers。
//

import CryptoKit
import Foundation

actor LyricsService {
    static let shared = LyricsService()

    private let providers: [LyricProvider] = [LRCLIBProvider()]
    private let cacheDirectory: URL
    private let cacheTTL: TimeInterval = 30 * 24 * 3600

    init() {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        cacheDirectory = base.appendingPathComponent("BiliMusicLyrics", isDirectory: true)
    }

    func lyrics(for track: MusicTrack) async -> LyricDoc? {
        let key = cacheKey(for: track)
        if let cached = readCache(key: key) {
            return cached
        }

        for provider in providers {
            do {
                if let doc = try await provider.fetchLyrics(for: track) {
                    writeCache(doc, key: key)
                    Logger.info("[music] lyrics matched by \(provider.name): \(doc.matchedTitle ?? "-") - \(doc.matchedArtist ?? "-")")
                    return doc
                }
            } catch is CancellationError {
                return nil
            } catch {
                Logger.warn("[music] lyrics provider \(provider.name) failed: \(error.localizedDescription)")
            }
        }
        return nil
    }

    private func cacheKey(for track: MusicTrack) -> String {
        let raw = "\(track.title)|\(track.videoTitle)|\(track.artist)|\(Int(track.duration.rounded()))"
        let digest = SHA256.hash(data: Data(raw.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private func cacheURL(for key: String) -> URL {
        cacheDirectory.appendingPathComponent(key).appendingPathExtension("json")
    }

    private func readCache(key: String) -> LyricDoc? {
        let url = cacheURL(for: key)
        guard let data = try? Data(contentsOf: url),
              let doc = try? JSONDecoder().decode(LyricDoc.self, from: data)
        else { return nil }
        if Date().timeIntervalSince(doc.fetchedAt) > cacheTTL {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        return doc
    }

    private func writeCache(_ doc: LyricDoc, key: String) {
        do {
            try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(doc)
            try data.write(to: cacheURL(for: key), options: .atomic)
        } catch {
            Logger.warn("[music] lyrics cache write failed: \(error.localizedDescription)")
        }
    }
}
