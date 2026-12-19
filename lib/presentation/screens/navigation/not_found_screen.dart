import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_text_styles.dart';
import '../../../core/widget_keys.dart';

/// The page for an address the app does not know (UI-11): a translated
/// message and a way back to the home screen, never the router's raw error.
class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      key: const ValueKey(WidgetKeys.screenNotFound),
      appBar: AppBar(),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.explore_off_outlined, size: 48, color: cs.outline),
                const SizedBox(height: 16),
                Text(
                  'not_found.title'.tr(),
                  textAlign: TextAlign.center,
                  style: AppTextStyles.fig(
                    18,
                    FontWeight.w600,
                  ).copyWith(color: cs.onSurface),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  key: const ValueKey(WidgetKeys.notFoundHome),
                  onPressed: () => context.go('/home'),
                  child: Text('not_found.home'.tr()),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
