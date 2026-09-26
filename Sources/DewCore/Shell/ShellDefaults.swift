import Foundation

/// Reads/writes shell layout keys as NATIVE plist values (`Bool` / `Double` / `String`), never
/// JSON-encoded `Data` (mixing both is how the "Enable animations" read broke).
enum ShellDefaults {
  static func bool(_ defaults: UserDefaults, _ key: String) -> Bool? {
    (defaults.object(forKey: key) as? NSNumber)?.boolValue
  }

  static func double(_ defaults: UserDefaults, _ key: String) -> Double? {
    (defaults.object(forKey: key) as? NSNumber)?.doubleValue
  }

  static func string(_ defaults: UserDefaults, _ key: String) -> String? {
    defaults.object(forKey: key) as? String
  }

  static func set(_ value: Bool, _ defaults: UserDefaults, _ key: String) {
    defaults.set(value, forKey: key)
  }

  static func set(_ value: Double, _ defaults: UserDefaults, _ key: String) {
    defaults.set(value, forKey: key)
  }

  static func set(_ value: String, _ defaults: UserDefaults, _ key: String) {
    defaults.set(value, forKey: key)
  }
}
