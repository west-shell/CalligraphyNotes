import 'dart:math' as math;

import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/widgets.dart';

/// 平滑滚轮滚动控制器。
///
/// Flutter 默认把每格鼠标滚轮增量直接 jumpTo（瞬时跳变，无动画），
/// 在 WSA / 模拟器上表现为「一颤一颤」。本控制器把滚轮增量改为
/// 短促的 animateTo 动画，并在连续滚动时累积目标偏移，保持顺滑。
class SmoothScrollController extends ScrollController {
  SmoothScrollController({super.initialScrollOffset});

  @override
  ScrollPosition createScrollPosition(ScrollPhysics physics,
      ScrollContext context, ScrollPosition? oldPosition) {
    return _SmoothScrollPosition(
      physics: physics,
      context: context,
      initialPixels: initialScrollOffset,
      keepScrollOffset: keepScrollOffset,
      oldPosition: oldPosition,
      debugLabel: debugLabel,
    );
  }
}

class _SmoothScrollPosition extends ScrollPositionWithSingleContext {
  _SmoothScrollPosition({
    required super.physics,
    required super.context,
    super.initialPixels,
    required super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
  });

  /// 滚轮动画未完成时的累积目标；动画结束（进入 ballistic）后清空
  double? _wheelTarget;

  @override
  void goBallistic(double velocity) {
    _wheelTarget = null;
    super.goBallistic(velocity);
  }

  @override
  void pointerScroll(double delta) {
    if (delta == 0.0) {
      goBallistic(0.0);
      return;
    }
    // Android/WSA 的鼠标滚轮原始轴值每格仅约 ±1.0，框架不做换算，
    // 会表现为「一格只滚 1 像素」。这里把低分辨率增量规范化为一格 64px；
    // 已是像素级的大增量（桌面引擎）原样通过。
    if (delta.abs() <= 2.0) {
      delta *= 64.0;
    }
    final double base = _wheelTarget ?? pixels;
    final double target = math.min(
        math.max(base + delta, minScrollExtent), maxScrollExtent);
    if (target == base && target == pixels) {
      return;
    }
    _wheelTarget = target;
    updateUserScrollDirection(
        -delta > 0.0 ? ScrollDirection.forward : ScrollDirection.reverse);
    animateTo(target,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic);
  }
}
