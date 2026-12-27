//
//  WebRequest+MusicLibrary.swift
//  BilibiliLive
//
//  B 站音乐资料库只读接口：收藏夹、合集、历史、关注 UP、UP 投稿。
//  本文件不包含任何收藏/关注/稍后再看写操作。
//

import Foundation

extension WebRequest {
    // MARK: - 收藏夹

    struct MusicCollectedFolder: Codable, Hashable {
        let id: Int
        let title: String
        let type: Int?
        let media_count: Int?

        /// 已收藏合集 type=21，其余按收藏夹处理。
        var isSeason: Bool {
            return type == 21
        }

        enum CodingKeys: String, CodingKey {
            case id
            case title
            case type
            case media_count
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decode(Int.self, forKey: .id)
            title = try container.decode(String.self, forKey: .title)
            type = Self.decodeFlexibleInt(container, forKey: .type)
            media_count = Self.decodeFlexibleInt(container, forKey: .media_count)
        }

        private static func decodeFlexibleInt(_ container: KeyedDecodingContainer<CodingKeys>,
                                              forKey key: CodingKeys) -> Int?
        {
            if let value = try? container.decode(Int.self, forKey: key) { return value }
            if let value = try? container.decode(String.self, forKey: key) { return Int(value) }
            return nil
        }
    }

    /// 已收藏的收藏夹/合集列表（只读）；分页拉取避免单页 ps=100 截断，并按 id 去重。
    static func requestMusicCollectedFolders(pageSize: Int = 20) async throws -> [MusicCollectedFolder] {
        guard let mid = ApiRequest.getToken()?.mid else { return [] }
        struct Resp: Codable {
            let list: [MusicCollectedFolder]?
        }
        var all = [MusicCollectedFolder]()
        var seenIDs = Set<Int>()
        var page = 1
        let maxPages = 50
        while page <= maxPages {
            try Task.checkCancellation()
            let resp: Resp = try await request(method: .get,
                                               url: EndPoint.favFolderCollectedList,
                                               parameters: ["up_mid": mid,
                                                            "pn": page,
                                                            "ps": pageSize,
                                                            "platform": "web"])
            let list = resp.list ?? []
            let newItems = list.filter { seenIDs.insert($0.id).inserted }
            all.append(contentsOf: newItems)
            if list.count < pageSize || newItems.isEmpty {
                break
            }
            page += 1
        }
        return all
    }

    // MARK: - 关注 UP / UP 投稿

    struct MusicFollowingUser: Codable, Hashable {
        let mid: Int
        let uname: String
        let face: URL?
        let sign: String?
    }

    static func requestMusicFollowings(page: Int, pageSize: Int = 20) async throws -> [MusicFollowingUser] {
        guard let mid = ApiRequest.getToken()?.mid else { return [] }
        struct Resp: Codable {
            let list: [MusicFollowingUser]
        }
        let resp: Resp = try await request(url: "https://api.bilibili.com/x/relation/followings",
                                           parameters: ["vmid": mid, "order_type": "attention", "pn": page, "ps": pageSize])
        return resp.list
    }

    struct MusicUpSubmission: Codable, Hashable {
        let aid: Int
        let title: String
        let author: String?
        let pic: URL?
        let length: String?
        let play: Int?
        /// x/space/wbi/arc/search 的 vlist 常用字段为 video_review / created；
        /// 兼容部分接口返回的 danmaku / ctime。
        let video_review: Int?
        let danmaku: Int?
        let bvid: String?
        let created: Int?
        let ctime: Int?

        var resolvedDanmaku: Int? {
            return video_review ?? danmaku
        }

        var resolvedCtime: Int? {
            return created ?? ctime
        }
    }

    static func requestMusicUpSubmissions(mid: Int, page: Int, pageSize: Int = 20) async throws -> [MusicUpSubmission] {
        struct Resp: Codable {
            let list: List

            struct List: Codable {
                let vlist: [MusicUpSubmission]
            }
        }
        let resp: Resp = try await request(url: EndPoint.upSpace,
                                           parameters: ["mid": mid,
                                                        "pn": page,
                                                        "ps": pageSize,
                                                        "platform": "web",
                                                        "web_location": "1550101"])
        return resp.list.vlist
    }

    // MARK: - 历史

    struct MusicHistoryCursorResp: Codable {
        struct Cursor: Codable {
            let max: Int?
            let view_at: Int?
            let business: String?

            enum CodingKeys: String, CodingKey {
                case max
                case view_at
                case business
            }

            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                max = Self.decodeFlexibleInt(container, forKey: .max)
                view_at = Self.decodeFlexibleInt(container, forKey: .view_at)
                business = try? container.decode(String.self, forKey: .business)
            }

            private static func decodeFlexibleInt(_ container: KeyedDecodingContainer<CodingKeys>,
                                                  forKey key: CodingKeys) -> Int?
            {
                if let value = try? container.decode(Int.self, forKey: key) { return value }
                if let value = try? container.decode(String.self, forKey: key) { return Int(value) }
                return nil
            }
        }

        struct Item: Codable {
            struct History: Codable {
                let oid: Int?
                let cid: Int?
                let page: Int?
                let bvid: String?
                let business: String?

                enum CodingKeys: String, CodingKey {
                    case oid
                    case cid
                    case page
                    case bvid
                    case business
                }

                init(from decoder: Decoder) throws {
                    let container = try decoder.container(keyedBy: CodingKeys.self)
                    oid = Self.decodeFlexibleInt(container, forKey: .oid)
                    cid = Self.decodeFlexibleInt(container, forKey: .cid)
                    page = Self.decodeFlexibleInt(container, forKey: .page)
                    bvid = try? container.decode(String.self, forKey: .bvid)
                    business = try? container.decode(String.self, forKey: .business)
                }

                private static func decodeFlexibleInt(_ container: KeyedDecodingContainer<CodingKeys>,
                                                      forKey key: CodingKeys) -> Int?
                {
                    if let value = try? container.decode(Int.self, forKey: key) { return value }
                    if let value = try? container.decode(String.self, forKey: key) { return Int(value) }
                    return nil
                }
            }

            let title: String?
            let cover: String?
            let author_name: String?
            let author_face: String?
            let duration: Int?
            let progress: Int?
            let view_at: Int?
            let history: History?
        }

        let cursor: Cursor?
        let list: [Item]?
    }

    static func requestMusicHistoryCursor(max: Int,
                                          viewAt: Int,
                                          business: String,
                                          pageSize: Int = 20) async throws -> MusicHistoryCursorResp
    {
        return try await request(url: "https://api.bilibili.com/x/web-interface/history/cursor",
                                 parameters: ["max": max,
                                              "view_at": viewAt,
                                              "business": business,
                                              "ps": pageSize])
    }

    /// 历史 cursor 接口失败时的一次性回退接口；兼容 data 为数组或 { list: [...] } 两种结构。
    static func requestMusicHistoryFallback(pageSize: Int = 30) async throws -> [HistoryData] {
        struct Wrapped: Decodable {
            let list: [HistoryData]?
        }
        let json = try await requestJSON(url: "https://api.bilibili.com/x/v2/history",
                                         parameters: ["ps": pageSize])
        let data = try json.rawData()
        let decoder = JSONDecoder()
        if let list = try? decoder.decode([HistoryData].self, from: data) {
            return list
        }
        if let wrapped = try? decoder.decode(Wrapped.self, from: data) {
            return wrapped.list ?? []
        }
        throw RequestError.decodeFail(message: "history fallback decode failed")
    }
}
