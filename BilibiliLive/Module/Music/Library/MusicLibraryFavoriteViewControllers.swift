//
//  MusicLibraryFavoriteViewControllers.swift
//  BilibiliLive
//
//  收藏夹只读列表：收藏夹列表 + 收藏夹内容分页。
//

import UIKit

struct MusicLibraryFolderItem: DisplayData, Hashable {
    let id: Int
    let title: String
    let mediaCount: Int?
    /// true 为自建收藏夹（fav/resource/list）；false 为已收藏的他人收藏夹（space/fav/season/list）。
    let isCreatedBySelf: Bool

    var ownerName: String {
        if let mediaCount {
            return "\(mediaCount) 个视频"
        }
        return isCreatedBySelf ? "收藏夹" : "已收藏"
    }

    var pic: URL? { nil }
}

final class MusicFavFolderListViewController: MusicLibraryListViewController<MusicLibraryFolderItem> {
    override var requiresLogin: Bool { true }
    override var supportsPagination: Bool { false }
    override var emptyMessage: String { "暂无收藏夹" }

    override func request(page: Int) async throws -> [MusicLibraryFolderItem] {
        guard page == 1 else { return [] }
        let created = try await WebRequest.requestFavVideosList()
        let collected = (try? await WebRequest.requestMusicCollectedFolders()) ?? []
        let createdItems = created.map {
            MusicLibraryFolderItem(id: $0.id, title: $0.title, mediaCount: nil, isCreatedBySelf: true)
        }
        var seenIDs = Set(createdItems.map(\.id))
        let collectedItems = collected
            .filter { $0.type != 21 && !seenIDs.contains($0.id) }
            .map {
                seenIDs.insert($0.id)
                return MusicLibraryFolderItem(id: $0.id,
                                              title: $0.title,
                                              mediaCount: $0.media_count,
                                              isCreatedBySelf: false)
            }
        return createdItems + collectedItems
    }

    override func didSelectItem(_ item: MusicLibraryFolderItem) {
        let vc = MusicFavContentViewController(folderID: item.id,
                                               folderTitle: item.title,
                                               isCreatedBySelf: item.isCreatedBySelf)
        vc.modalPresentationStyle = .fullScreen
        present(vc, animated: true)
    }
}

final class MusicFavContentViewController: MusicLibraryPlayableListViewController {
    private let folderID: Int
    private let folderTitle: String
    private let isCreatedBySelf: Bool

    init(folderID: Int, folderTitle: String, isCreatedBySelf: Bool) {
        self.folderID = folderID
        self.folderTitle = folderTitle
        self.isCreatedBySelf = isCreatedBySelf
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var requiresLogin: Bool { true }
    override var emptyMessage: String { "收藏夹暂无视频" }
    override var sourceKind: MusicQueueSource.Kind { .favorite }
    override var sourceID: String? { "\(folderID)" }
    override var sourceTitle: String? { folderTitle }

    override func requestPage(page: Int) async throws -> (items: [MusicLibraryItem], rawCount: Int) {
        let medias: [FavData]
        if isCreatedBySelf {
            medias = try await WebRequest.requestFavVideos(mid: String(folderID), page: page)
        } else {
            medias = try await WebRequest.requestFavSeason(seasonId: String(folderID), page: page)
        }
        return (medias.compactMap { MusicLibraryItem.from(favData: $0) }, medias.count)
    }
}
