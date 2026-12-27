//
//  MusicQueueItemMapper.swift
//  BilibiliLive
//
//  音乐资料库列表项到播放队列条目的统一映射。
//

import Foundation

enum MusicQueueItemMapper {
    static let maxQueueItemCount = 200

    /// 统一入队映射：aid 必填；cid=0/nil 归一为 nil；保留 page。
    static func map(aid: Int?,
                    cid: Int? = nil,
                    page: Int? = nil,
                    title: String,
                    videoTitle: String? = nil,
                    artist: String,
                    duration: TimeInterval? = nil,
                    coverURL: URL? = nil) -> MusicQueueItem?
    {
        guard let aid, aid > 0 else { return nil }
        let normalizedCID = cid.flatMap { $0 > 0 ? $0 : nil }
        let normalizedPage = page.flatMap { $0 > 0 ? $0 : nil }
        return MusicQueueItem(aid: aid,
                              cid: normalizedCID,
                              page: normalizedPage,
                              title: title,
                              videoTitle: videoTitle,
                              artist: artist,
                              duration: duration,
                              coverURL: coverURL)
    }

    static func map(_ item: MusicLibraryItem) -> MusicQueueItem? {
        return map(aid: item.aid,
                   cid: item.cid,
                   page: item.page,
                   title: item.title,
                   videoTitle: item.videoTitle,
                   artist: item.ownerName,
                   duration: item.duration,
                   coverURL: item.pic)
    }

    /// 将已加载的全部列表项映射为队列（上限 200 条），并保证选中项在队列内。
    static func makeQueue(from items: [MusicLibraryItem],
                          selectedIndex: Int) -> (items: [MusicQueueItem], startIndex: Int)?
    {
        guard items.indices.contains(selectedIndex) else { return nil }
        var mappedItems = [MusicQueueItem]()
        var mappedSelectedIndex: Int?
        for (index, item) in items.enumerated() {
            guard let queueItem = map(item) else { continue }
            if index == selectedIndex {
                mappedSelectedIndex = mappedItems.count
            }
            mappedItems.append(queueItem)
        }
        guard let selected = mappedSelectedIndex else { return nil }
        return limitQueue(mappedItems, selectedIndex: selected)
    }

    /// 队列上限 200 条；超出时截取包含选中项的窗口。
    static func limitQueue(_ items: [MusicQueueItem],
                           selectedIndex: Int) -> (items: [MusicQueueItem], startIndex: Int)?
    {
        guard items.indices.contains(selectedIndex) else { return nil }
        let maxCount = maxQueueItemCount
        if items.count <= maxCount {
            return (items, selectedIndex)
        }
        let start = min(max(0, selectedIndex - maxCount / 2), items.count - maxCount)
        return (Array(items[start..<(start + maxCount)]), selectedIndex - start)
    }
}
