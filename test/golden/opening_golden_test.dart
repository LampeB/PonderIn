// Layer G — The pages outside the tabs: the first launch, an opening that
// fails and the page for an unknown address, captured at three sizes in the
// light and the dark theme (features 3 and 21).
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ponderin/core/widget_keys.dart';

import '../helpers/flow_app.dart';
import '../helpers/golden.dart';

void main() {
  group('a new install shows its languages, an opening that fails and an '
      'unknown address', () {
    goldenJourney((camera) async {
      final tester = camera.tester;
      final storage = FlowStorage();
      await camera.firstLaunch(storage: storage);
      await camera.shot('03-first-launch', ready: find.text('한국어'));

      storage.full = true;
      await tapFlow(tester, byFlowKey(WidgetKeys.firstLaunchStart));
      await camera.shot(
        '03-opening-failed',
        ready: byFlowKey(WidgetKeys.splashRetry),
      );

      storage.full = false;
      await tapFlow(tester, byFlowKey(WidgetKeys.splashRetry));
      await pumpUntilFound(tester, byFlowKey(WidgetKeys.screenPath));
      GoRouter.of(
        tester.element(byFlowKey(WidgetKeys.screenPath)),
      ).go('/nowhere');
      await camera.shot(
        '21-not-found',
        ready: byFlowKey(WidgetKeys.screenNotFound),
      );
    });
  });
}
