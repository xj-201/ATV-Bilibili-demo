//
//  MusicLibraryViewController.swift
//  BilibiliLive
//
//  B 站音乐资料库壳：左侧分类 + 右侧只读列表。
//

import UIKit

final class MusicLibraryViewController: CategoryViewController {
    override func viewDidLoad() {
        categories = [
            CategoryDisplayModel(title: "收藏夹", contentVC: MusicFavFolderListViewController()),
            CategoryDisplayModel(title: "合集", contentVC: MusicSeasonListViewController()),
            CategoryDisplayModel(title: "稍后再看", contentVC: MusicToViewListViewController()),
            CategoryDisplayModel(title: "历史记录", contentVC: MusicHistoryListViewController()),
            CategoryDisplayModel(title: "关注 UP", contentVC: MusicFollowingListViewController()),
        ]
        super.viewDidLoad()
    }
}
