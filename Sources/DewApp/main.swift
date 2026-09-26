import AppKit
import DewCore
import DewEngine

@objc(DewApplication)
final class DewApplication: DewEngineApplication {}

let app = DewApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
