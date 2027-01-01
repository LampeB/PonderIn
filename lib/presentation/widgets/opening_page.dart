import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/theme/pond_palette.dart';
import '../../core/theme/pond_radii.dart';
import '../../core/theme/pond_text.dart';
import 'pond_water.dart';
import 'scroll_affordance.dart';

/// The pages shown before the tabs: the opening, the first launch and, with
/// accounts, the welcome. The icon, the name and [sentence] in the middle of
/// the water, then [children] at the bottom.
class OpeningPage extends StatelessWidget {
  const OpeningPage({
    super.key,
    required this.screenKey,
    required this.sentence,
    required this.children,
  });

  final String screenKey;
  final String sentence;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final onWater = PondPalette.of(context).onWater;
    return PondWater(
      child: Scaffold(
        key: ValueKey(screenKey),
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: ScrollAffordance(
            hint: 'v3.scroll_hint'.tr(),
            fillViewport: true,
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const SizedBox.shrink(),
                _column([
                  Center(
                    child: ClipRRect(
                      borderRadius: const BorderRadius.all(PondRadii.sheet),
                      // The name is written just below.
                      child: Image.asset(
                        'assets/images/ponderin-icon.png',
                        width: 96,
                        height: 96,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // One word: smaller rather than cut, with large text.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Semantics(
                      header: true,
                      child: Text(
                        'PonderIn',
                        style: PondText.display.copyWith(color: onWater),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    sentence,
                    textAlign: TextAlign.center,
                    style: PondText.body.copyWith(color: onWater),
                  ),
                  const SizedBox(height: 32),
                ]),
                _column(children),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Not wider than a phone, on a tablet.
  static Widget _column(List<Widget> children) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 480),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}
