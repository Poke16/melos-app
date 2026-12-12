import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/models/portal_nav.dart';
import 'package:melos_app/services/portal_navigation.dart';

void main() {
  const function = PortalFunction(
    tabId: 'kh',
    sectionName: '休補・スケジュール',
    name: '休講補講参照',
    access: AccessType.jsClick,
  );

  test('deep link loads, clicks, validates title, and succeeds', () async {
    final controller = FakePortalNavigationController(
      clickResults: [true],
      titleResults: [true],
    );

    final result = await PortalDeepLinker().open(function, controller);

    expect(result, PortalNavigationOutcome.arrived);
    expect(controller.steps, ['load:kh', 'click:休講補講参照', 'title:休講補講参照']);
  });

  test('failed click and title validation fall back after one retry', () async {
    final controller = FakePortalNavigationController(
      clickResults: [true, true],
      titleResults: [false, false],
    );

    final result = await PortalDeepLinker().open(function, controller);

    expect(result, PortalNavigationOutcome.sectionFallback);
    expect(controller.steps, [
      'load:kh',
      'click:休講補講参照',
      'title:休講補講参照',
      'click:休講補講参照',
      'title:休講補講参照',
      'load:kh',
    ]);
  });

  test('external mapping waits for an external destination', () async {
    final controller = FakePortalNavigationController(
      clickResults: [true],
      externalDestination: true,
    );

    final result = await PortalDeepLinker().open(
      externalPortalFunctions.single,
      controller,
    );

    expect(result, PortalNavigationOutcome.externalSite);
    expect(controller.steps, ['load:re', 'click:求人検索', 'external']);
  });

  test('restricted functions cannot enter the deep-link flow', () async {
    final restricted = portalFunctions.firstWhere(
      (fn) => fn.access == AccessType.noPermission,
    );

    await expectLater(
      PortalDeepLinker().open(restricted, FakePortalNavigationController()),
      throwsArgumentError,
    );
  });
}

class FakePortalNavigationController implements PortalNavigationController {
  FakePortalNavigationController({
    this.clickResults = const [],
    this.titleResults = const [],
    this.externalDestination = false,
  });

  final List<bool> clickResults;
  final List<bool> titleResults;
  final bool externalDestination;
  final List<String> steps = [];
  int _clickIndex = 0;
  int _titleIndex = 0;

  @override
  Future<void> loadSection(String tabId) async {
    steps.add('load:$tabId');
  }

  @override
  Future<bool> clickChild(String target) async {
    steps.add('click:$target');
    if (_clickIndex >= clickResults.length) return false;
    return clickResults[_clickIndex++];
  }

  @override
  Future<bool> waitForTitle(String title) async {
    steps.add('title:$title');
    if (_titleIndex >= titleResults.length) return false;
    return titleResults[_titleIndex++];
  }

  @override
  Future<bool> waitForExternalDestination() async {
    steps.add('external');
    return externalDestination;
  }
}
