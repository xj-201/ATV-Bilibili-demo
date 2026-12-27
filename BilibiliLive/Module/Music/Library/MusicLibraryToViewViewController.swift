//
//  MusicLibraryToViewViewController.swift
//  BilibiliLive
//
//  稍后再看只读列表（一次性加载）。
//

import UIKit

final class MusicToViewListViewController: MusicLibraryPlayableListViewController {
    override var requiresLogin: Bool { true }
    override var supportsPagination: Bool { false }
    override var emptyMessage: String { "稍后再看暂无视频" }
    override var sourceKind: MusicQueueSource.Kind { .toView }
    override var sourceTitle: String? { "稍后再看" }

    override func request(page: Int) async throws -> [MusicLibraryItem] {
        guard page == 1 else { return [] }
        let list = try await WebRequest.requestToView()
        return list.compactMap { MusicLibraryItem.from(toView: $0) }
    }
}
