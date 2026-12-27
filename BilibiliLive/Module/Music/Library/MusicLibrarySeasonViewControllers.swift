//
//  MusicLibrarySeasonViewControllers.swift
//  BilibiliLive
//
//  合集只读列表：已收藏合集（fav/season/list）+ 视频详情 ugc_season。
//  UP 空间合集接口（polymer/web-space/seasons_archives_list）按 D2 后置。
//

import UIKit

struct MusicLibrarySeasonItem: DisplayData, Hashable {
    let id: Int
    let title: String
    let mediaCount: Int?

    var ownerName: String {
        if let mediaCount {
            return "\(mediaCount) 个视频"
        }
        return "合集"
    }

    var pic: URL? { nil }
}

final class MusicSeasonListViewController: MusicLibraryListViewController<MusicLibrarySeasonItem> {
    override var requiresLogin: Bool { true }
    override var supportsPagination: Bool { false }
    override var emptyMessage: String { "暂无已收藏合集" }

    override func request(page: Int) async throws -> [MusicLibrarySeasonItem] {
        guard page == 1 else { return [] }
        let folders = try await WebRequest.requestMusicCollectedFolders()
        return folders
            .filter { $0.isSeason }
            .map { MusicLibrarySeasonItem(id: $0.id, title: $0.title, mediaCount: $0.media_count) }
    }

    override func didSelectItem(_ item: MusicLibrarySeasonItem) {
        let vc = MusicSeasonContentViewController(seasonID: item.id, title: item.title)
        vc.modalPresentationStyle = .fullScreen
        present(vc, animated: true)
    }
}

final class MusicSeasonContentViewController: MusicLibraryPlayableListViewController {
    private let seasonID: Int?
    private let sourceSeasonID: String?
    private let ugcEpisodes: [MusicLibraryItem]?
    private let seasonTitle: String

    init(seasonID: Int, title: String) {
        self.seasonID = seasonID
        self.sourceSeasonID = "\(seasonID)"
        self.ugcEpisodes = nil
        self.seasonTitle = title
        super.init(nibName: nil, bundle: nil)
    }

    init(ugcSeason: VideoDetail.Info.UgcSeason, ownerName: String) {
        self.seasonID = nil
        self.sourceSeasonID = "\(ugcSeason.id)"
        self.seasonTitle = ugcSeason.title
        self.ugcEpisodes = ugcSeason.sections
            .flatMap { $0.episodes }
            .compactMap { episode -> MusicLibraryItem? in
                guard episode.aid > 0 else { return nil }
                return MusicLibraryItem(aid: episode.aid,
                                        cid: episode.cid,
                                        page: nil,
                                        title: episode.title,
                                        ownerName: ownerName,
                                        pic: episode.arc.pic,
                                        avatar: nil,
                                        date: DateFormatter.stringFor(timestamp: episode.arc.ctime))
            }
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var requiresLogin: Bool { seasonID != nil }
    // space/fav/season/list 忽略 pn/ps 且一次返回全量；ugc_season 也为本地一次性数据，均不再翻页
    override var supportsPagination: Bool { false }
    override var emptyMessage: String { "合集暂无视频" }
    override var sourceKind: MusicQueueSource.Kind {
        return ugcEpisodes == nil ? .collectedSeason : .ugcSeason
    }
    override var sourceID: String? { sourceSeasonID }
    override var sourceTitle: String? { seasonTitle }

    override func requestPage(page: Int) async throws -> (items: [MusicLibraryItem], rawCount: Int) {
        if let ugcEpisodes {
            return (page == 1 ? ugcEpisodes : [], ugcEpisodes.count)
        }
        guard let seasonID else { return ([], 0) }
        let medias = try await WebRequest.requestFavSeason(seasonId: String(seasonID), page: page)
        return (medias.compactMap { MusicLibraryItem.from(favData: $0) }, medias.count)
    }
}
