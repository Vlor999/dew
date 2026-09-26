#include "helper_app.h"

namespace dew {
namespace {
class HelperApp : public CefApp, public CefRenderProcessHandler {
 public:
  CefRefPtr<CefRenderProcessHandler> GetRenderProcessHandler() override { return this; }

 private:
  IMPLEMENT_REFCOUNTING(HelperApp);
};
}  // namespace

CefRefPtr<CefApp> CreateHelperApp() { return new HelperApp(); }
}  // namespace dew
