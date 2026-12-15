import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/services/portal_session_keeper.dart';

class _FakeWarmView implements SessionWarmView {
  int runCount = 0;
  int disposeCount = 0;

  @override
  Future<void> run() async {
    runCount++;
  }

  @override
  Future<void> dispose() async {
    disposeCount++;
  }
}

void main() {
  group('PortalSessionKeeper', () {
    test('start runs exactly one warm view; repeated starts are no-ops',
        () async {
      final view = _FakeWarmView();
      var factoryCalls = 0;
      final keeper = PortalSessionKeeper(
        warmViewFactory: () async {
          factoryCalls++;
          return view;
        },
      );

      await Future.wait([keeper.start(), keeper.start()]);
      await keeper.start();

      expect(keeper.isRunning, isTrue);
      expect(factoryCalls, 1);
      expect(view.runCount, 1);
    });

    test('null warm view (non-Windows) leaves the keeper stopped', () async {
      final keeper = PortalSessionKeeper(warmViewFactory: () async => null);

      await keeper.start();

      expect(keeper.isRunning, isFalse);
    });

    test('factory failure is swallowed and the keeper stays stopped',
        () async {
      final keeper = PortalSessionKeeper(
        warmViewFactory: () async => throw StateError('no webview'),
      );

      await keeper.start();

      expect(keeper.isRunning, isFalse);
    });

    test('stop disposes the warm view and allows a restart', () async {
      final views = <_FakeWarmView>[];
      final keeper = PortalSessionKeeper(
        warmViewFactory: () async {
          final view = _FakeWarmView();
          views.add(view);
          return view;
        },
      );

      await keeper.start();
      await keeper.stop();

      expect(keeper.isRunning, isFalse);
      expect(views.single.disposeCount, 1);

      await keeper.start();

      expect(keeper.isRunning, isTrue);
      expect(views, hasLength(2));
      expect(views[1].runCount, 1);
    });

    test('stop before any start is a no-op', () async {
      final keeper = PortalSessionKeeper(
        warmViewFactory: () async => _FakeWarmView(),
      );

      await keeper.stop();

      expect(keeper.isRunning, isFalse);
    });

    test('production factory resolves to null off Windows', () async {
      // The test platform is not Windows, so no warm view is created
      // and the keeper stays inactive — matching the environment
      // behaviour on other platforms.
      expect(await createPortalSessionWarmView(), isNull);
    });
  });
}
