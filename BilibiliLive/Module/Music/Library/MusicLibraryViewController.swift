//
//  MusicLibraryViewController.swift
//  BilibiliLive
//
//  B 站音乐资料库壳：左侧分类 + 右侧只读列表。
//

import SnapKit
import UIKit

final class MusicLibraryViewController: CategoryViewController {
    override func viewDidLoad() {
        categories = [
            CategoryDisplayModel(title: "收藏夹", contentVC: MusicLibraryPlaceholderViewController(title: "收藏夹")),
            CategoryDisplayModel(title: "合集", contentVC: MusicLibraryPlaceholderViewController(title: "合集")),
            CategoryDisplayModel(title: "稍后再看", contentVC: MusicLibraryPlaceholderViewController(title: "稍后再看")),
            CategoryDisplayModel(title: "历史记录", contentVC: MusicLibraryPlaceholderViewController(title: "历史记录")),
            CategoryDisplayModel(title: "关注 UP", contentVC: MusicLibraryPlaceholderViewController(title: "关注 UP")),
        ]
        super.viewDidLoad()
    }
}

/// 2a 骨架占位页；2b 起替换为真实只读列表。
final class MusicLibraryPlaceholderViewController: UIViewController, BLTabBarContentVCProtocol {
    private let categoryTitle: String
    private let requiresLogin: Bool
    private let messageLabel = UILabel()

    init(title: String, requiresLogin: Bool = true) {
        self.categoryTitle = title
        self.requiresLogin = requiresLogin
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        messageLabel.font = .systemFont(ofSize: 28, weight: .medium)
        messageLabel.textColor = UIColor(named: "titleColor") ?? .white
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        view.addSubview(messageLabel)
        messageLabel.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.leading.greaterThanOrEqualToSuperview().offset(40)
            make.trailing.lessThanOrEqualToSuperview().offset(-40)
        }
        refresh()
    }

    func reloadData() {
        refresh()
    }

    private func refresh() {
        if requiresLogin, !ApiRequest.isLogin() {
            messageLabel.text = "请先登录 B 站账号后使用「\(categoryTitle)」"
        } else {
            messageLabel.text = "「\(categoryTitle)」暂未接入"
        }
    }
}
