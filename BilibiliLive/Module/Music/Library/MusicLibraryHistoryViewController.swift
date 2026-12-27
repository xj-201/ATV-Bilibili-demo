//
//  MusicLibraryHistoryViewController.swift
//  BilibiliLive
//
//  历史记录只读列表：cursor 分页，失败时回退到一次性历史接口并给出说明。
//

import UIKit

final class MusicHistoryListViewController: MusicLibraryPlayableListViewController {
    private var nextCursor: (max: Int, viewAt: Int, business: String)?
    private var sourceCursorValue: String?
    private var hasMore = true
    private var didFallback = false

    override var requiresLogin: Bool { true }
    override var emptyMessage: String { "暂无历史记录" }
    override var sourceKind: MusicQueueSource.Kind { .history }
    override var sourceTitle: String? { "历史记录" }
    override var sourceCursor: String? { sourceCursorValue }

    override func isLastPage(_ result: [MusicLibraryItem], rawCount: Int) -> Bool {
        return !hasMore
    }

    override func requestPage(page: Int) async throws -> (items: [MusicLibraryItem], rawCount: Int) {
        if page == 1 {
            nextCursor = nil
            sourceCursorValue = nil
            hasMore = true
            didFallback = false
            await MainActor.run {
                collectionVC.showHeader = false
                collectionVC.headerText = ""
            }
        }
        if didFallback {
            return ([], 0)
        }
        do {
            var attempts = 0
            while true {
                attempts += 1
                try Task.checkCancellation()
                let max = nextCursor?.max ?? 0
                let viewAt = nextCursor?.viewAt ?? 0
                let business = nextCursor?.business ?? "archive"
                let resp = try await WebRequest.requestMusicHistoryCursor(max: max,
                                                                           viewAt: viewAt,
                                                                           business: business,
                                                                           pageSize: 20)
                let rawList = resp.list ?? []
                let mapped = rawList.compactMap { MusicLibraryItem.from(historyItem: $0) }
                if let cursor = resp.cursor, let nextMax = cursor.max, nextMax > 0 {
                    let nextViewAt = cursor.view_at ?? 0
                    let nextBusiness = cursor.business ?? business
                    nextCursor = (nextMax, nextViewAt, nextBusiness)
                    sourceCursorValue = "\(nextMax),\(nextViewAt),\(nextBusiness)"
                    hasMore = true
                } else {
                    nextCursor = nil
                    sourceCursorValue = nil
                    hasMore = false
                }
                // 当前页全被过滤但游标仍有更多时继续向后取，避免首屏空白无法触发加载
                if !mapped.isEmpty || !hasMore || attempts >= 5 {
                    return (mapped, rawList.count)
                }
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            guard page == 1 else { throw error }
            Logger.warn("[music library] history cursor failed, fallback to one-shot history: \(error)")
            let fallback = try await WebRequest.requestMusicHistoryFallback(pageSize: 30)
            didFallback = true
            hasMore = false
            sourceCursorValue = nil
            await MainActor.run {
                collectionVC.showHeader = true
                collectionVC.headerText = "历史分页加载失败，已回退为一次性加载"
                collectionVC.collectionView.collectionViewLayout.invalidateLayout()
            }
            return (fallback.compactMap { MusicLibraryItem.from(historyData: $0) }, fallback.count)
        }
    }
}
