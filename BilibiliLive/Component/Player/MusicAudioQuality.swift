//
//  MusicAudioQuality.swift
//  BilibiliLive
//

import Foundation

enum MusicAudioQuality: String, Codable, CaseIterable {
    case auto
    case lossless
    case high
    case medium
    case low

    var title: String {
        switch self {
        case .auto: return "自动"
        case .lossless: return "无损/杜比"
        case .high: return "高音质 AAC"
        case .medium: return "标准 AAC"
        case .low: return "低音质 AAC"
        }
    }
}
