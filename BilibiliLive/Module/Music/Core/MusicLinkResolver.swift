//
//  MusicLinkResolver.swift
//  BilibiliLive
//
//  音乐搜索直达：解析 BV（12 位大小写敏感）、av123、bilibili.com 视频链接、
//  b23.tv 短链（HEAD 跟随重定向）与 ?p=N 分 P 参数。
//

import Foundation

enum MusicLinkResolver {
    struct Resolution: Equatable {
        let aid: Int
        let bvid: String?
        let page: Int?
    }

    /// 输入是否看起来像 B 站视频链接/BV/AV；用于区分普通搜索词与解析失败提示。
    static func looksLikeLink(_ rawInput: String) -> Bool {
        let input = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { return false }
        if parseIdentifier(input) != nil { return true }
        if let urlString = extractURLString(from: input),
           let url = makeURL(from: urlString),
           let host = url.host?.lowercased(),
           isBilibiliHost(host) || isB23Host(host)
        {
            return true
        }
        if input.range(of: "^BV[0-9A-Za-z]*$", options: .regularExpression) != nil {
            return true
        }
        if input.range(of: "^[aA][vV][0-9]+$", options: .regularExpression) != nil {
            return true
        }
        if input.hasPrefix("http://") || input.hasPrefix("https://") {
            return true
        }
        return false
    }

    static func resolve(_ rawInput: String) async -> Resolution? {
        let input = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { return nil }
        if let direct = parseIdentifier(input) {
            return direct
        }
        guard let urlString = extractURLString(from: input),
              let url = makeURL(from: urlString),
              let host = url.host?.lowercased()
        else { return nil }

        if isB23Host(host) {
            guard let finalURL = await resolveShortLink(url) else { return nil }
            return parseBilibiliURL(finalURL) ?? parseIdentifier(finalURL.absoluteString)
        }
        if isBilibiliHost(host) {
            return parseBilibiliURL(url)
        }
        return nil
    }

    // MARK: - Private

    private static func isBilibiliHost(_ host: String) -> Bool {
        return host == "bilibili.com" || host.hasSuffix(".bilibili.com")
    }

    private static func isB23Host(_ host: String) -> Bool {
        return host == "b23.tv" || host.hasSuffix(".b23.tv")
    }

    private static func extractURLString(from input: String) -> String? {
        if let range = input.range(of: #"https?://[^\s]+"#, options: .regularExpression) {
            let raw = String(input[range])
            return raw.trimmingCharacters(in: CharacterSet(charactersIn: "，。,.!！?？)）】"))
        }
        if input.range(of: #"^(?:www\.|m\.)?(?:bilibili\.com|b23\.tv)/"#, options: [.regularExpression, .caseInsensitive]) != nil {
            return "https://" + input
        }
        return nil
    }

    private static func makeURL(from string: String) -> URL? {
        if let url = URL(string: string), let host = url.host, !host.isEmpty {
            return url
        }
        if let url = URL(string: "https://" + string), let host = url.host, !host.isEmpty {
            return url
        }
        return nil
    }

    private static func parseIdentifier(_ raw: String) -> Resolution? {
        let input = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let bv = parseBV(input) { return bv }
        if let av = parseAV(input) { return av }
        return nil
    }

    private static func parseBV(_ input: String) -> Resolution? {
        guard input.count == 12,
              input.range(of: "^BV[0-9A-Za-z]{10}$", options: .regularExpression) != nil
        else { return nil }
        let aidValue = BvidConvertor.bv2av(bvid: input)
        guard aidValue > 0, aidValue <= UInt64(Int.max) else { return nil }
        // 通过反向转换校验字符集与大小写，避免非法 BV 被解析为错误 aid
        guard BvidConvertor.av2bv(avid: aidValue) == input else { return nil }
        return Resolution(aid: Int(aidValue), bvid: input, page: nil)
    }

    private static func parseAV(_ input: String) -> Resolution? {
        guard input.range(of: "^[aA][vV][0-9]+$", options: .regularExpression) != nil else { return nil }
        let digits = input.dropFirst(2)
        guard let aid = Int(digits), aid > 0 else { return nil }
        return Resolution(aid: aid, bvid: BvidConvertor.av2bv(avid: UInt64(aid)), page: nil)
    }

    private static func parseBilibiliURL(_ url: URL) -> Resolution? {
        let pathComponents = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
        guard let videoIndex = pathComponents.firstIndex(of: "video"),
              pathComponents.indices.contains(videoIndex + 1)
        else { return nil }
        let identifier = pathComponents[videoIndex + 1]
        guard let base = parseIdentifier(identifier) else { return nil }
        let page = parsePage(from: url)
        return Resolution(aid: base.aid, bvid: base.bvid, page: page ?? base.page)
    }

    private static func parsePage(from url: URL) -> Int? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let value = components.queryItems?.first(where: { $0.name == "p" })?.value,
              let page = Int(value), page > 0
        else { return nil }
        return page
    }

    private static func resolveShortLink(_ url: URL) async -> URL? {
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 10
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue(Keys.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(Keys.referer, forHTTPHeaderField: "Referer")
        request.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
                         forHTTPHeaderField: "Accept")
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            return response.url
        } catch {
            Logger.warn("[music link] b23 resolve failed: \(error)")
            return nil
        }
    }
}
