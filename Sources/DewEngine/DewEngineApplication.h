#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// NSApplication subclass implementing CEF's CefAppProtocol (required by Chromium on macOS).
/// The app's principal class must inherit from this.
@interface DewEngineApplication : NSApplication
@end

NS_ASSUME_NONNULL_END
