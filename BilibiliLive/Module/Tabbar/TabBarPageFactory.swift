//
//  TabBarPageFactory.swift
//  BilibiliLive
//
//  Created by yicheng on 2026/3/5.
//

import UIKit

class TabBarPageVCFactory {
    static func createVC(for page: TabBarPage) -> UIViewController {
        let vc: UIViewController
        switch page {
        case .live:
            vc = LiveViewController()
        case .feed:
            vc = RecommendViewController()
        case .music:
            let resultVC = SearchResultViewController()
            resultVC.videoOnlySearch = true
            resultVC.onSelectVideoList = { [weak resultVC] videos, index in
                guard let resultVC, videos.indices.contains(index) else { return }
                var mapped = [MusicQueueItem]()
                var mappedSelectedIndex: Int?
                for (videoIndex, video) in videos.enumerated() {
                    guard let item = MusicQueueItemMapper.map(aid: video.aid,
                                                              title: video.title,
                                                              videoTitle: video.title,
                                                              artist: video.author,
                                                              duration: Self.parseDuration(video.duration),
                                                              coverURL: video.pic)
                    else { continue }
                    if videoIndex == index {
                        mappedSelectedIndex = mapped.count
                    }
                    mapped.append(item)
                }
                guard let selectedIndex = mappedSelectedIndex,
                      let limited = MusicQueueItemMapper.limitQueue(mapped, selectedIndex: selectedIndex)
                else {
                    let alert = UIAlertController(title: "无法播放",
                                                  message: "该视频缺少有效的 aid",
                                                  preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: "知道了", style: .cancel))
                    resultVC.present(alert, animated: true)
                    return
                }
                let source = MusicQueueSource(kind: .search, title: resultVC.searchText)
                Self.presentMusicPlayer(queue: limited.items,
                                        startIndex: limited.startIndex,
                                        source: source,
                                        from: resultVC)
            }
            resultVC.onResumeMusicQueue = { [weak resultVC] state in
                guard let resultVC else { return }
                Self.presentMusicPlayer(queue: state.items,
                                        startIndex: state.currentIndex,
                                        source: state.source,
                                        resumePosition: state.lastPosition,
                                        from: resultVC)
            }
            resultVC.onOpenMusicLibrary = { [weak resultVC] in
                guard let resultVC else { return }
                Self.presentMusicLibrary(from: resultVC)
            }
            resultVC.onOpenMusicLink = { [weak resultVC] resolution in
                guard let resultVC else { return }
                Self.presentMusicLink(resolution, from: resultVC)
            }
            let searchVC = UISearchController(searchResultsController: resultVC)
            searchVC.searchResultsUpdater = resultVC
            searchVC.searchBar.placeholder = "搜索 B 站音乐"
            vc = UISearchContainerViewController(searchController: searchVC)
        case .tvRecommend:
            let tvRecommendVC = TVRecommendBrowserViewController()
            tvRecommendVC.modalPresentationStyle = .fullScreen
            vc = tvRecommendVC
        case .hot:
            vc = HotViewController()
        case .ranking:
            vc = RankingViewController()
        case .follows:
            vc = FollowsViewController()
        case .favorite:
            vc = FavoriteViewController()
        case .personal:
            let personalVC = PersonalViewController.create()
            personalVC.extendedLayoutIncludesOpaqueBars = true
            vc = personalVC
        case .search:
            let resultVC = SearchResultViewController()
            let searchVC = UISearchController(searchResultsController: resultVC)
            searchVC.searchResultsUpdater = resultVC
            vc = UISearchContainerViewController(searchController: searchVC)
        case .followBangumi:
            vc = FollowBangumiViewController()
        case .followUps:
            vc = FollowUpsViewController()
        case .toView:
            vc = ToViewViewController()
        case .history:
            vc = HistoryViewController()
        case .weeklyWatch:
            vc = WeeklyWatchViewController()
        }

        switch page {
        case .search:
            vc.tabBarItem.image = UIImage(systemName: "magnifyingglass")
            vc.tabBarItem.title = nil
        default:
            vc.tabBarItem.title = page.title
        }
        vc.tabBarItem.accessibilityIdentifier = page.rawValue
        return vc
    }

    private static func presentMusicPlayer(queue: [MusicQueueItem],
                                           startIndex: Int,
                                           source: MusicQueueSource? = nil,
                                           resumePosition: TimeInterval? = nil,
                                           from presenter: UIViewController)
    {
        let playerVC = MusicPlayerViewController(queue: queue,
                                                 startIndex: startIndex,
                                                 source: source,
                                                 resumePosition: resumePosition)
        playerVC.modalPresentationStyle = .fullScreen
        presenter.present(playerVC, animated: true)
    }

    private static func presentMusicLibrary(from presenter: UIViewController) {
        let libraryVC = MusicLibraryViewController()
        libraryVC.modalPresentationStyle = .fullScreen
        presenter.present(libraryVC, animated: true)
    }

    private static func presentMusicLink(_ resolution: MusicLinkResolver.Resolution, from presenter: UIViewController) {
        let title = resolution.bvid ?? "av\(resolution.aid)"
        guard let item = MusicQueueItemMapper.map(aid: resolution.aid,
                                                  page: resolution.page,
                                                  title: title,
                                                  artist: "B 站视频")
        else { return }
        let source = MusicQueueSource(kind: .link, title: title)
        presentMusicPlayer(queue: [item], startIndex: 0, source: source, from: presenter)
    }

    private static func parseDuration(_ text: String?) -> TimeInterval? {
        guard let text else { return nil }
        let parts = text.split(separator: ":").compactMap { TimeInterval($0) }
        guard !parts.isEmpty else { return nil }
        return parts.reduce(0) { $0 * 60 + $1 }
    }
}
