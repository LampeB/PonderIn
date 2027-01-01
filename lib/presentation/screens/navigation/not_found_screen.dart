import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../widgets/pond_card.dart';
import '../../widgets/pond_water.dart';
import '../../widgets/scroll_affordance.dart';

/// The page for an address the app does not know (UI-11): one sentence and one
/// button back to Today, never the router's raw error.
class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key});

  @override
  Widget build(BuildContext context) => PondWater(
    child: Scaffold(
      key: const ValueKey(WidgetKeys.screenNotFound),
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: ScrollAffordance(
          hint: 'v3.scroll_hint'.tr(),
          fillViewport: true,
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox.shrink(),
              Text(
                'not_found.title'.tr(),
                textAlign: TextAlign.center,
                style: PondText.headline.copyWith(
                  color: PondPalette.of(context).onWater,
                ),
              ),
              const SizedBox(height: 32),
              PondMainButton(
                key: const ValueKey(WidgetKeys.notFoundHome),
                label: 'not_found.home'.tr(),
                onPressed: () => context.go('/home'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
