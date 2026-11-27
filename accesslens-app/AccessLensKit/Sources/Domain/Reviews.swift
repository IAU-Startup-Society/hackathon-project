import Foundation

/// Structured visitor review (07 §4.5). Shown as "Visitor experiences", never as evidence for the engine.
public struct Review: Codable, Hashable, Sendable, Identifiable {
    public struct Answers: Codable, Hashable, Sendable {
        /// `yes`, `no`, `partly`, `not_checked`.
        public var stepFreeEntry: String
        public var passageQuality: Int?
        /// `yes`, `no`, `not_applicable`, `not_checked`.
        public var restroomUsable: String
        /// `yes`, `no`, `not_checked`.
        public var restSpots: String
        public var overall: Int?

        public init(stepFreeEntry: String = "not_checked", passageQuality: Int? = nil, restroomUsable: String = "not_checked",
                    restSpots: String = "not_checked", overall: Int? = nil) {
            self.stepFreeEntry = stepFreeEntry
            self.passageQuality = passageQuality
            self.restroomUsable = restroomUsable
            self.restSpots = restSpots
            self.overall = overall
        }
    }

    public var id: UUID
    public var placeID: UUID
    public var authorHandle: String?
    public var isMine: Bool
    public var visitDate: String?
    public var answers: Answers
    public var body: String?
    public var language: String?
    public var updatedAt: Date

    public init(id: UUID, placeID: UUID, authorHandle: String?, isMine: Bool = false, visitDate: String? = nil,
                answers: Answers, body: String? = nil, language: String? = nil, updatedAt: Date) {
        self.id = id
        self.placeID = placeID
        self.authorHandle = authorHandle
        self.isMine = isMine
        self.visitDate = visitDate
        self.answers = answers
        self.body = body
        self.language = language
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, placeID = "placeId", authorHandle, isMine, visitDate, answers, body, language, updatedAt
    }
}

/// Counts over all reviews of a place.
public struct ReviewSummary: Codable, Hashable, Sendable {
    public var count: Int
    public var stepFreeYes: Int
    public var stepFreeNo: Int
    public var stepFreePartly: Int
    public var restroomYes: Int
    public var restroomNo: Int
    public var restSpotsYes: Int
    public var restSpotsNo: Int

    public init(count: Int, stepFreeYes: Int = 0, stepFreeNo: Int = 0, stepFreePartly: Int = 0,
                restroomYes: Int = 0, restroomNo: Int = 0, restSpotsYes: Int = 0, restSpotsNo: Int = 0) {
        self.count = count
        self.stepFreeYes = stepFreeYes
        self.stepFreeNo = stepFreeNo
        self.stepFreePartly = stepFreePartly
        self.restroomYes = restroomYes
        self.restroomNo = restroomNo
        self.restSpotsYes = restSpotsYes
        self.restSpotsNo = restSpotsNo
    }

    public static let empty = ReviewSummary(count: 0)
}

public struct ReviewList: Codable, Hashable, Sendable {
    public var items: [Review]
    public var nextCursor: String?
    public var summary: ReviewSummary

    public init(items: [Review], nextCursor: String? = nil, summary: ReviewSummary) {
        self.items = items
        self.nextCursor = nextCursor
        self.summary = summary
    }

    public static let empty = ReviewList(items: [], summary: .empty)
}
