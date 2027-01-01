import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/pond_palette.dart';
import '../../../core/theme/pond_text.dart';
import '../../../core/widget_keys.dart';
import '../../widgets/opening_page.dart';
import '../../widgets/pond_card.dart';

/// The first page with accounts (V2). V1 never shows it (OFF-02): see
/// `FirstLaunchScreen`.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final onWater = PondPalette.of(context).onWater;
    return OpeningPage(
      screenKey: WidgetKeys.screenWelcome,
      sentence: 'welcome.headline'.tr(),
      children: [
        Text(
          'welcome.subheadline'.tr(),
          textAlign: TextAlign.center,
          style: PondText.body.copyWith(color: onWater),
        ),
        const SizedBox(height: 24),
        PondMainButton(
          label: 'welcome.cta_signup'.tr(),
          onPressed: () => context.go('/auth?mode=signup'),
        ),
        const SizedBox(height: 12),
        PondOutlineButton(
          label: 'welcome.cta_signin'.tr(),
          color: onWater,
          onPressed: () => context.go('/auth?mode=signin'),
        ),
        const SizedBox(height: 16),
        Text(
          'welcome.legal'.tr(),
          textAlign: TextAlign.center,
          style: PondText.caption.copyWith(color: onWater),
        ),
      ],
    );
  }
}
