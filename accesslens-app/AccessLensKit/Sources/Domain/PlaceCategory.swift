/// Place category registry (06 §4 `places.category`).
public enum PlaceCategory: OpenEnum {
    case education, government, health, culture, foodDrink, retail, transportHub, park, sports, religious, office, accommodation, other
    case unknown(String)

    private static let known: [(PlaceCategory, String)] = [
        (.education, "education"), (.government, "government"), (.health, "health"), (.culture, "culture"),
        (.foodDrink, "food_drink"), (.retail, "retail"), (.transportHub, "transport_hub"), (.park, "park"),
        (.sports, "sports"), (.religious, "religious"), (.office, "office"), (.accommodation, "accommodation"),
        (.other, "other"),
    ]

    public static func make(rawValue: String) -> PlaceCategory {
        known.first { $0.1 == rawValue }?.0 ?? .unknown(rawValue)
    }

    public var rawValue: String {
        if case .unknown(let raw) = self { return raw }
        return Self.known.first { $0.0 == self }!.1
    }
}
