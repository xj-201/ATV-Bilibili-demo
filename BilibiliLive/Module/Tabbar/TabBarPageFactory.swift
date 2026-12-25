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
            resultVC.onSelectVideo = { [weak resultVC] video in
                guard let resultVC else { return }
                let playerVC = MusicPlayerViewController(aid: video.aid,
                                                         title: video.title,
                                                         ownerName: video.author,
                                                         coverURL: video.pic)
                playerVC.modalPresentationStyle = .fullScreen
                resultVC.present(playerVC, animated: true)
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
}
