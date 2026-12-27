//
//  MusicMatcher.swift
//  BilibiliLive
//
//  把 B 站标题（常带 UP 名、画质、版本说明）清洗后，与歌词候选做打分。
//

import Foundation

struct MusicMatchScore {
    let total: Double
    let title: Double
    let artist: Double?
    let duration: Double?
    let versionPenalty: Double
    let acceptable: Bool
}

enum MusicMatcher {
    private static let noiseWords = [
        "4k", "8k", "1080p", "720p", "60fps", "hdr", "hi-res", "hires", "无损", "高音质",
        "高清", "超清", "蓝光", "修复版", "官方", "mv", "完整版", "纯享", "收藏版", "高清版",
    ]

    private static let versionFlags: [(flag: String, words: [String])] = [
        ("伴奏", ["伴奏", "instrumental", "karaoke", "off vocal"]),
        ("翻唱", ["翻唱", "cover", "翻自"]),
        ("remix", ["remix", "dj", "混音", "串烧"]),
        ("live", ["live", "现场", "演唱会"]),
        ("纯音乐", ["纯音乐", "钢琴版", "piano"]),
    ]

    static func primaryTitle(for track: MusicTrack) -> String {
        if track.title != track.videoTitle, !isGenericPartTitle(track.title) {
            return track.title
        }
        return track.videoTitle
    }

    static func queryVariants(for track: MusicTrack) -> [String] {
        var result = [String]()
        for raw in [track.title, track.videoTitle] {
            for cleaned in cleanTitleVariants(raw) where !cleaned.isEmpty && !result.contains(cleaned) {
                result.append(cleaned)
            }
        }
        return Array(result.prefix(3))
    }

    static func evaluate(track: MusicTrack, candidateTitle: String, candidateArtist: String?, candidateDuration: TimeInterval?) -> MusicMatchScore {
        let titleScore = titleSimilarity(track: track, candidate: candidateTitle)
        let rawArtistScore = artistSimilarity(trackArtist: track.artist, candidateArtist: candidateArtist)
        // UP 主名经常不是歌手名；相似度过低时按“未提供歌手”处理，避免拉低整首匹配分
        let artistScore = rawArtistScore.flatMap { $0 >= 0.35 ? $0 : nil }
        let durationScore = durationSimilarity(trackDuration: track.duration, candidateDuration: candidateDuration)
        let penalty = versionPenalty(track: track, candidateTitle: candidateTitle)

        let titleWeight = 0.70
        let artistWeight: Double = artistScore == nil ? 0 : 0.10
        let durationWeight: Double = durationScore == nil ? 0 : 0.20
        let totalWeight = titleWeight + artistWeight + durationWeight
        let raw = (titleScore * titleWeight
            + (artistScore ?? 0) * artistWeight
            + (durationScore ?? 0) * durationWeight) / totalWeight
        let total = max(0, min(1, raw - penalty))

        var acceptable = titleScore >= 0.50 && total >= 0.55
        if let durationScore, durationScore == 0, track.duration > 0 {
            acceptable = false
        }
        return MusicMatchScore(total: total,
                               title: titleScore,
                               artist: artistScore,
                               duration: durationScore,
                               versionPenalty: penalty,
                               acceptable: acceptable)
    }

    static func cleanTitle(_ raw: String) -> String {
        cleanTitleVariants(raw).first ?? ""
    }

    static func cleanTitleVariants(_ raw: String) -> [String] {
        var text = raw
            .replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"【[^】]*】"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"（[^）]*）"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\([^)]*\)"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\[[^\]]*\]"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"《([^》]*)》"#, with: "$1", options: .regularExpression)

        for noise in noiseWords {
            text = text.replacingOccurrences(of: noise, with: " ", options: [.caseInsensitive])
        }

        var result = [String]()
        func append(_ value: String) {
            let cleaned = normalizePart(value)
            if !cleaned.isEmpty, !result.contains(cleaned) {
                result.append(cleaned)
            }
        }

        let separators = [" - ", " – ", " — ", "｜", "|"]
        for separator in separators where text.contains(separator) {
            let parts = text.components(separatedBy: separator).map { normalizePart($0) }.filter { !$0.isEmpty }
            // “歌手 - 歌名”更常见，优先把最后一段作为歌名；同时保留其他段作为候选
            if let last = parts.last { append(last) }
            for part in parts where !isGenericPartTitle(part) { append(part) }
            break
        }
        append(text)
        return result
    }

    private static func normalizePart(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        text = text.replacingOccurrences(of: #"^\s*(?:p|P|第)\s*\d+\s*(?:p|P|集|话)?[\s:：-]*"#,
                                         with: "",
                                         options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func normalize(_ raw: String) -> String {
        let folded = raw.folding(options: [.widthInsensitive, .caseInsensitive], locale: .current)
        let scalars = folded.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }
        var view = String.UnicodeScalarView()
        view.append(contentsOf: scalars)
        return String(view)
    }

    private static func titleSimilarity(track: MusicTrack, candidate: String) -> Double {
        var best = 0.0
        for base in [track.title, track.videoTitle] {
            for variant in ([base] + cleanTitleVariants(base)) where !variant.isEmpty {
                best = max(best, similarity(variant, candidate))
            }
        }
        return best
    }

    private static func artistSimilarity(trackArtist: String, candidateArtist: String?) -> Double? {
        guard let candidateArtist, !candidateArtist.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        guard !trackArtist.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return similarity(trackArtist, candidateArtist)
    }

    private static func durationSimilarity(trackDuration: TimeInterval, candidateDuration: TimeInterval?) -> Double? {
        guard trackDuration > 0, let candidateDuration, candidateDuration > 0 else { return nil }
        let diff = abs(trackDuration - candidateDuration)
        let tolerance = max(45, trackDuration * 0.25)
        if diff > max(90, trackDuration * 0.35) {
            return 0
        }
        return max(0, 1 - diff / tolerance)
    }

    private static func versionPenalty(track: MusicTrack, candidateTitle: String) -> Double {
        let trackText = normalize(track.title + " " + track.videoTitle)
        let candidateText = normalize(candidateTitle)
        var penalty = 0.0
        for (_, words) in versionFlags {
            let trackHas = words.contains { trackText.contains(normalize($0)) }
            let candidateHas = words.contains { candidateText.contains(normalize($0)) }
            if trackHas != candidateHas {
                penalty += 0.10
            }
        }
        return min(0.25, penalty)
    }

    private static func similarity(_ a: String, _ b: String) -> Double {
        let left = normalize(a)
        let right = normalize(b)
        guard !left.isEmpty, !right.isEmpty else { return 0 }
        if left == right { return 1 }
        if left.contains(right) || right.contains(left) {
            let ratio = Double(min(left.count, right.count)) / Double(max(left.count, right.count))
            return max(0.75, ratio)
        }
        let distance = levenshtein(Array(left), Array(right))
        return max(0, 1 - Double(distance) / Double(max(left.count, right.count)))
    }

    private static func levenshtein(_ lhs: [Character], _ rhs: [Character]) -> Int {
        guard !lhs.isEmpty else { return rhs.count }
        guard !rhs.isEmpty else { return lhs.count }
        var previous = Array(0...rhs.count)
        var current = [Int](repeating: 0, count: rhs.count + 1)
        for i in 1...lhs.count {
            current[0] = i
            for j in 1...rhs.count {
                let cost = lhs[i - 1] == rhs[j - 1] ? 0 : 1
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
            }
            swap(&previous, &current)
        }
        return previous[rhs.count]
    }

    private static func isGenericPartTitle(_ title: String) -> Bool {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return true }
        let lower = trimmed.lowercased()
        if ["p1", "p2", "p3", "mv", "完整版", "高清", "纯享"].contains(lower) { return true }
        return lower.range(of: #"^(?:p|第)\s*\d+\s*(?:p|集|话)?$"#, options: .regularExpression) != nil
    }
}
