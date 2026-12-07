import Foundation
import WordwalkKit

/// Looks up strings in the String Catalog for the interface language chosen in the app,
/// independent of the system language. SwiftUI views get the same effect through the
/// `locale` environment value; this is for places that need a plain `String`.
enum Loc {
    static func string(_ key: String, language: AppLanguage) -> String {
        guard let path = Bundle.main.path(forResource: language.rawValue, ofType: "lproj"),
            let bundle = Bundle(path: path)
        else { return Bundle.main.localizedString(forKey: key, value: nil, table: nil) }
        return bundle.localizedString(forKey: key, value: nil, table: nil)
    }
}
