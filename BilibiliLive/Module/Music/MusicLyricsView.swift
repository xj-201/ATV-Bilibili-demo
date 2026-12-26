//
//  MusicLyricsView.swift
//  BilibiliLive
//
//  歌词面板：只刷新当前行样式与滚动位置，避免整页歌词每帧重排。
//

import SnapKit
import UIKit

final class MusicLyricsView: UIView {
    private let sourceLabel = UILabel()
    private let scrollView = UIScrollView()
    private let stackView = UIStackView()
    private let placeholderLabel = UILabel()

    private var lineLabels = [UILabel]()
    private var lines = [LyricLine]()
    private var providerOffset: TimeInterval = 0
    private var userOffset: TimeInterval = 0
    private var isSynced = true
    private var currentIndex = -1
    private var lastTime: TimeInterval = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        sourceLabel.font = .systemFont(ofSize: 22, weight: .semibold)
        sourceLabel.textColor = UIColor.white.withAlphaComponent(0.55)
        sourceLabel.textAlignment = .center
        sourceLabel.text = "歌词"

        scrollView.showsVerticalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.clipsToBounds = true

        stackView.axis = .vertical
        stackView.alignment = .fill
        stackView.spacing = 22
        stackView.isLayoutMarginsRelativeArrangement = true
        stackView.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 24, leading: 0, bottom: 40, trailing: 0)

        placeholderLabel.font = .systemFont(ofSize: 28, weight: .medium)
        placeholderLabel.textColor = UIColor.white.withAlphaComponent(0.45)
        placeholderLabel.textAlignment = .center
        placeholderLabel.numberOfLines = 0
        placeholderLabel.text = "正在匹配歌词…"

        addSubview(sourceLabel)
        addSubview(scrollView)
        addSubview(placeholderLabel)
        scrollView.addSubview(stackView)

        stackView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            stackView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            stackView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
        ])

        sourceLabel.snp.makeConstraints { make in
            make.top.leading.trailing.equalToSuperview()
            make.height.equalTo(30)
        }
        scrollView.snp.makeConstraints { make in
            make.top.equalTo(sourceLabel.snp.bottom).offset(12)
            make.leading.trailing.bottom.equalToSuperview()
        }
        placeholderLabel.snp.makeConstraints { make in
            make.center.equalTo(scrollView)
            make.leading.trailing.equalToSuperview().inset(24)
        }
    }

    func setLoading() {
        sourceLabel.text = "歌词"
        showPlaceholder("正在匹配歌词…")
    }

    func setLyrics(_ doc: LyricDoc?) {
        guard let doc, !doc.lines.isEmpty else {
            showPlaceholder("未找到匹配歌词")
            return
        }
        lines = doc.lines
        providerOffset = doc.providerOffset
        isSynced = doc.isSynced
        currentIndex = -1
        sourceLabel.text = "歌词 · \(doc.source)" + (isSynced ? "" : " · 未同步")
        placeholderLabel.isHidden = true
        stackView.isHidden = false

        lineLabels.forEach { $0.removeFromSuperview() }
        lineLabels.removeAll()
        stackView.arrangedSubviews.forEach { $0.removeFromSuperview() }

        for line in lines {
            let label = UILabel()
            label.numberOfLines = 0
            label.textAlignment = .center
            label.lineBreakMode = .byWordWrapping
            label.font = .systemFont(ofSize: 27, weight: .regular)
            label.text = line.text
            stackView.addArrangedSubview(label)
            lineLabels.append(label)
        }
        applyStyles()
        if isSynced {
            DispatchQueue.main.async { [weak self] in
                guard let self, lastTime > 0 else { return }
                update(time: lastTime)
            }
        } else {
            scrollView.setContentOffset(.zero, animated: false)
        }
    }

    func setUserOffset(_ offset: TimeInterval) {
        userOffset = offset
        currentIndex = -1
        applyStyles()
        if isSynced, lastTime > 0 {
            update(time: lastTime)
        }
    }

    func update(time: TimeInterval) {
        lastTime = time
        guard isSynced, !lines.isEmpty else { return }
        let adjusted = time - providerOffset - userOffset
        var index = -1
        for (lineIndex, line) in lines.enumerated() {
            if line.start <= adjusted {
                index = lineIndex
            } else {
                break
            }
        }
        guard index != currentIndex else { return }
        let oldIndex = currentIndex
        currentIndex = index
        if oldIndex >= 0, oldIndex < lineLabels.count {
            lineLabels[oldIndex].attributedText = attributedText(for: oldIndex, isCurrent: false)
        }
        if index >= 0, index < lineLabels.count {
            lineLabels[index].attributedText = attributedText(for: index, isCurrent: true)
            scrollToCurrent(animated: true)
        } else {
            scrollView.setContentOffset(.zero, animated: true)
        }
    }

    private func showPlaceholder(_ text: String) {
        sourceLabel.text = "歌词"
        lines = []
        lineLabels.forEach { $0.removeFromSuperview() }
        lineLabels.removeAll()
        stackView.arrangedSubviews.forEach { $0.removeFromSuperview() }
        stackView.isHidden = true
        placeholderLabel.isHidden = false
        placeholderLabel.text = text
        scrollView.setContentOffset(.zero, animated: false)
        currentIndex = -1
    }

    private func applyStyles() {
        for (index, label) in lineLabels.enumerated() {
            label.attributedText = attributedText(for: index, isCurrent: isSynced && index == currentIndex)
        }
    }

    private func attributedText(for index: Int, isCurrent: Bool) -> NSAttributedString {
        let line = lines[index]
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineSpacing = 4

        let result = NSMutableAttributedString()
        let mainAlpha: CGFloat
        if !isSynced {
            mainAlpha = 0.75
        } else {
            mainAlpha = isCurrent ? 1.0 : 0.38
        }
        let mainFont = isCurrent
            ? UIFont.systemFont(ofSize: 34, weight: .bold)
            : UIFont.systemFont(ofSize: 27, weight: .regular)
        result.append(NSAttributedString(string: line.text, attributes: [
            .font: mainFont,
            .foregroundColor: UIColor.white.withAlphaComponent(mainAlpha),
            .paragraphStyle: paragraph,
        ]))

        if let translation = line.translation, !translation.isEmpty {
            result.append(NSAttributedString(string: "\n" + translation, attributes: [
                .font: UIFont.systemFont(ofSize: isCurrent ? 22 : 20, weight: isCurrent ? .semibold : .regular),
                .foregroundColor: UIColor.white.withAlphaComponent(isSynced ? (isCurrent ? 0.9 : 0.38) : 0.65),
                .paragraphStyle: paragraph,
            ]))
        }
        if let romanization = line.romanization, !romanization.isEmpty {
            result.append(NSAttributedString(string: "\n" + romanization, attributes: [
                .font: UIFont.systemFont(ofSize: 17, weight: .regular),
                .foregroundColor: UIColor.white.withAlphaComponent(isSynced ? (isCurrent ? 0.65 : 0.3) : 0.55),
                .paragraphStyle: paragraph,
            ]))
        }
        return result
    }

    private func scrollToCurrent(animated: Bool) {
        guard currentIndex >= 0, currentIndex < lineLabels.count else { return }
        layoutIfNeeded()
        let label = lineLabels[currentIndex]
        let frame = label.convert(label.bounds, to: scrollView)
        guard scrollView.bounds.height > 0 else { return }
        let maxOffset = max(0, scrollView.contentSize.height - scrollView.bounds.height)
        let target = min(max(0, frame.midY - scrollView.bounds.height / 2), maxOffset)
        scrollView.setContentOffset(CGPoint(x: 0, y: target), animated: animated)
    }
}
