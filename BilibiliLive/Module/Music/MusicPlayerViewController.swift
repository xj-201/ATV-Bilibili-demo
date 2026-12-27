//
//  MusicPlayerViewController.swift
//  BilibiliLive
//
//  音乐模式入口：只播放 B 站音频流，不显示视频。
//

import AVFoundation
import Kingfisher
import MediaPlayer
import SnapKit
import UIKit

final class MusicPlayerViewController: UIViewController {
    private var queue: [MusicQueueItem]
    private var currentIndex: Int
    private var source: MusicQueueSource?
    private var pendingResumePosition: TimeInterval?

    private var player: AVPlayer?
    private var resourceLoaderDelegate: BilibiliVideoResourceLoaderDelegate?
    private var loadTask: Task<Void, Never>?
    private var lyricsTask: Task<Void, Never>?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var failObserver: NSObjectProtocol?
    private var interruptionObserver: NSObjectProtocol?
    private var itemStatusObservation: NSKeyValueObservation?
    private var remoteCommandTokens = [(MPRemoteCommand, Any)]()
    private var wasPlayingBeforeInterruption = false
    private var isEnded = false
    private var isLoadingTrack = false
    private var loadFailed = false
    private var isRecovering = false
    private var isStoppingForExit = false
    private var isPresentingUgcSeason = false
    private var suppressAutoPlay = false
    private var recoveryAttempts = 0
    private var triedQualities = Set<MusicAudioQuality>()
    private var activeQuality: MusicAudioQuality = Settings.musicAudioQuality
    private var currentPages: [VideoPage] = []
    private var currentUgcSeason: VideoDetail.Info.UgcSeason?
    private var activeTrack: MusicTrack?
    private var currentDuration: TimeInterval = 0
    private var currentElapsed: TimeInterval = 0

    private let backgroundImageView = UIImageView()
    private let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .dark))
    private let leftPanel = UIView()
    private let lyricsView = MusicLyricsView()
    private let coverImageView = UIImageView()
    private let titleLabel = UILabel()
    private let artistLabel = UILabel()
    private let progressLabel = UILabel()
    private let statusLabel = UILabel()
    private let loadingIndicator = UIActivityIndicatorView(style: .large)
    private let prevButton = BLCustomTextButton()
    private let playPauseButton = BLCustomTextButton()
    private let nextButton = BLCustomTextButton()
    private let qualityButton = BLCustomTextButton()
    private let pageButton = BLCustomTextButton()
    private let seasonButton = BLCustomTextButton()
    private let secondaryStack = UIStackView()

    init(queue: [MusicQueueItem],
         startIndex: Int = 0,
         source: MusicQueueSource? = nil,
         resumePosition: TimeInterval? = nil)
    {
        let items = queue.isEmpty
            ? [MusicQueueItem(aid: 0, title: "未知歌曲", artist: "")]
            : queue
        self.queue = items
        self.currentIndex = min(max(0, startIndex), items.count - 1)
        self.source = source
        self.pendingResumePosition = resumePosition
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private var currentItem: MusicQueueItem {
        queue[currentIndex]
    }

    private var canGoPrevious: Bool {
        currentIndex > 0
    }

    private var canGoNext: Bool {
        currentIndex + 1 < queue.count
    }

    override var preferredFocusEnvironments: [UIFocusEnvironment] {
        return [playPauseButton]
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        registerRemoteCommands()
        observeSession()
        updateMetadata(title: currentItem.displayTitle,
                       ownerName: currentItem.artist,
                       coverURL: currentItem.coverURL)
        let resumePosition = pendingResumePosition
        pendingResumePosition = nil
        startLoading(preservePosition: resumePosition)
    }

    deinit {
        loadTask?.cancel()
        lyricsTask?.cancel()
        removeAllObservers()
        releasePlaybackResources()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if isPresentingUgcSeason {
            // 合集列表已关闭：解除模态覆盖标记；若未选集则保持暂停，由用户手动恢复
            isPresentingUgcSeason = false
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        guard isBeingDismissed || isMovingFromParent || navigationController?.isBeingDismissed == true else { return }
        stopPlaybackForExitIfNeeded()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        let isLeaving = isBeingDismissed || isMovingFromParent || navigationController?.isBeingDismissed == true
        // 全屏模态（如合集列表）覆盖时 view.window 可能为 nil，但 presentedViewController 非空，不能当作退出
        guard isLeaving || (presentedViewController == nil && view.window == nil) else { return }
        stopPlaybackForExitIfNeeded()
    }

    // MARK: - UI

    private func setupUI() {
        view.backgroundColor = .black

        backgroundImageView.contentMode = .scaleAspectFill
        backgroundImageView.clipsToBounds = true
        backgroundImageView.alpha = 0.35
        backgroundImageView.tintColor = UIColor.white.withAlphaComponent(0.3)

        coverImageView.contentMode = .scaleAspectFill
        coverImageView.clipsToBounds = true
        coverImageView.layer.cornerRadius = 24
        coverImageView.backgroundColor = UIColor.white.withAlphaComponent(0.08)

        titleLabel.font = .systemFont(ofSize: 38, weight: .bold)
        titleLabel.textColor = .white
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 2

        artistLabel.font = .systemFont(ofSize: 26, weight: .medium)
        artistLabel.textColor = UIColor.white.withAlphaComponent(0.75)
        artistLabel.textAlignment = .center
        artistLabel.numberOfLines = 1

        progressLabel.font = .monospacedDigitSystemFont(ofSize: 22, weight: .medium)
        progressLabel.textColor = UIColor.white.withAlphaComponent(0.8)
        progressLabel.textAlignment = .center
        progressLabel.text = "00:00 / 00:00"

        statusLabel.font = .systemFont(ofSize: 20, weight: .regular)
        statusLabel.textColor = UIColor.white.withAlphaComponent(0.6)
        statusLabel.textAlignment = .center
        statusLabel.text = "正在加载…"

        loadingIndicator.color = .white
        loadingIndicator.hidesWhenStopped = true
        loadingIndicator.startAnimating()

        prevButton.title = "上一首"
        prevButton.titleFont = .systemFont(ofSize: 20, weight: .medium)
        prevButton.onPrimaryAction = { [weak self] _ in
            self?.playPrevious()
        }

        playPauseButton.title = "加载中…"
        playPauseButton.titleFont = .systemFont(ofSize: 28, weight: .semibold)
        playPauseButton.onPrimaryAction = { [weak self] _ in
            self?.togglePlayPause()
        }

        nextButton.title = "下一首"
        nextButton.titleFont = .systemFont(ofSize: 20, weight: .medium)
        nextButton.onPrimaryAction = { [weak self] _ in
            self?.playNext()
        }

        qualityButton.title = "音质：\(activeQuality.title)"
        qualityButton.titleFont = .systemFont(ofSize: 21, weight: .medium)
        qualityButton.onPrimaryAction = { [weak self] _ in
            self?.showQualityPicker()
        }

        pageButton.title = "分P"
        pageButton.titleFont = .systemFont(ofSize: 21, weight: .medium)
        pageButton.onPrimaryAction = { [weak self] _ in
            self?.showPagePicker()
        }

        seasonButton.title = "合集"
        seasonButton.titleFont = .systemFont(ofSize: 21, weight: .medium)
        seasonButton.onPrimaryAction = { [weak self] _ in
            self?.showUgcSeason()
        }
        seasonButton.isHidden = true

        secondaryStack.axis = .horizontal
        secondaryStack.spacing = 10
        secondaryStack.alignment = .center
        secondaryStack.addArrangedSubview(qualityButton)
        secondaryStack.addArrangedSubview(pageButton)
        secondaryStack.addArrangedSubview(seasonButton)

        view.addSubview(backgroundImageView)
        view.addSubview(blurView)
        view.addSubview(leftPanel)
        view.addSubview(lyricsView)
        lyricsView.isHidden = !Settings.musicShowLyrics
        leftPanel.addSubview(coverImageView)
        leftPanel.addSubview(loadingIndicator)
        leftPanel.addSubview(titleLabel)
        leftPanel.addSubview(artistLabel)
        leftPanel.addSubview(progressLabel)
        leftPanel.addSubview(prevButton)
        leftPanel.addSubview(playPauseButton)
        leftPanel.addSubview(nextButton)
        leftPanel.addSubview(secondaryStack)
        leftPanel.addSubview(statusLabel)

        backgroundImageView.snp.makeConstraints { $0.edges.equalToSuperview() }
        blurView.snp.makeConstraints { $0.edges.equalToSuperview() }
        leftPanel.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(70)
            make.top.equalTo(view.safeAreaLayoutGuide.snp.top)
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom)
            make.width.equalTo(480)
        }
        lyricsView.snp.makeConstraints { make in
            make.leading.equalTo(leftPanel.snp.trailing).offset(40)
            make.trailing.equalToSuperview().offset(-70)
            make.top.equalTo(view.safeAreaLayoutGuide.snp.top).offset(10)
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom).offset(-10)
        }
        coverImageView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalToSuperview().offset(10)
            make.width.height.equalTo(260)
        }
        loadingIndicator.snp.makeConstraints { make in
            make.center.equalTo(coverImageView)
        }
        titleLabel.snp.makeConstraints { make in
            make.top.equalTo(coverImageView.snp.bottom).offset(16)
            make.leading.trailing.equalToSuperview().inset(10)
        }
        artistLabel.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(6)
            make.leading.trailing.equalTo(titleLabel)
        }
        progressLabel.snp.makeConstraints { make in
            make.top.equalTo(artistLabel.snp.bottom).offset(12)
            make.centerX.equalToSuperview()
        }
        playPauseButton.snp.makeConstraints { make in
            make.top.equalTo(progressLabel.snp.bottom).offset(14)
            make.centerX.equalToSuperview()
            make.width.equalTo(200)
            make.height.equalTo(66)
        }
        prevButton.snp.makeConstraints { make in
            make.trailing.equalTo(playPauseButton.snp.leading).offset(-10)
            make.centerY.equalTo(playPauseButton)
            make.width.equalTo(108)
            make.height.equalTo(56)
        }
        nextButton.snp.makeConstraints { make in
            make.leading.equalTo(playPauseButton.snp.trailing).offset(10)
            make.centerY.equalTo(playPauseButton)
            make.width.equalTo(108)
            make.height.equalTo(56)
        }
        qualityButton.snp.makeConstraints { make in
            make.width.equalTo(190)
            make.height.equalTo(52)
        }
        pageButton.snp.makeConstraints { make in
            make.width.equalTo(160)
            make.height.equalTo(52)
        }
        seasonButton.snp.makeConstraints { make in
            make.width.equalTo(110)
            make.height.equalTo(52)
        }
        secondaryStack.snp.makeConstraints { make in
            make.top.equalTo(playPauseButton.snp.bottom).offset(12)
            make.centerX.equalToSuperview()
        }
        statusLabel.snp.makeConstraints { make in
            make.top.equalTo(secondaryStack.snp.bottom).offset(10)
            make.leading.trailing.equalTo(titleLabel)
        }

        updateQueueControls()
    }

    private func updateMetadata(title: String, ownerName: String, coverURL: URL?) {
        titleLabel.text = title
        artistLabel.text = ownerName
        if let coverURL {
            coverImageView.contentMode = .scaleAspectFill
            coverImageView.image = nil
            let coverSize = CGSize(width: 720, height: 720)
            let options: KingfisherOptionsInfo = [.processor(DownsamplingImageProcessor(size: coverSize))]
            coverImageView.kf.setImage(with: coverURL, options: options)
            backgroundImageView.kf.setImage(with: coverURL,
                                             options: [.processor(DownsamplingImageProcessor(size: CGSize(width: 640, height: 360)))])
        } else {
            coverImageView.contentMode = .scaleAspectFit
            coverImageView.image = UIImage(systemName: "music.note")
            backgroundImageView.image = nil
        }
    }

    private func updateQueueControls() {
        let hasQueue = queue.count > 1
        prevButton.isHidden = !hasQueue
        nextButton.isHidden = !hasQueue
        prevButton.alpha = canGoPrevious ? 1 : 0.35
        nextButton.alpha = canGoNext ? 1 : 0.35
        prevButton.isUserInteractionEnabled = canGoPrevious
        nextButton.isUserInteractionEnabled = canGoNext

        qualityButton.title = "音质：\(activeQuality.title)"
        pageButton.isHidden = currentPages.count <= 1
        if currentPages.count > 1 {
            let pageNumber = currentItem.page ?? 1
            pageButton.title = "分P \(pageNumber)/\(currentPages.count)"
        }
        seasonButton.isHidden = !hasUgcSeason

        let center = MPRemoteCommandCenter.shared()
        center.previousTrackCommand.isEnabled = canGoPrevious
        center.nextTrackCommand.isEnabled = canGoNext
    }

    private func playingStatusText() -> String {
        queue.count > 1 ? "正在播放 · \(currentIndex + 1)/\(queue.count)" : "正在播放"
    }

    private func pausedStatusText() -> String {
        queue.count > 1 ? "已暂停 · \(currentIndex + 1)/\(queue.count)" : "已暂停"
    }

    // MARK: - Loading / Playback

    private func startLoading(preservePosition: TimeInterval? = nil,
                              quality: MusicAudioQuality? = nil,
                              isRecovery: Bool = false)
    {
        guard !isStoppingForExit else { return }
        loadTask?.cancel()
        lyricsTask?.cancel()
        teardownCurrentPlayback()
        if !isRecovery {
            recoveryAttempts = 0
            triedQualities.removeAll()
            isRecovering = false
        }
        if preservePosition == nil {
            currentElapsed = 0
        } else {
            currentElapsed = max(0, preservePosition ?? 0)
        }
        isEnded = false
        loadFailed = false
        isLoadingTrack = true
        currentPages = []
        currentUgcSeason = nil
        let requested = quality ?? Settings.musicAudioQuality
        activeQuality = requested
        triedQualities.insert(requested)
        lyricsView.setLoading()
        statusLabel.text = "正在加载…"
        playPauseButton.title = "加载中…"
        loadingIndicator.startAnimating()
        updateMetadata(title: currentItem.displayTitle,
                       ownerName: currentItem.artist,
                       coverURL: currentItem.coverURL)
        updateQueueControls()
        loadTask = Task { @MainActor [weak self] in
            await self?.loadAndPlay(preservePosition: preservePosition,
                                    quality: requested,
                                    isRecovery: isRecovery)
        }
    }

    private func startLyrics(for track: MusicTrack) {
        lyricsTask?.cancel()
        guard Settings.musicShowLyrics else {
            lyricsView.setLyrics(nil)
            return
        }
        lyricsView.setLoading()
        lyricsTask = Task { @MainActor [weak self] in
            let doc = await LyricsService.shared.lyrics(for: track)
            guard !Task.isCancelled else { return }
            self?.lyricsView.setLyrics(doc)
        }
    }

    @MainActor
    private func loadAndPlay(preservePosition: TimeInterval?, quality: MusicAudioQuality, isRecovery: Bool) async {
        do {
            let item = currentItem
            let aid = item.aid
            persistQueueState(position: preservePosition ?? 0)
            let detail = try await WebRequest.requestDetailVideo(aid: aid)
            try Task.checkCancellation()

            let pages = detail.View.pages ?? []
            currentPages = pages
            let selectedPage = resolvePage(for: item, pages: pages)
            let cid = selectedPage?.cid ?? detail.View.cid
            let title: String
            if pages.count > 1, let selectedPage {
                title = selectedPage.part.isEmpty ? "P\(selectedPage.page)" : selectedPage.part
            } else {
                title = detail.View.title
            }
            let ownerName = detail.View.owner.name
            let coverURL = detail.View.pic
            let duration = TimeInterval(detail.View.duration)
            currentUgcSeason = detail.View.ugc_season

            queue[currentIndex].cid = cid
            queue[currentIndex].page = selectedPage?.page ?? item.page ?? 1
            queue[currentIndex].title = title
            queue[currentIndex].videoTitle = detail.View.title
            queue[currentIndex].artist = ownerName
            queue[currentIndex].duration = duration
            queue[currentIndex].coverURL = coverURL
            persistQueueState(position: preservePosition ?? 0)

            updateMetadata(title: title, ownerName: ownerName, coverURL: coverURL)
            updateQueueControls()
            statusLabel.text = "正在获取音频流…"

            let urlInfo = try await WebRequest.requestMusicPlayUrl(aid: aid, cid: cid)
            try Task.checkCancellation()
            currentDuration = TimeInterval(urlInfo.dash.duration)

            let track = MusicTrack(aid: aid,
                                   cid: cid,
                                   bvid: detail.View.bvid,
                                   title: title,
                                   videoTitle: detail.View.title,
                                   artist: ownerName,
                                   duration: currentDuration,
                                   coverURL: coverURL)
            activeTrack = track
            startLyrics(for: track)

            let prepared = try await PlayerMediaFactory.prepare(aid: aid,
                                                                urlInfo: urlInfo,
                                                                playerInfo: nil,
                                                                transportMode: .direct,
                                                                audioOnly: true,
                                                                audioQuality: quality)
            try Task.checkCancellation()

            let playerItem = AVPlayerItem(asset: prepared.asset)
            playerItem.preferredForwardBufferDuration = 15
            let player = AVPlayer(playerItem: playerItem)
            player.automaticallyWaitsToMinimizeStalling = true
            self.player = player
            resourceLoaderDelegate = prepared.delegate

            await AVPlayerMetaUtils.setPlayerInfo(title: title,
                                                   subTitle: ownerName,
                                                   desp: detail.View.desc,
                                                   pic: coverURL,
                                                   player: player)
            try Task.checkCancellation()

            loadingIndicator.stopAnimating()
            isLoadingTrack = false
            loadFailed = false
            isRecovering = false
            isEnded = false
            installTimeObserver(for: player)
            installItemObservers(for: playerItem)
            if playerItem.status == .failed {
                handlePlaybackFailure(playerItem.error)
                return
            }

            if let preservePosition, preservePosition > 0 {
                let target = CMTime(seconds: preservePosition, preferredTimescale: 600)
                await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                    player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero) { _ in
                        continuation.resume()
                    }
                }
                try Task.checkCancellation()
            }
            if loadFailed || playerItem.status == .failed { return }

            if suppressAutoPlay || isPresentingUgcSeason {
                // 合集模态覆盖或用户未选集返回时，加载完成也不自动起播
                player.pause()
                statusLabel.text = pausedStatusText()
                playPauseButton.title = "播放"
                updateNowPlaying(elapsed: preservePosition ?? 0, rate: 0)
                updateQueueControls()
                return
            }

            statusLabel.text = playingStatusText()
            playPauseButton.title = "暂停"

            try? AVAudioSession.sharedInstance().setActive(true)
            player.play()
            guard !Task.isCancelled else { return }
            updateNowPlaying(elapsed: preservePosition ?? 0, rate: 1)
            updateQueueControls()
            setNeedsFocusUpdate()
            updateFocusIfNeeded()
        } catch is CancellationError {
            return
        } catch {
            guard !isStoppingForExit, !Task.isCancelled else { return }
            Logger.warn("[music] load failed: \(error)")
            isLoadingTrack = false
            handleLoadFailure(error, preservePosition: preservePosition)
        }
    }

    private func resolvePage(for item: MusicQueueItem, pages: [VideoPage]) -> VideoPage? {
        guard !pages.isEmpty else { return nil }
        if let cid = item.cid, let match = pages.first(where: { $0.cid == cid }) {
            return match
        }
        if let pageNumber = item.page, let match = pages.first(where: { $0.page == pageNumber }) {
            return match
        }
        return pages.first
    }

    private static let maxRecoveryAttempts = 3

    private func handleLoadFailure(_ error: Error, preservePosition: TimeInterval?) {
        guard !isStoppingForExit else { return }
        let position = preservePosition ?? currentElapsed
        if !recoverOrFail(preservePosition: position, failureStatus: "加载失败") {
            lyricsView.setLyrics(nil)
            showLoadError(error)
        }
    }

    private func handlePlaybackFailure(_ error: Error?) {
        guard !isStoppingForExit, !isRecovering, !isLoadingTrack, loadFailed == false else { return }
        Logger.warn("[music] playback failed: \(error?.localizedDescription ?? "unknown")")
        _ = recoverOrFail(preservePosition: currentElapsed, failureStatus: "播放失败")
    }

    @discardableResult
    private func recoverOrFail(preservePosition: TimeInterval, failureStatus: String) -> Bool {
        if recoveryAttempts < Self.maxRecoveryAttempts, let nextQuality = nextRetryQuality() {
            recoveryAttempts += 1
            isRecovering = true
            Logger.info("[music] retry \(recoveryAttempts) with quality \(nextQuality.rawValue)")
            startLoading(preservePosition: preservePosition, quality: nextQuality, isRecovery: true)
            return true
        }
        isRecovering = false
        isLoadingTrack = false
        loadFailed = true
        loadingIndicator.stopAnimating()
        statusLabel.text = failureStatus
        playPauseButton.title = "重试"
        player?.pause()
        updateQueueControls()
        return false
    }

    private func nextRetryQuality() -> MusicAudioQuality? {
        let candidates: [MusicAudioQuality]
        switch activeQuality {
        case .lossless:
            candidates = [.high, .medium, .low]
        case .auto:
            candidates = Settings.losslessAudio ? [.high, .medium, .low] : [.medium, .low]
        case .high:
            candidates = [.medium, .low]
        case .medium:
            candidates = [.low]
        case .low:
            candidates = []
        }
        return candidates.first { !triedQualities.contains($0) }
    }

    private func installTimeObserver(for player: AVPlayer) {
        if let timeObserver {
            player.removeTimeObserver(timeObserver)
        }
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
                                                      queue: .main) { [weak self] time in
            guard let self else { return }
            let elapsed = time.seconds.isFinite ? max(0, time.seconds) : 0
            currentElapsed = isEnded ? 0 : elapsed
            persistQueueState(position: currentElapsed, throttle: true)
            let duration = effectiveDuration()
            progressLabel.text = "\(TimeInterval(elapsed).timeString()) / \(TimeInterval(duration).timeString())"
            lyricsView.update(time: elapsed)
            updateNowPlaying(elapsed: elapsed, rate: player.rate)
        }
    }

    private func installItemObservers(for item: AVPlayerItem) {
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime,
                                                             object: item,
                                                             queue: .main) { [weak self] _ in
            guard let self else { return }
            if canGoNext {
                playNext()
            } else {
                isEnded = true
                currentElapsed = 0
                persistQueueState(position: 0)
                statusLabel.text = "播放结束"
                playPauseButton.title = "重新播放"
                updateNowPlaying(elapsed: effectiveDuration(), rate: 0)
            }
        }
        failObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime,
                                                              object: item,
                                                              queue: .main) { [weak self] note in
            guard let self else { return }
            let error = note.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error
            handlePlaybackFailure(error)
        }
        itemStatusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            guard item.status == .failed else { return }
            let error = item.error
            DispatchQueue.main.async {
                self?.handlePlaybackFailure(error)
            }
        }
    }

    private func togglePlayPause() {
        guard !isPresentingUgcSeason else { return }
        if loadFailed {
            suppressAutoPlay = false
            startLoading(preservePosition: currentElapsed)
            return
        }
        guard let player else {
            // 加载中用户手动播放：解除抑制，加载完成后自动起播
            suppressAutoPlay = false
            return
        }
        if isEnded {
            isEnded = false
            player.seek(to: .zero)
            performPlay()
        } else if player.rate > 0 {
            performPause()
        } else {
            performPlay()
        }
    }

    private func performPlay() {
        guard !isPresentingUgcSeason else { return }
        suppressAutoPlay = false
        if loadFailed {
            startLoading(preservePosition: currentElapsed)
            return
        }
        guard let player else { return }
        if isEnded {
            isEnded = false
            currentElapsed = 0
            player.seek(to: .zero)
        }
        player.play()
        statusLabel.text = playingStatusText()
        playPauseButton.title = "暂停"
        persistQueueState(position: currentElapsed)
        updateNowPlaying()
    }

    private func performPause() {
        player?.pause()
        persistQueueState(position: currentElapsed)
        statusLabel.text = pausedStatusText()
        playPauseButton.title = "播放"
        updateNowPlaying()
    }

    private func playNext() {
        guard canGoNext, !isPresentingUgcSeason else { return }
        suppressAutoPlay = false
        persistQueueState(position: currentElapsed)
        currentIndex += 1
        persistQueueState(position: 0)
        startLoading(preservePosition: nil, quality: Settings.musicAudioQuality)
    }

    private func playPrevious() {
        guard canGoPrevious, !isPresentingUgcSeason else { return }
        suppressAutoPlay = false
        persistQueueState(position: currentElapsed)
        currentIndex -= 1
        persistQueueState(position: 0)
        startLoading(preservePosition: nil, quality: Settings.musicAudioQuality)
    }

    private func effectiveDuration() -> TimeInterval {
        if let itemDuration = player?.currentItem?.duration.seconds, itemDuration.isFinite, itemDuration > 0 {
            return itemDuration
        }
        return currentDuration
    }

    private func updateNowPlaying(elapsed: TimeInterval? = nil, rate: Float? = nil) {
        guard let player else { return }
        var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
        let current = elapsed ?? player.currentTime().seconds
        if current.isFinite {
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = NSNumber(value: max(0, current))
        }
        info[MPNowPlayingInfoPropertyPlaybackRate] = NSNumber(value: rate ?? player.rate)
        info[MPMediaItemPropertyPlaybackDuration] = NSNumber(value: effectiveDuration())
        info[MPNowPlayingInfoPropertyMediaType] = NSNumber(value: MPNowPlayingInfoMediaType.audio.rawValue)
        info[MPNowPlayingInfoPropertyIsLiveStream] = NSNumber(value: false)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = (rate ?? player.rate) > 0 ? .playing : .paused
    }

    private func showLoadError(_ error: Error) {
        let alert = UIAlertController(title: "音乐加载失败", message: error.localizedDescription, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "重试", style: .default) { [weak self] _ in
            guard let self else { return }
            self.suppressAutoPlay = false
            self.startLoading(preservePosition: self.currentElapsed)
        })
        alert.addAction(UIAlertAction(title: "知道了", style: .cancel))
        present(alert, animated: true)
    }

    // MARK: - Quality / Pages

    private func showQualityPicker() {
        let current = Settings.musicAudioQuality
        let alert = UIAlertController(title: "音乐音质", message: "播放失败会自动降级到 AAC", preferredStyle: .alert)
        for quality in MusicAudioQuality.allCases {
            let title = quality == current ? "✓ \(quality.title)" : quality.title
            alert.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                guard let self else { return }
                Settings.musicAudioQuality = quality
                self.selectionChanged(quality: quality)
            })
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        present(alert, animated: true)
    }

    private func selectionChanged(quality: MusicAudioQuality) {
        suppressAutoPlay = false
        let position = currentElapsed
        recoveryAttempts = 0
        triedQualities.removeAll()
        isRecovering = false
        activeQuality = quality
        updateQueueControls()
        startLoading(preservePosition: position, quality: quality)
    }

    private func showPagePicker() {
        guard currentPages.count > 1 else { return }
        let alert = UIAlertController(title: "选择分P", message: nil, preferredStyle: .alert)
        for page in currentPages {
            let title = page.part.isEmpty ? "P\(page.page)" : "P\(page.page) \(page.part)"
            alert.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                self?.switchToPage(page)
            })
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        present(alert, animated: true)
    }

    private var hasUgcSeason: Bool {
        guard let currentUgcSeason else { return false }
        return !currentUgcSeason.sections.flatMap { $0.episodes }.isEmpty
    }

    private func showUgcSeason() {
        guard let season = currentUgcSeason, hasUgcSeason, presentedViewController == nil else { return }
        // 无条件进入抑制自动播放状态，覆盖加载/缓冲窗口，避免后台加载完成后在模态下起播
        isPresentingUgcSeason = true
        suppressAutoPlay = true
        performPause()
        let vc = MusicSeasonContentViewController(ugcSeason: season, ownerName: currentItem.artist)
        vc.modalPresentationStyle = .fullScreen
        vc.onQueueSelected = { [weak self, weak vc] items, startIndex, source in
            guard let self else { return }
            self.replaceQueue(with: items, startIndex: startIndex, source: source, dismissing: vc)
        }
        present(vc, animated: true)
    }

    /// 合集列表选中条目后由当前播放器直接替换队列，避免出现第二个播放器与双音频。
    private func replaceQueue(with items: [MusicQueueItem],
                              startIndex: Int,
                              source: MusicQueueSource?,
                              dismissing presented: UIViewController?)
    {
        guard !items.isEmpty else { return }
        let resolvedIndex = min(max(0, startIndex), items.count - 1)
        queue = items
        currentIndex = resolvedIndex
        self.source = source
        isPresentingUgcSeason = false
        suppressAutoPlay = false
        persistQueueState(position: 0)
        presented?.dismiss(animated: true)
        startLoading(preservePosition: nil, quality: Settings.musicAudioQuality)
    }

    private func switchToPage(_ page: VideoPage) {
        guard !isPresentingUgcSeason else { return }
        guard currentPages.contains(where: { $0.cid == page.cid && $0.page == page.page }) else { return }
        suppressAutoPlay = false
        persistQueueState(position: currentElapsed)
        queue[currentIndex].cid = page.cid
        queue[currentIndex].page = page.page
        queue[currentIndex].title = page.part.isEmpty ? "P\(page.page)" : page.part
        persistQueueState(position: 0)
        recoveryAttempts = 0
        triedQualities.removeAll()
        isRecovering = false
        currentPages = []
        updateQueueControls()
        startLoading(preservePosition: nil, quality: Settings.musicAudioQuality)
    }

    // MARK: - Remote Commands / Session

    private func registerRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        center.togglePlayPauseCommand.isEnabled = true
        center.nextTrackCommand.isEnabled = canGoNext
        center.previousTrackCommand.isEnabled = canGoPrevious

        remoteCommandTokens.append((center.playCommand, center.playCommand.addTarget { [weak self] _ in
            DispatchQueue.main.async { self?.performPlay() }
            return .success
        }))
        remoteCommandTokens.append((center.pauseCommand, center.pauseCommand.addTarget { [weak self] _ in
            DispatchQueue.main.async { self?.performPause() }
            return .success
        }))
        remoteCommandTokens.append((center.togglePlayPauseCommand, center.togglePlayPauseCommand.addTarget { [weak self] _ in
            DispatchQueue.main.async { self?.togglePlayPause() }
            return .success
        }))
        remoteCommandTokens.append((center.nextTrackCommand, center.nextTrackCommand.addTarget { [weak self] _ in
            DispatchQueue.main.async { self?.playNext() }
            return .success
        }))
        remoteCommandTokens.append((center.previousTrackCommand, center.previousTrackCommand.addTarget { [weak self] _ in
            DispatchQueue.main.async { self?.playPrevious() }
            return .success
        }))
    }

    private func observeSession() {
        interruptionObserver = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification,
                                                                      object: nil,
                                                                      queue: .main) { [weak self] note in
            guard let self,
                  let info = note.userInfo,
                  let rawType = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: rawType)
            else { return }
            switch type {
            case .began:
                wasPlayingBeforeInterruption = (player?.rate ?? 0) > 0
                performPause()
            case .ended:
                guard wasPlayingBeforeInterruption else { return }
                wasPlayingBeforeInterruption = false
                let rawOptions = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                let options = AVAudioSession.InterruptionOptions(rawValue: rawOptions)
                if options.contains(.shouldResume) {
                    performPlay()
                }
            @unknown default:
                break
            }
        }
    }

    // MARK: - Teardown

    private func stopPlaybackForExitIfNeeded() {
        guard !isStoppingForExit else { return }
        isStoppingForExit = true
        persistQueueState(position: currentElapsed)
        loadTask?.cancel()
        lyricsTask?.cancel()
        player?.pause()
        let cleanup = { [weak self] in
            self?.removeAllObservers()
            self?.releasePlaybackResources()
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        }
        if let coordinator = transitionCoordinator {
            coordinator.animate(alongsideTransition: nil) { _ in
                cleanup()
            }
        } else {
            DispatchQueue.main.async(execute: cleanup)
        }
    }

    private func persistQueueState(position: TimeInterval, throttle: Bool = false) {
        // 播到结尾后退出应保存为 0，避免下次「继续播放」停在末尾
        let savedPosition = isEnded ? 0 : position
        MusicQueueStore.save(items: queue,
                             currentIndex: currentIndex,
                             source: source,
                             lastPosition: savedPosition,
                             throttle: throttle)
    }

    private func teardownCurrentPlayback() {
        removeItemObservers()
        releasePlaybackResources()
    }

    private func removeItemObservers() {
        if let timeObserver, let player {
            player.removeTimeObserver(timeObserver)
        }
        timeObserver = nil
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        endObserver = nil
        if let failObserver {
            NotificationCenter.default.removeObserver(failObserver)
        }
        failObserver = nil
        itemStatusObservation?.invalidate()
        itemStatusObservation = nil
    }

    private func removeAllObservers() {
        removeItemObservers()
        if let interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
        }
        interruptionObserver = nil
        for (command, token) in remoteCommandTokens {
            command.removeTarget(token)
        }
        remoteCommandTokens.removeAll()
    }

    private func releasePlaybackResources() {
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
        resourceLoaderDelegate?.cancelPendingIndexLoads()
        resourceLoaderDelegate = nil
    }
}
