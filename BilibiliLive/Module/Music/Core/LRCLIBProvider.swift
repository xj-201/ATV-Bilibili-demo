//
//  LRCLIBProvider.swift
//  BilibiliLive
//
//  LRCLIB 开放歌词源：无需登录，作为音乐模式的第一优先歌词来源。
//

import Foundation

struct LRCLIBProvider: LyricProvider {
    let name = "LRCLIB"

    func fetchLyrics(for track: MusicTrack) async throws -> LyricDoc? {
        let titles = MusicMatcher.queryVariants(for: track)
        guard !titles.isEmpty else { return nil }

        var candidates = [(LRCLIBTrackResult, MusicMatchScore)]()
        for title in titles {
            var results = try await search(trackName: title, artistName: track.artist)
            if !results.contains(where: { isAcceptable($0, for: track) }) {
                // UP 主名经常不是歌手名；带 artist 搜不到合适结果时退回只按歌名搜索
                let fallback = try await search(trackName: title, artistName: nil)
                results.append(contentsOf: fallback)
            }
            for item in results {
                guard let candidateTitle = item.trackName, !candidateTitle.isEmpty else { continue }
                let score = MusicMatcher.evaluate(track: track,
                                                  candidateTitle: candidateTitle,
                                                  candidateArtist: item.artistName,
                                                  candidateDuration: item.duration)
                guard score.acceptable else { continue }
                candidates.append((item, score))
            }
            if candidates.contains(where: { $0.1.total >= 0.8 }) {
                break
            }
        }

        guard let best = candidates.max(by: { lhs, rhs in
            if lhs.1.total == rhs.1.total {
                let lhsDiff = abs((lhs.0.duration ?? 0) - track.duration)
                let rhsDiff = abs((rhs.0.duration ?? 0) - track.duration)
                return lhsDiff > rhsDiff
            }
            return lhs.1.total < rhs.1.total
        }) else { return nil }

        let item = best.0
        if item.instrumental == true { return nil }

        var doc: LyricDoc
        if let synced = item.syncedLyrics?.trimmingCharacters(in: .whitespacesAndNewlines), !synced.isEmpty {
            let parsed = LyricParser.parse(lrc: synced, duration: track.duration)
            guard !parsed.lines.isEmpty else { return nil }
            doc = LyricDoc(lines: parsed.lines,
                           source: name,
                           providerID: item.id.map { String($0) },
                           providerOffset: parsed.offset,
                           isSynced: true,
                           fetchedAt: Date(),
                           matchedTitle: item.trackName,
                           matchedArtist: item.artistName,
                           matchedDuration: item.duration)
        } else if let plain = item.plainLyrics?.trimmingCharacters(in: .whitespacesAndNewlines), !plain.isEmpty {
            let lines = LyricParser.parsePlain(text: plain)
            guard !lines.isEmpty else { return nil }
            doc = LyricDoc(lines: lines,
                           source: name,
                           providerID: item.id.map { String($0) },
                           providerOffset: 0,
                           isSynced: false,
                           fetchedAt: Date(),
                           matchedTitle: item.trackName,
                           matchedArtist: item.artistName,
                           matchedDuration: item.duration)
        } else {
            return nil
        }
        return doc
    }

    private func isAcceptable(_ item: LRCLIBTrackResult, for track: MusicTrack) -> Bool {
        guard let title = item.trackName, !title.isEmpty else { return false }
        return MusicMatcher.evaluate(track: track,
                                     candidateTitle: title,
                                     candidateArtist: item.artistName,
                                     candidateDuration: item.duration).acceptable
    }

    private func search(trackName: String, artistName: String?) async throws -> [LRCLIBTrackResult] {
        try await WebRequest.requestLRCLIBTracks(trackName: trackName, artistName: artistName)
    }
}
