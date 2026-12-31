import 'package:flutter/material.dart';

import '../../core/theme/pond_palette.dart';
import 'pond_water.dart';

/// The large microphone of the "Aloud" mode. While it listens, it cannot be
/// pressed and two still halos surround it: at rest nothing moves on the pond.
class MicButton extends StatelessWidget {
  const MicButton({
    super.key,
    required this.label,
    required this.isListening,
    required this.onTap,
  });

  final String label;
  final bool isListening;
  final VoidCallback onTap;

  static const _size = 96.0;

  /// The room of the halos, kept when there is none.
  static const _halo = 18.0;

  @override
  Widget build(BuildContext context) {
    final halo = PondPalette.of(context).label;
    return Padding(
      padding: const EdgeInsets.all(_halo),
      child: PondTouch(
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              if (isListening) ...[
                BoxShadow(
                  color: halo.withValues(alpha: .15),
                  spreadRadius: _halo,
                ),
                BoxShadow(
                  color: halo.withValues(alpha: .35),
                  spreadRadius: _halo / 2,
                ),
              ],
            ],
          ),
          child: SizedBox.square(
            dimension: _size,
            child: IconButton.filled(
              tooltip: label,
              iconSize: 40,
              style: const ButtonStyle(
                backgroundColor: WidgetStatePropertyAll(PondPalette.action),
                foregroundColor: WidgetStatePropertyAll(PondPalette.onAction),
              ),
              onPressed: isListening ? null : onTap,
              icon: Icon(isListening ? Icons.mic : Icons.mic_none),
            ),
          ),
        ),
      ),
    );
  }
}
