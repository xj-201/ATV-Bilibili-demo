//
//  MusicLibraryModels.swift
//  BilibiliLive
//
//  B 站音乐资料库列表的统一展示模型（只读列表项）。
//

import Foundation

struct MusicLibraryItem: PlayableData, Hashable {
    let aid: Int
    let cidValue: Int?
    let page: Int?
    let title: String
    let ownerName: String
    let videoTitle: String?
    let pic: URL?
    let avatar: URL?
    let date: String?
    let duration: TimeInterval?
    let playCount: Int?
    let danmakuCount: Int?
    let badgeText: String?

    init(aid: Int,
         cid: Int? = nil,
         page: Int? = nil,
         title: String,
         ownerName: String,
         videoTitle: String? = nil,
         pic: URL? = nil,
         avatar: URL? = nil,
         date: String? = nil,
         duration: TimeInterval? = nil,
         playCount: Int? = nil,
         danmakuCount: Int? = nil,
         badgeText: String? = nil)
    {
        self.aid = aid
        self.cidValue = cid
        self.page = page
        self.title = title
        self.ownerName = ownerName
        self.videoTitle = videoTitle
        self.pic = pic
        self.avatar = avatar
        self.date = date
        self.duration = duration
        self.playCount = playCount
        self.danmakuCount = danmakuCount
        self.badgeText = badgeText
    }

    var cid: Int {
        return cidValue ?? 0
    }

    var overlay: DisplayOverlay? {
        var leftItems = [DisplayOverlay.DisplayOverlayItem]()
        var rightItems = [DisplayOverlay.DisplayOverlayItem]()
        if let playCount {
            leftItems.append(DisplayOverlay.DisplayOverlayItem(icon: "play.rectangle", text: playCount == 0 ? "-" : playCount.numberString()))
        }
        if let danmakuCount {
            leftItems.append(DisplayOverlay.DisplayOverlayItem(icon: "list.bullet.rectangle", text: danmakuCount == 0 ? "-" : danmakuCount.numberString()))
        }
        if let badgeText, !badgeText.isEmpty {
            leftItems.append(DisplayOverlay.DisplayOverlayItem(icon: nil, text: badgeText))
        }
        if let duration, duration > 0 {
            rightItems.append(DisplayOverlay.DisplayOverlayItem(icon: nil, text: duration.timeString()))
        }
        if leftItems.isEmpty, rightItems.isEmpty {
            return nil
        }
        return DisplayOverlay(leftItems: leftItems, rightItems: rightItems)
    }
}
