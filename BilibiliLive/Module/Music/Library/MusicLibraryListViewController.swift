//
//  MusicLibraryListViewController.swift
//  BilibiliLive
//
//  音乐资料库列表基类：复用 StandardVideoCollectionViewController 的加载/翻页模式，
//  统一处理未登录提示、空态、错误态与选中入队。
//

import SnapKit
import UIKit

class MusicLibraryListViewController<T: DisplayData>: UIViewController, BLTabBarContentVCProtocol {
    let collectionVC = FeedCollectionViewController()
    private(set) var items = [T]()
    private var page = 1
    private var isLoading = false
    private var hasFinished = false
    private var loadTask: Task<Void, Never>?
    private var loadToken = 0
    private let statusLabel = UILabel()

    var requiresLogin: Bool { false }
    var supportsPagination: Bool { true }
    var emptyMessage: String { "暂无内容" }
    var loginRequiredMessage: String { "请先登录 B 站账号后使用音乐资料库" }
    var sourceKind: MusicQueueSource.Kind { .unknown }
    var sourceID: String? { nil }
    var sourceTitle: String? { nil }
    var sourcePage: Int? { page }
    var sourceCursor: String? { nil }

    override var preferredFocusEnvironments: [UIFocusEnvironment] {
        return [collectionVC.collectionView]
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupCollectionView()
        collectionVC.show(in: self)
        setupStatusLabel()
        reloadData()
    }

    deinit {
        loadTask?.cancel()
    }

    func setupCollectionView() {
        collectionVC.pageSize = 20
        collectionVC.didSelect = { [weak self] record in
            guard let self, let item = record as? T else { return }
            self.didSelectItem(item)
        }
        collectionVC.loadMore = { [weak self] in
            self?.loadMore()
        }
    }

    private func setupStatusLabel() {
        statusLabel.font = .systemFont(ofSize: 28, weight: .medium)
        statusLabel.textColor = UIColor(named: "titleColor") ?? .white
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
        statusLabel.isHidden = true
        view.addSubview(statusLabel)
        statusLabel.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.leading.greaterThanOrEqualToSuperview().offset(40)
            make.trailing.lessThanOrEqualToSuperview().offset(-40)
        }
        view.bringSubviewToFront(statusLabel)
    }

    func request(page: Int) async throws -> [T] {
        return [T]()
    }

    func didSelectItem(_ item: T) {}

    func isLastPage(_ result: [T]) -> Bool {
        return result.isEmpty || result.count < collectionVC.pageSize - 5
    }

    func reloadData() {
        loadToken += 1
        loadTask?.cancel()
        isLoading = false
        hasFinished = false
        page = 1
        items = []
        collectionVC.displayDatas = []
        if requiresLogin, !ApiRequest.isLogin() {
            showStatusMessage(loginRequiredMessage)
            return
        }
        loadPage(1, replace: true)
    }

    private func loadMore() {
        guard supportsPagination, !hasFinished, !isLoading else { return }
        page += 1
        loadPage(page, replace: false)
    }

    private func loadPage(_ targetPage: Int, replace: Bool) {
        guard !isLoading else { return }
        isLoading = true
        loadToken += 1
        let token = loadToken
        statusLabel.isHidden = true
        loadTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if token == self.loadToken {
                    self.isLoading = false
                }
            }
            do {
                let result = try await self.request(page: targetPage)
                guard !Task.isCancelled, token == self.loadToken else { return }
                if replace {
                    self.items = result
                    self.collectionVC.displayDatas = result
                } else {
                    let existing = self.items
                    let appended = result.filter { !existing.contains($0) }
                    self.items.append(contentsOf: appended)
                    self.collectionVC.appendData(displayData: result)
                }
                if self.isLastPage(result) {
                    self.hasFinished = true
                }
                if self.items.isEmpty {
                    self.showStatusMessage(self.emptyMessage)
                } else {
                    self.statusLabel.isHidden = true
                }
            } catch is CancellationError {
                return
            } catch {
                guard token == self.loadToken else { return }
                Logger.warn("[music library] load failed: \(error)")
                if replace {
                    self.items = []
                    self.collectionVC.displayDatas = []
                    self.showStatusMessage(self.loadErrorMessage(error))
                } else {
                    self.hasFinished = true
                }
            }
        }
    }

    func makeQueueSource() -> MusicQueueSource? {
        guard sourceKind != .unknown else { return nil }
        return MusicQueueSource(kind: sourceKind,
                                id: sourceID,
                                title: sourceTitle,
                                page: sourcePage,
                                cursor: sourceCursor)
    }

    func showStatusMessage(_ text: String) {
        statusLabel.text = text
        statusLabel.isHidden = false
        view.bringSubviewToFront(statusLabel)
    }

    func loadErrorMessage(_ error: Error) -> String {
        if let requestError = error as? RequestError {
            switch requestError {
            case .networkFail:
                return "网络错误，请稍后重试"
            case let .statusFail(code, message):
                if code == -101 {
                    return "登录已失效，请重新登录"
                }
                return message.isEmpty ? "加载失败（\(code)）" : message
            case .decodeFail:
                return "数据解析失败，请稍后重试"
            }
        }
        return "加载失败，请稍后重试"
    }
}

class MusicLibraryPlayableListViewController: MusicLibraryListViewController<MusicLibraryItem> {
    override func didSelectItem(_ item: MusicLibraryItem) {
        guard let index = items.firstIndex(of: item) else { return }
        guard let result = MusicQueueItemMapper.makeQueue(from: items, selectedIndex: index) else {
            showStatusMessage("该条目缺少有效的视频 aid，无法播放")
            return
        }
        let playerVC = MusicPlayerViewController(queue: result.items,
                                                 startIndex: result.startIndex,
                                                 source: makeQueueSource())
        playerVC.modalPresentationStyle = .fullScreen
        present(playerVC, animated: true)
    }
}
