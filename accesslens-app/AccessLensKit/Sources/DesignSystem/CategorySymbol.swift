import Domain

/// SF Symbol for a place category (map pins, list tiles, place header). Decorative: the category is always also
/// written as text next to it.
public enum CategorySymbol {
    public static func name(for category: PlaceCategory) -> String {
        switch category {
        case .education: "graduationcap.fill"
        case .government: "building.columns.fill"
        case .health: "cross.case.fill"
        case .culture: "theatermasks.fill"
        case .foodDrink: "fork.knife"
        case .retail: "bag.fill"
        case .transportHub: "tram.fill"
        case .park: "tree.fill"
        case .sports: "figure.run"
        case .religious: "building.fill"
        case .office: "briefcase.fill"
        case .accommodation: "bed.double.fill"
        case .other, .unknown: "mappin"
        }
    }
}
