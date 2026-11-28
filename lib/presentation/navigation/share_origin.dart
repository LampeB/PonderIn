import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'shell_route_visibility.dart';

/// Resolve the triggering control's visible bounds just before native share.
Rect? Function() captureShareOrigin(BuildContext control) {
  final route = ModalRoute.of(control);
  final shellRoute = ShellRouteVisibility.routeOf(control);
  final view = View.of(control);
  return () {
    if (!control.mounted ||
        route?.isCurrent != true ||
        shellRoute?.isCurrent == false) {
      return null;
    }
    final box = control.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final bounds = box.localToGlobal(Offset.zero) & box.size;
    if (!bounds.isFinite || bounds.isEmpty) return null;
    var visible = bounds.intersect(
      Offset.zero & (view.physicalSize / view.devicePixelRatio),
    );
    final RenderObject? viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport is RenderBox && viewport.attached && viewport.hasSize) {
      visible = visible.intersect(
        viewport.localToGlobal(Offset.zero) & viewport.size,
      );
    }
    return visible.isFinite && !visible.isEmpty ? visible : null;
  };
}
