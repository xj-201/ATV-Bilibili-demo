//
//  Settings+TabBar.swift
//  BilibiliLive
//
//  Created by yicheng on 2026/3/5.
//

import Foundation

extension Settings {
    enum TabBarPageSection: String, Codable, CaseIterable {
        case tabBar
        case personal

        var title: String {
            switch self {
            case .tabBar:
                return "导航栏"
            case .personal:
                return "我的页面"
            }
        }
    }

    struct TabBarPagePlacement: Codable, Hashable {
        var page: TabBarPage
        var section: TabBarPageSection
    }

    @UserDefaultCodable("Settings.tabBarPagePlacements", defaultValue: [])
    static var tabBarPagePlacements: [TabBarPagePlacement]

    @UserDefault("Settings.musicTabBarPlacementMigrated", defaultValue: false)
    static var musicTabBarPlacementMigrated: Bool

    // 导航栏
    static var tabBarPages: [TabBarPage] {
        normalizedPlacements.filter { $0.section == .tabBar }.map(\.page)
    }

    // 个人中心
    static var personalPages: [TabBarPage] {
        normalizedPlacements.filter { $0.section == .personal }.map(\.page)
    }

    // 初始化
    static func bootstrapTabBarPlacementModelIfNeeded() {
        if tabBarPagePlacements.isEmpty {
            tabBarPagePlacements = defaultPlacements
            musicTabBarPlacementMigrated = true
        } else {
            tabBarPagePlacements = normalize(tabBarPagePlacements,
                                             migrateMusicToTabBar: !musicTabBarPlacementMigrated)
            musicTabBarPlacementMigrated = true
        }
    }

    static func setPlacements(_ placements: [TabBarPagePlacement]) {
        tabBarPagePlacements = normalize(placements)
        NotificationCenter.default.post(name: .tabBarPagesDidChange, object: nil)
    }

    static var currentPlacements: [TabBarPagePlacement] {
        normalizedPlacements
    }

    static var defaultPlacements: [TabBarPagePlacement] {
        TabBarPage.allConfigurablePages.map { page in
            let section: TabBarPageSection = TabBarPage.defaultTabBarPages.contains(page) ? .tabBar : .personal
            return .init(page: page, section: page.isFixedInTabBar ? .tabBar : section)
        }
    }

    // MARK: - Private

    private static var normalizedPlacements: [TabBarPagePlacement] {
        let source = tabBarPagePlacements.isEmpty ? defaultPlacements : tabBarPagePlacements
        let needsMigration = !musicTabBarPlacementMigrated
        let normalized = normalize(source, migrateMusicToTabBar: needsMigration)
        if needsMigration {
            musicTabBarPlacementMigrated = true
        }
        if normalized != source {
            tabBarPagePlacements = normalized
        }
        return normalized
    }

    // 标准化
    private static func normalize(_ placements: [TabBarPagePlacement],
                                  migrateMusicToTabBar: Bool = false) -> [TabBarPagePlacement]
    {
        var result = [TabBarPagePlacement]()
        var used = Set<TabBarPage>()

        for placement in placements {
            guard TabBarPage.allConfigurablePages.contains(placement.page), !used.contains(placement.page) else { continue }
            let section: TabBarPageSection = placement.page.isFixedInTabBar ? .tabBar : placement.section
            result.append(.init(page: placement.page, section: section))
            used.insert(placement.page)
        }

        for page in TabBarPage.allConfigurablePages where !used.contains(page) {
            let preferredSection: TabBarPageSection = TabBarPage.defaultTabBarPages.contains(page) ? .tabBar : .personal
            let tabBarCount = result.filter { $0.section == .tabBar }.count
            let section: TabBarPageSection
            if preferredSection == .tabBar, !page.isFixedInTabBar, tabBarCount >= 8 {
                section = .personal
            } else {
                section = preferredSection
            }
            result.append(.init(page: page, section: page.isFixedInTabBar ? .tabBar : section))
        }

        if migrateMusicToTabBar {
            ensureMusicInTabBar(&result)
        }

        if !result.contains(where: { $0.page == .personal && $0.section == .tabBar }) {
            result.removeAll { $0.page == .personal }
            result.append(.init(page: .personal, section: .tabBar))
        }

        return result
    }

    // 一次性升级：把老用户布局中的音乐入口移到导航栏；之后用户可自由移回个人页
    private static func ensureMusicInTabBar(_ result: inout [TabBarPagePlacement]) {
        guard let musicIndex = result.firstIndex(where: { $0.page == .music }),
              result[musicIndex].section != .tabBar
        else { return }

        if let rankingIndex = result.firstIndex(where: { $0.page == .ranking && $0.section == .tabBar }) {
            result[rankingIndex].section = .personal
        } else if result.filter({ $0.section == .tabBar }).count >= 8,
                  let demoteIndex = result.lastIndex(where: { $0.section == .tabBar && !$0.page.isFixedInTabBar })
        {
            result[demoteIndex].section = .personal
        }
        result[musicIndex].section = .tabBar
    }
}
