import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../core/theme/pond_palette.dart';
import '../../core/theme/pond_text.dart';

/// A readable scroll surface that makes further content explicit.
///
/// The cue disappears as soon as the reader scrolls, and after reaching the
/// end, so it never keeps covering content the reader is looking at. It is intentionally independent of lesson UI and
/// can be reused by settings or rich list-detail screens later.
class ScrollAffordance extends StatefulWidget {
  const ScrollAffordance({
    required this.child,
    required this.hint,
    super.key,
    this.padding = EdgeInsets.zero,
    this.fillViewport = false,
  }) : slivers = null;

  const ScrollAffordance.slivers({
    required this.slivers,
    required this.hint,
    super.key,
    this.padding = EdgeInsets.zero,
  }) : child = null,
       fillViewport = false;

  final Widget? child;
  final List<Widget>? slivers;
  final String hint;
  final EdgeInsetsGeometry padding;

  /// Makes short content at least as tall as the viewport, while long content
  /// scrolls: a [Column] then spreads its parts with its `mainAxisAlignment`.
  final bool fillViewport;

  @override
  State<ScrollAffordance> createState() => _ScrollAffordanceState();
}

class _ScrollAffordanceState extends State<ScrollAffordance> {
  final _controller = ScrollController();
  var _showCue = false;
  var _cueScheduled = false;
  var _userScrolled = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_syncCue);
    _queueSyncCue();
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_syncCue)
      ..dispose();
    super.dispose();
  }

  void _syncCue() {
    if (!_controller.hasClients || !mounted) return;
    final position = _controller.position;
    // Shown until the reader scrolls by hand: once they move, they know the
    // surface scrolls, and the cue must not keep covering the content that
    // slides under it (the last option of a short picker, recette V1 A3).
    // Programmatic scrolls (a focused field brought into view) keep it.
    if (position.pixels <= 0) _userScrolled = false;
    final show =
        position.maxScrollExtent > 0 &&
        position.pixels < position.maxScrollExtent - 2 &&
        !_userScrolled;
    if (show != _showCue) setState(() => _showCue = show);
  }

  void _queueSyncCue() {
    if (_cueScheduled || !mounted) return;
    _cueScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _cueScheduled = false;
      _syncCue();
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final padding = widget.padding.resolve(Directionality.of(context));
      final child = widget.fillViewport
          ? ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (constraints.maxHeight - padding.vertical).clamp(
                  0.0,
                  double.infinity,
                ),
              ),
              child: widget.child,
            )
          : widget.child;
      return NotificationListener<UserScrollNotification>(
        onNotification: (notification) {
          if (notification.depth == 0 &&
              notification.direction != ScrollDirection.idle) {
            _userScrolled = true;
            _syncCue();
          }
          return false;
        },
        child: NotificationListener<ScrollMetricsNotification>(
          onNotification: (_) {
            _queueSyncCue();
            return false;
          },
          child: Stack(
            children: [
              Scrollbar(
                controller: _controller,
                thumbVisibility: true,
                child: widget.slivers == null
                    ? SingleChildScrollView(
                        controller: _controller,
                        padding: widget.padding,
                        child: child,
                      )
                    : CustomScrollView(
                        controller: _controller,
                        slivers: [
                          SliverPadding(
                            padding: widget.padding,
                            sliver: SliverMainAxisGroup(
                              slivers: widget.slivers!,
                            ),
                          ),
                        ],
                      ),
              ),
              Positioned(
                right: 16,
                bottom: 12,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: _showCue ? 1 : 0,
                    duration: const Duration(milliseconds: 120),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: PondPalette.of(context).paper,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: const [
                          BoxShadow(color: Color(0x1F000000), blurRadius: 10),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.hint,
                              style: PondText.caption.copyWith(
                                color: PondPalette.ink,
                              ),
                            ),
                            const SizedBox(width: 3),
                            const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 17,
                              color: PondPalette.ink,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
