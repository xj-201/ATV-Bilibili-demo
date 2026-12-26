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
    private let aid: Int
    private let fallbackTitle: String
    private let fallbackOwnerName: String
    private let fallbackCoverURL: URL?

    private var player: AVPlayer?
    private var resourceLoaderDelegate: BilibiliVideoResourceLoaderDelegate?
    private var loadTask: Task<Void, Never>?
    private var lyricsTask: Task<Void, Never>?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var failObserver: NSObjectProtocol?
    private var interruptionObserver: NSObjectProtocol?
    private var remoteCommandTokens = [(MPRemoteCommand, Any)]()
    private var wasPlayingBeforeInterruption = false
    private var isEnded = false
    private var currentDuration: TimeInterval = 0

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
    private let playPauseButton = BLCustomTextButton()

    init(aid: Int, title: String, ownerName: String, coverURL: URL?) {
        self.aid = aid
        fallbackTitle = title
        fallbackOwnerName = ownerName
        fallbackCoverURL = coverURL
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var preferredFocusEnvironments: [UIFocusEnvironment] {
        return [playPauseButton]
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        registerRemoteCommands()
        observeSession()
        updateMetadata(title: fallbackTitle, ownerName: fallbackOwnerName, coverURL: fallbackCoverURL)
        startLoading()
    }

    deinit {
        loadTask?.cancel()
        lyricsTask?.cancel()
        removePlaybackObservers()
        releasePlaybackResources()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopPlaybackForExit()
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

        playPauseButton.title = "加载中…"
        playPauseButton.titleFont = .systemFont(ofSize: 28, weight: .semibold)
        playPauseButton.onPrimaryAction = { [weak self] _ in
            self?.togglePlayPause()
        }

        view.addSubview(backgroundImageView)
        view.addSubview(blurView)
        view.addSubview(leftPanel)
        view.addSubview(lyricsView)
        leftPanel.addSubview(coverImageView)
        leftPanel.addSubview(loadingIndicator)
        leftPanel.addSubview(titleLabel)
        leftPanel.addSubview(artistLabel)
        leftPanel.addSubview(progressLabel)
        leftPanel.addSubview(playPauseButton)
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
            make.width.height.equalTo(280)
        }
        loadingIndicator.snp.makeConstraints { make in
            make.center.equalTo(coverImageView)
        }
        titleLabel.snp.makeConstraints { make in
            make.top.equalTo(coverImageView.snp.bottom).offset(20)
            make.leading.trailing.equalToSuperview().inset(10)
        }
        artistLabel.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(8)
            make.leading.trailing.equalTo(titleLabel)
        }
        progressLabel.snp.makeConstraints { make in
            make.top.equalTo(artistLabel.snp.bottom).offset(16)
            make.centerX.equalToSuperview()
        }
        playPauseButton.snp.makeConstraints { make in
            make.top.equalTo(progressLabel.snp.bottom).offset(18)
            make.centerX.equalToSuperview()
            make.width.equalTo(240)
            make.height.equalTo(68)
        }
        statusLabel.snp.makeConstraints { make in
            make.top.equalTo(playPauseButton.snp.bottom).offset(12)
            make.leading.trailing.equalTo(titleLabel)
        }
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

    // MARK: - Loading / Playback

    private func startLoading() {
        loadTask?.cancel()
        lyricsTask?.cancel()
        lyricsView.setLoading()
        statusLabel.text = "正在加载…"
        playPauseButton.title = "加载中…"
        loadingIndicator.startAnimating()
        loadTask = Task { @MainActor [weak self] in
            await self?.loadAndPlay()
        }
    }

    private func startLyrics(for track: MusicTrack) {
        lyricsTask?.cancel()
        lyricsView.setLoading()
        lyricsTask = Task { @MainActor [weak self] in
            let doc = await LyricsService.shared.lyrics(for: track)
            guard !Task.isCancelled else { return }
            self?.lyricsView.setLyrics(doc)
        }
    }

    @MainActor
    private func loadAndPlay() async {
        do {
            let detail = try await WebRequest.requestDetailVideo(aid: aid)
            try Task.checkCancellation()

            let pages = detail.View.pages ?? []
            let page = pages.first
            let cid = page?.cid ?? detail.View.cid
            let title = pages.count > 1 ? (page?.part ?? detail.View.title) : detail.View.title
            let ownerName = detail.View.owner.name
            let coverURL = detail.View.pic

            updateMetadata(title: title, ownerName: ownerName, coverURL: coverURL)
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
            startLyrics(for: track)

            let prepared = try await PlayerMediaFactory.prepare(aid: aid,
                                                                urlInfo: urlInfo,
                                                                playerInfo: nil,
                                                                transportMode: .direct,
                                                                audioOnly: true)
            try Task.checkCancellation()

            let item = AVPlayerItem(asset: prepared.asset)
            item.preferredForwardBufferDuration = 15
            let player = AVPlayer(playerItem: item)
            player.automaticallyWaitsToMinimizeStalling = true
            self.player = player
            resourceLoaderDelegate = prepared.delegate

            await AVPlayerMetaUtils.setPlayerInfo(title: title,
                                                   subTitle: ownerName,
                                                   desp: detail.View.desc,
                                                   pic: coverURL,
                                                   player: player)
            try Task.checkCancellation()

            installTimeObserver(for: player)
            installItemObservers(for: item)
            loadingIndicator.stopAnimating()
            statusLabel.text = "正在播放"
            playPauseButton.title = "暂停"

            try? AVAudioSession.sharedInstance().setActive(true)
            player.play()
            updateNowPlaying(elapsed: 0, rate: 1)
            setNeedsFocusUpdate()
            updateFocusIfNeeded()
        } catch is CancellationError {
            return
        } catch {
            Logger.warn("[music] load failed: \(error)")
            loadingIndicator.stopAnimating()
            statusLabel.text = "加载失败"
            playPauseButton.title = "重试"
            lyricsView.setLyrics(nil)
            showLoadError(error)
        }
    }

    private func installTimeObserver(for player: AVPlayer) {
        if let timeObserver {
            player.removeTimeObserver(timeObserver)
        }
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
                                                      queue: .main) { [weak self] time in
            guard let self else { return }
            let elapsed = time.seconds.isFinite ? max(0, time.seconds) : 0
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
            isEnded = true
            statusLabel.text = "播放结束"
            playPauseButton.title = "重新播放"
            updateNowPlaying(elapsed: effectiveDuration(), rate: 0)
        }
        failObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime,
                                                              object: item,
                                                              queue: .main) { [weak self] note in
            guard let self else { return }
            let error = note.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error
            Logger.warn("[music] playback failed: \(error?.localizedDescription ?? "unknown")")
            statusLabel.text = "播放失败"
            playPauseButton.title = "重试"
            player?.pause()
        }
    }

    private func togglePlayPause() {
        guard let player else {
            if fallbackStatusIsFailure {
                startLoading()
            }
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

    private var fallbackStatusIsFailure: Bool {
        statusLabel.text == "加载失败" || statusLabel.text == "播放失败" || statusLabel.text == "播放结束"
    }

    private func performPlay() {
        guard let player else { return }
        if isEnded {
            isEnded = false
            player.seek(to: .zero)
        }
        player.play()
        statusLabel.text = "正在播放"
        playPauseButton.title = "暂停"
        updateNowPlaying()
    }

    private func performPause() {
        player?.pause()
        statusLabel.text = "已暂停"
        playPauseButton.title = "播放"
        updateNowPlaying()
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
        alert.addAction(UIAlertAction(title: "知道了", style: .cancel))
        present(alert, animated: true)
    }

    // MARK: - Remote Commands / Session

    private func registerRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        center.togglePlayPauseCommand.isEnabled = true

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

    private func stopPlaybackForExit() {
        loadTask?.cancel()
        lyricsTask?.cancel()
        player?.pause()
        let cleanup = { [weak self] in
            self?.removePlaybackObservers()
            self?.releasePlaybackResources()
        }
        if let coordinator = transitionCoordinator {
            coordinator.animate(alongsideTransition: nil) { _ in
                cleanup()
            }
        } else {
            DispatchQueue.main.async(execute: cleanup)
        }
    }

    private func removePlaybackObservers() {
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
        player?.replaceCurrentItem(with: nil)
        player = nil
        resourceLoaderDelegate?.cancelPendingIndexLoads()
        resourceLoaderDelegate = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }
}
