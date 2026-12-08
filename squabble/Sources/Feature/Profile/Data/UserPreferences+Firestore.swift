import Foundation

nonisolated extension UserPreferences {
    enum Field {
        static let homeCurrency = "homeCurrency"
        static let pinnedGroupIDs = "pinnedGroupIds"
        static let pinnedPersonIDs = "pinnedPersonIds"
    }

    /// The rules' limit, for squabbles and people alike.
    static let maxPinned = 50

    init(firestoreData data: [String: Any]) {
        let code = data[Field.homeCurrency] as? String
        self.init(
            homeCurrencyCode: code.flatMap(Self.validCurrencyCode),
            pinnedGroupIDs: (data[Field.pinnedGroupIDs] as? [Any] ?? []).compactMap { $0 as? String },
            pinnedPersonIDs: (data[Field.pinnedPersonIDs] as? [Any] ?? []).compactMap { $0 as? String }
        )
    }

    var firestoreData: [String: Any] {
        var data: [String: Any] = [:]
        if let homeCurrencyCode { data[Field.homeCurrency] = homeCurrencyCode }
        if !pinnedGroupIDs.isEmpty { data[Field.pinnedGroupIDs] = Array(pinnedGroupIDs.suffix(Self.maxPinned)) }
        if !pinnedPersonIDs.isEmpty { data[Field.pinnedPersonIDs] = Array(pinnedPersonIDs.suffix(Self.maxPinned)) }
        return data
    }

    /// The same shape `firestore.rules` enforces.
    static func validCurrencyCode(_ code: String) -> String? {
        code.count == 3 && code.allSatisfy { $0.isASCII && $0.isUppercase } ? code : nil
    }
}
