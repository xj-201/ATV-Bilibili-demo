//
//  MusicLibraryMapping.swift
//  BilibiliLive
//
//  各只读接口模型到 MusicLibraryItem 的统一映射。
//

import Foundation

private func musicLibraryURL(_ string: String?) -> URL? {
    guard let string, !string.isEmpty, let url = URL(string: string) else { return nil }
    return url.addSchemeIfNeed()
}

private func musicLibraryProgressBadge(progress: Int?, duration: Int?) -> String? {
    guard let progress, progress > 0, let duration, duration > 0 else { return nil }
    return "看到 \(TimeInterval(min(progress, duration)).timeString())"
}

extension MusicLibraryItem {
    static func parseDuration(_ text: String?) -> TimeInterval? {
        guard let text, !text.isEmpty else { return nil }
        let parts = text.split(separator: ":").compactMap { TimeInterval($0) }
        guard !parts.isEmpty else { return nil }
        return parts.reduce(0) { $0 * 60 + $1 }
    }

    static func from(favData data: FavData) -> MusicLibraryItem? {
        // 只保留普通视频（type=2），跳过番剧/音频等非视频资源
        guard data.ogv == nil, data.id > 0 else { return nil }
        if let type = data.type, type != 2 { return nil }
        return MusicLibraryItem(aid: data.id,
                                cid: nil,
                                page: nil,
                                title: data.title,
                                ownerName: data.upper.name,
                                pic: musicLibraryURL(data.cover),
                                avatar: musicLibraryURL(data.upper.face),
                                date: DateFormatter.stringFor(timestamp: data.pubtime),
                                duration: TimeInterval(data.duration),
                                playCount: data.cnt_info?.play,
                                danmakuCount: data.cnt_info?.danmaku)
    }

    static func from(toView data: ToViewData) -> MusicLibraryItem? {
        guard data.aid > 0 else { return nil }
        return MusicLibraryItem(aid: data.aid,
                                cid: data.cid,
                                page: nil,
                                title: data.title,
                                ownerName: data.owner.name,
                                pic: data.pic,
                                avatar: musicLibraryURL(data.owner.face),
                                date: DateFormatter.stringFor(timestamp: data.pubdate),
                                duration: TimeInterval(data.duration),
                                playCount: data.stat?.view,
                                danmakuCount: data.stat?.danmaku)
    }

    static func from(upSubmission data: WebRequest.MusicUpSubmission) -> MusicLibraryItem? {
        guard data.aid > 0 else { return nil }
        return MusicLibraryItem(aid: data.aid,
                                cid: nil,
                                page: nil,
                                title: data.title.removingHTMLTags(),
                                ownerName: data.author ?? "",
                                pic: data.pic,
                                avatar: nil,
                                date: DateFormatter.stringFor(timestamp: data.ctime),
                                duration: parseDuration(data.length),
                                playCount: data.play,
                                danmakuCount: data.danmaku)
    }
}
