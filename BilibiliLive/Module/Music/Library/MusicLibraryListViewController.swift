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
        collectionVC.autoLoadMoreWhenFewItems = false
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

    /// 返回当前页映射后的列表项与接口原始条数；映射会过滤条目时由子类覆写 rawCount。
    func requestPage(page: Int) async throws -> (items: [T], rawCount: Int) {
        let result = try await request(page: page)
        return (result, result.count)
    }

    func didSelectItem(_ item: T) {}

    func isLastPage(_ result: [T], rawCount: Int) -> Bool {
        return rawCount == 0 || rawCount < collectionVC.pageSize - 5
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
        guard supportsPagination, !hasFinished else {
            collectionVC.finished = true
            collectionVC.resetLoading()
            return
        }
        guard !isLoading else { return }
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
                let pageResult = try await self.requestPage(page: targetPage)
                let result = pageResult.items
                let rawCount = pageResult.rawCount
                guard !Task.isCancelled, token == self.loadToken else {
                    if token == self.loadToken {
                        self.collectionVC.resetLoading()
                    }
                    return
                }
                let uniqueResult = self.uniqueItems(result)
                if replace {
                    self.items = uniqueResult
                    self.collectionVC.displayDatas = []
                    self.collectionVC.appendData(displayData: uniqueResult, rawCount: rawCount)
                } else {
                    let existing = Set(self.items)
                    let appended = uniqueResult.filter { !existing.contains($0) }
                    self.items.append(contentsOf: appended)
                    self.collectionVC.appendData(displayData: uniqueResult, rawCount: rawCount)
                }
                let isLast = !self.supportsPagination || self.isLastPage(uniqueResult, rawCount: rawCount)
                self.hasFinished = isLast
                self.collectionVC.finished = isLast
                if isLast {
                    self.collectionVC.resetLoading()
                }
                if self.items.isEmpty {
                    self.showStatusMessage(self.emptyMessage)
                } else {
                    self.statusLabel.isHidden = true
                }
            } catch is CancellationError {
                if token == self.loadToken {
                    self.collectionVC.resetLoading()
                }
                return
            } catch {
                guard token == self.loadToken else { return }
                Logger.warn("[music library] load failed: \(error)")
                if replace {
                    self.items = []
                    self.collectionVC.displayDatas = []
                    self.hasFinished = true
                    self.collectionVC.finished = true
                    self.showStatusMessage(self.loadErrorMessage(error))
                } else {
                    // 翻页失败时回退页码并复位 Feed 加载态，允许再次滚动到末尾重试
                    self.page = max(1, targetPage - 1)
                    self.hasFinished = false
                    self.collectionVC.finished = false
                    self.collectionVC.resetLoading()
                    self.showStatusMessage("加载更多失败，请稍后重试")
                }
            }
        }
    }

    /// 列表项去重，避免 replace 路径或接口重复条目进入播放队列。
    private func uniqueItems(_ source: [T]) -> [T] {
        var seen = Set<T>()
        return source.filter { seen.insert($0).inserted }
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
    /// 非空时由外部（如播放器内的合集模态）接管选中项，不再 present 第二个播放器。
    var onQueueSelected: (([MusicQueueItem], Int, MusicQueueSource?) -> Void)?

    override func didSelectItem(_ item: MusicLibraryItem) {
        guard let index = items.firstIndex(of: item) else { return }
        guard let result = MusicQueueItemMapper.makeQueue(from: items, selectedIndex: index) else {
            showStatusMessage("该条目缺少有效的视频 aid，无法播放")
            return
        }
        if let onQueueSelected {
            onQueueSelected(result.items, result.startIndex, makeQueueSource())
            return
        }
        let playerVC = MusicPlayerViewController(queue: result.items,
                                                 startIndex: result.startIndex,
                                                 source: makeQueueSource())
        playerVC.modalPresentationStyle = .fullScreen
        present(playerVC, animated: true)
    }
}
