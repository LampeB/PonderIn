import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/v3_colors.dart';
import '../../widgets/study/study_page.dart' show cardsLeft;
import 'v3_pond.dart';
import 'v3_tokens.dart';

/// Full-card v3 study surface of hands-free mode.
/// The header counts cards remaining, not an abstract session position.
class V3StudyScaffold extends StatelessWidget {
  const V3StudyScaffold({
    required this.remaining,
    required this.onQuit,
    required this.child,
    super.key,
    this.footer,
    this.counterOverride,
  });

  final int remaining;
  final VoidCallback onQuit;
  final Widget child;
  final Widget? footer;
  final String? counterOverride;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final foreground = dark ? V3Colors.light : V3Colors.ink;
    return Scaffold(
      backgroundColor: dark ? V3Colors.app : V3Colors.paper,
      body: V3Pond(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: onQuit,
                      tooltip: 'v3.quit'.tr(),
                      icon: Icon(Icons.close_rounded, color: foreground),
                    ),
                    Expanded(
                      child: Center(
                        child: counterOverride == null
                            ? V3StackCounter(remaining: remaining)
                            : Text(
                                counterOverride!,
                                style: V3Text.body(14, color: foreground),
                                textAlign: TextAlign.center,
                              ),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
                const SizedBox(height: 14),
                Expanded(child: child),
                if (footer != null) ...[const SizedBox(height: 18), footer!],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// V3 counters describe effort remaining, never a generic position.
class V3StackCounter extends StatelessWidget {
  const V3StackCounter({required this.remaining, super.key});
  final int remaining;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Text(
      cardsLeft(remaining),
      style: V3Text.mono(12, color: dark ? V3Colors.light70 : V3Colors.ink60),
    );
  }
}
