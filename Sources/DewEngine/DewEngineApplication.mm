#import "DewEngineApplication.h"

#include "include/cef_application_mac.h"

@interface DewEngineApplication () <CefAppProtocol> {
  BOOL _handlingSendEvent;
}
@end

@implementation DewEngineApplication

- (BOOL)isHandlingSendEvent {
  return _handlingSendEvent;
}

- (void)setHandlingSendEvent:(BOOL)handlingSendEvent {
  _handlingSendEvent = handlingSendEvent;
}

- (void)sendEvent:(NSEvent*)event {
  CefScopedSendingEvent sendingEventScoper;
  [super sendEvent:event];
}

@end
