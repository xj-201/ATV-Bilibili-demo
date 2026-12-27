//
//  LyricParser.swift
//  BilibiliLive
//
//  LRC 解析与翻译合并。只处理时间轴与文本，渲染留给 MusicLyricsView。
//

import Foundation

enum LyricParser {
    struct Parsed {
        var lines: [LyricLine]
        var offset: TimeInterval
    }

    private static let timestampRegex = try! NSRegularExpression(pattern: #"\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]"#)
    private static let offsetRegex = try! NSRegularExpression(pattern: #"\[offset:\s*([+-]?\d+)\]"#, options: [.caseInsensitive])
    private static let wordTagRegex = try! NSRegularExpression(pattern: #"<(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?>"#)

    static func parse(lrc: String, duration: TimeInterval = 0) -> Parsed {
        let offset = parseOffset(in: lrc)
        var entries = [(time: TimeInterval, text: String, words: [LyricWord]?)]()

        for rawLine in lrc.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }

            let nsLine = line as NSString
            let matches = timestampRegex.matches(in: line, range: NSRange(location: 0, length: nsLine.length))
            guard !matches.isEmpty else { continue }

            var text = timestampRegex.stringByReplacingMatches(in: line, range: NSRange(location: 0, length: nsLine.length), withTemplate: "")
            let (plainText, words) = parseWords(text)
            text = plainText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }

            for match in matches {
                guard let time = time(from: match, in: nsLine) else { continue }
                entries.append((time: time, text: text, words: words))
            }
        }

        entries.sort { $0.time < $1.time }

        var lines = [LyricLine]()
        for (index, entry) in entries.enumerated() {
            let nextStart = index + 1 < entries.count ? entries[index + 1].time : nil
            let end: TimeInterval
            if let nextStart, nextStart > entry.time {
                end = nextStart
            } else if duration > 0, duration > entry.time {
                end = duration
            } else {
                end = entry.time + 10
            }
            lines.append(LyricLine(start: entry.time,
                                   end: end,
                                   text: entry.text,
                                   translation: nil,
                                   romanization: nil,
                                   words: entry.words))
        }
        return Parsed(lines: lines, offset: offset)
    }

    static func parsePlain(text: String) -> [LyricLine] {
        text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { LyricLine(start: 0, end: nil, text: $0, translation: nil, romanization: nil, words: nil) }
    }

    static func mergeTranslation(base: [LyricLine], translation: String) -> [LyricLine] {
        let parsed = parse(lrc: translation).lines
        guard !parsed.isEmpty else { return base }
        var result = base
        for index in result.indices {
            if let match = parsed.first(where: { abs($0.start - result[index].start) < 0.2 }) {
                result[index].translation = match.text
            } else if result.count == parsed.count, parsed[index].text != result[index].text {
                result[index].translation = parsed[index].text
            }
        }
        return result
    }

    private static func parseOffset(in text: String) -> TimeInterval {
        let ns = text as NSString
        guard let match = offsetRegex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > 1
        else { return 0 }
        return (Double(ns.substring(with: match.range(at: 1))) ?? 0) / 1000
    }

    private static func time(from match: NSTextCheckingResult, in ns: NSString) -> TimeInterval? {
        guard match.numberOfRanges > 2,
              let minutes = Double(ns.substring(with: match.range(at: 1))),
              let seconds = Double(ns.substring(with: match.range(at: 2)))
        else { return nil }
        var fraction = 0.0
        if match.range(at: 3).location != NSNotFound {
            let raw = ns.substring(with: match.range(at: 3))
            fraction = (Double(raw) ?? 0) / pow(10, Double(raw.count))
        }
        return minutes * 60 + seconds + fraction
    }

    private static func parseWords(_ text: String) -> (String, [LyricWord]?) {
        let ns = text as NSString
        let matches = wordTagRegex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return (text, nil) }

        var words = [LyricWord]()
        var starts = [TimeInterval]()
        for match in matches {
            if let t = time(from: match, in: ns) {
                starts.append(t)
            }
        }
        var ranges = [NSRange]()
        for (index, match) in matches.enumerated() {
            let start = match.range.location + match.range.length
            let end = index + 1 < matches.count ? matches[index + 1].range.location : ns.length
            if end > start {
                ranges.append(NSRange(location: start, length: end - start))
            } else {
                ranges.append(NSRange(location: start, length: 0))
            }
        }
        for (index, range) in ranges.enumerated() {
            let word = ns.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !word.isEmpty, index < starts.count else { continue }
            let end = index + 1 < starts.count ? starts[index + 1] : nil
            words.append(LyricWord(start: starts[index], end: end, text: word))
        }
        let plain = wordTagRegex.stringByReplacingMatches(in: text,
                                                          range: NSRange(location: 0, length: ns.length),
                                                          withTemplate: "")
        return (plain, words.isEmpty ? nil : words)
    }
}
