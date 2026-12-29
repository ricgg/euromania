import 'dart:ui';

import 'package:material_ui/material_ui.dart';

/// Whether the pill is compact after the page scrolls from one place to another. It has only two states: how far or
/// how fast it scrolled never shows as a pill half way.
class PillState {
  const PillState({this.compact = false, this.travel = 0});
  final bool compact;

  /// How far it has gone in the same direction: positive down, negative up.
  final double travel;

  static const flip = 10.0, topZone = 24.0;

  PillState scrolled(double from, double to) {
    if (to <= topZone) return const PillState();
    final d = to - from;
    if (d == 0) return this;
    final t = d.sign == travel.sign ? travel + d : d;
    return PillState(compact: t >= flip || t > -flip && compact, travel: t);
  }
}

/// Eraria's floating glass bar. A window slides to the open tab and paints it blue; scrolling down shrinks the bar to
/// its icons, scrolling up or touching it brings it back.
class NavPill extends StatefulWidget {
  const NavPill({super.key, required this.index, required this.compact, required this.onTap, required this.items});
  final int index;
  final bool compact;
  final ValueChanged<int> onTap;
  final List<(IconData, String)> items;

  static const height = 64.0, compactHeight = 48.0, compactWidth = 240.0, gap = 12.0, gutter = 16.0;
  static const morph = Duration(milliseconds: 260), ease = Cubic(0.2, 0.8, 0.2, 1);

  @override
  State<NavPill> createState() => _NavPillState();
}

class _NavPillState extends State<NavPill> with TickerProviderStateMixin {
  late final small = AnimationController(vsync: this, duration: NavPill.morph, value: widget.compact ? 1 : 0);
  late final slide = AnimationController(vsync: this, duration: NavPill.morph, value: 1);
  late final pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 280), value: 1);
  late double from = widget.index.toDouble(), to = from;

  double get at => from + (to - from) * NavPill.ease.transform(slide.value);
  bool get still => MediaQuery.disableAnimationsOf(context);

  @override
  void didUpdateWidget(NavPill old) {
    super.didUpdateWidget(old);
    if (widget.compact != old.compact) {
      // The same ease both ways: the reverse of an ease-out would start slowly.
      final target = widget.compact ? 1.0 : 0.0;
      if (still) { small.value = target; } else { small.animateTo(target, curve: NavPill.ease); }
    }
    if (widget.index != to.round()) {
      from = at; to = widget.index.toDouble();
      if (still) { slide.value = 1; } else { slide.forward(from: 0); }
    }
  }

  @override
  void dispose() { small.dispose(); slide.dispose(); pop.dispose(); super.dispose(); }

  void _tap(int i) { if (!still) pop.forward(from: 0); widget.onTap(i); }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark, n = widget.items.length, safe = MediaQuery.viewPaddingOf(context).bottom;
    final glass = (dark ? const Color(0xFF07111C) : const Color(0xFFE2E6EC)).withValues(alpha: 0.65), edge = dark ? const Color(0x1AFFFFFF) : const Color(0x1A0D1421);
    final grey = dark ? const Color(0xFF94A6BA) : const Color(0xFF526476), blue = dark ? const Color(0xFF6F9BEF) : const Color(0xFF2A5DB0);
    // The room it takes never changes, so the page under it does not jump as it shrinks.
    return SizedBox(height: NavPill.height + NavPill.gap + safe, child: LayoutBuilder(builder: (context, box) => AnimatedBuilder(animation: Listenable.merge([small, slide, pop]), builder: (context, _) {
      final c = small.value, full = box.maxWidth - 2 * NavPill.gutter, width = lerpDouble(full, NavPill.compactWidth.clamp(0, full), c)!, height = lerpDouble(NavPill.height, NavPill.compactHeight, c)!;
      final bump = pop.value < 1 ? 4 * pop.value * (1 - pop.value) : 0.0, fade = slide.isAnimating ? 0.25 / n : 0.0, start = at / n, end = (at + 1) / n;
      double stop(double v) => v.clamp(0.0, 1.0);
      final page = Theme.of(context).colorScheme.surface;
      return Stack(children: [
        // The page fades out where the phone's own buttons are, or the two would be read as one.
        if (safe > 0) Positioned(left: 0, right: 0, bottom: 0, height: safe + NavPill.gap + 12, child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [page.withValues(alpha: 0), page.withValues(alpha: 0.92), page], stops: const [0, 0.5, 1]))))),
        Align(alignment: Alignment.bottomCenter, child: Padding(padding: EdgeInsets.only(bottom: NavPill.gap + safe), child: Transform.scale(scale: 1 + 0.03 * bump, alignment: Alignment.bottomCenter,
        child: DecoratedBox(
          // Only around it: glass lets a shadow under it through.
          decoration: ShapeDecoration(shape: const StadiumBorder(), shadows: [BoxShadow(offset: const Offset(0, 10), blurRadius: 30, blurStyle: BlurStyle.outer, color: dark ? const Color(0x73000000) : const Color(0x290D1421))]),
          child: ClipPath(clipper: const ShapeBorderClipper(shape: StadiumBorder()), child: BackdropFilter(
            filter: ImageFilter.compose(outer: ImageFilter.blur(sigmaX: 20, sigmaY: 20), inner: ColorFilter.saturation(1.6)),
            child: Container(width: width, height: height, padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: ShapeDecoration(color: Color.alphaBlend(blue.withValues(alpha: 0.18 * bump), glass), shape: StadiumBorder(side: BorderSide(color: edge))),
              // One set of icons, painted grey or blue by where the window is: half way between two, each is half blue.
              child: ShaderMask(blendMode: BlendMode.srcIn, shaderCallback: (r) => LinearGradient(colors: [grey, grey, blue, blue, grey, grey],
                  stops: [0, stop(start - fade), stop(start + fade), stop(end - fade), stop(end + fade), 1]).createShader(r),
                child: Material(type: MaterialType.transparency, child: Row(children: [
                  for (final (i, (icon, label)) in widget.items.indexed) Expanded(child: Semantics(button: true, selected: i == widget.index, label: label, excludeSemantics: true, onTap: () => _tap(i),
                    child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _tap(i), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Transform.scale(scale: 1 - 0.15 * c, child: Icon(icon, size: 22, color: Colors.white)),
                      ClipRect(child: Align(heightFactor: 1 - c, child: Opacity(opacity: 1 - c, child: Padding(padding: const EdgeInsets.only(top: 4), child: FittedBox(fit: BoxFit.scaleDown,
                        child: Text(label, maxLines: 1, textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3), style: const TextStyle(fontSize: 11, height: 1.15, fontWeight: FontWeight.w500, color: Colors.white))))))),
                    ])))),
                ]))))),
          ))))),
      ]);
    })));
  }
}
