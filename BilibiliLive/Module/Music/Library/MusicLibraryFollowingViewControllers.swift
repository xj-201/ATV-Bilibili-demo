//
//  MusicLibraryFollowingViewControllers.swift
//  BilibiliLive
//
//  关注 UP 主只读列表（两级导航：UP 列表 → UP 投稿列表；UP 项本身不入队）。
//

import UIKit

struct MusicLibraryUPItem: DisplayData, Hashable {
    let mid: Int
    let uname: String
    let face: URL?
    let sign: String?

    var title: String { uname }
    var ownerName: String { sign ?? "" }
    var pic: URL? { nil }
    var avatar: URL? { face }
}

final class MusicFollowingListViewController: MusicLibraryListViewController<MusicLibraryUPItem> {
    override var requiresLogin: Bool { true }
    override var emptyMessage: String { "暂无关注的 UP 主" }

    override func request(page: Int) async throws -> [MusicLibraryUPItem] {
        let users = try await WebRequest.requestMusicFollowings(page: page, pageSize: 20)
        return users.map {
            MusicLibraryUPItem(mid: $0.mid, uname: $0.uname, face: $0.face, sign: $0.sign)
        }
    }

    override func didSelectItem(_ item: MusicLibraryUPItem) {
        let vc = MusicUPSubmissionsViewController(mid: item.mid, upName: item.uname)
        vc.modalPresentationStyle = .fullScreen
        present(vc, animated: true)
    }
}

final class MusicUPSubmissionsViewController: MusicLibraryPlayableListViewController {
    private let mid: Int
    private let upName: String

    init(mid: Int, upName: String) {
        self.mid = mid
        self.upName = upName
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var emptyMessage: String { "该 UP 主暂无投稿" }
    override var sourceKind: MusicQueueSource.Kind { .upSubmissions }
    override var sourceID: String? { "\(mid)" }
    override var sourceTitle: String? { upName }

    override func requestPage(page: Int) async throws -> (items: [MusicLibraryItem], rawCount: Int) {
        let list = try await WebRequest.requestMusicUpSubmissions(mid: mid, page: page, pageSize: 20)
        return (list.compactMap { MusicLibraryItem.from(upSubmission: $0) }, list.count)
    }
}
