import '../models/portal_nav.dart';

enum PortalNavigationOutcome { arrived, externalSite, sectionFallback }

abstract interface class PortalNavigationController {
  Future<void> loadSection(String tabId);
  Future<bool> clickChild(String target);
  Future<bool> waitForTitle(String title);
  Future<bool> waitForExternalDestination();
}

class PortalDeepLinker {
  Future<PortalNavigationOutcome> open(
    PortalFunction function,
    PortalNavigationController controller,
  ) async {
    if (function.access == AccessType.noPermission) {
      throw ArgumentError.value(
        function,
        'function',
        'Feature is unavailable.',
      );
    }

    await controller.loadSection(function.tabId);
    for (var attempt = 0; attempt < 2; attempt++) {
      if (!await controller.clickChild(function.childTarget)) continue;
      if (function.access == AccessType.external) {
        if (await controller.waitForExternalDestination()) {
          return PortalNavigationOutcome.externalSite;
        }
      } else if (await controller.waitForTitle(function.arrivalTitle)) {
        return PortalNavigationOutcome.arrived;
      }
    }
    await controller.loadSection(function.tabId);
    return PortalNavigationOutcome.sectionFallback;
  }
}
