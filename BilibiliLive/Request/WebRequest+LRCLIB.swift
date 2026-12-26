//
//  WebRequest+LRCLIB.swift
//  BilibiliLive
//

import Foundation

struct LRCLIBTrackResult: Decodable {
    let id: Int?
    let trackName: String?
    let artistName: String?
    let duration: Double?
    let instrumental: Bool?
    let plainLyrics: String?
    let syncedLyrics: String?
}

extension WebRequest {
    static func requestLRCLIBTracks(trackName: String, artistName: String?) async throws -> [LRCLIBTrackResult] {
        var components = URLComponents(string: "https://lrclib.net/api/search")!
        var query = [URLQueryItem(name: "track_name", value: trackName)]
        if let artistName, !artistName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            query.append(URLQueryItem(name: "artist_name", value: artistName))
        }
        components.queryItems = query
        guard let url = components.url else { return [] }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("BiliMusicTV/1.0 (tvOS; ATV-Bilibili-demo)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { return [] }
        if http.statusCode == 404 { return [] }
        guard (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode([LRCLIBTrackResult].self, from: data)
    }
}
