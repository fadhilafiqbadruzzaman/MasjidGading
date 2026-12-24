// Mesin animasi modern Masjid BGC:
// Shared Element (Hero), Spring Physics, Morph, Stagger, Layout Animation,
// Rolling Numbers (odometer digit wheel), Exit Animation, & Reduced Motion.
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import '../../Inti/Tema/TemaAplikasi.dart';

/// Deteksi global aksesibilitas Reduced Motion dari sistem operasi.
class ReducedMotion {
  static bool of(BuildContext context) {
    final mq = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final platform = WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;
    return mq || platform;
  }
}

/// Kurva fisika pegas (Spring) asli berbasis SpringSimulation.
class SpringCurve extends Curve {
  final SpringSimulation _sim;

  SpringCurve({
    double mass = 1.0,
    double stiffness = 260.0,
    double damping = 20.0,
  }) : _sim = SpringSimulation(
          SpringDescription(mass: mass, stiffness: stiffness, damping: damping),
          0.0,
          1.0,
          0.0,
        );

  static final SpringCurve snappy = SpringCurve(mass: 1.0, stiffness: 320.0, damping: 21.0);
  static final SpringCurve gentle = SpringCurve(mass: 1.0, stiffness: 200.0, damping: 20.0);

  @override
  double transformInternal(double t) {
    if (t <= 0.0) return 0.0;
    if (t >= 1.0) return 1.0;
    return _sim.x(t * 0.65).clamp(0.0, 1.12);
  }
}

/// Shared Element Transition (Hero) yang mulus tanpa garis bawah kuning & patuh Reduced Motion.
class SharedHero extends StatelessWidget {
  final String tag;
  final Widget child;

  const SharedHero({
    super.key,
    required this.tag,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (ReducedMotion.of(context)) return child;
    return Hero(
      tag: tag,
      flightShuttleBuilder: (flightContext, animation, direction, fromContext, toContext) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: SpringCurve.gentle,
          reverseCurve: Curves.easeInCubic,
        );
        return AnimatedBuilder(
          animation: curved,
          builder: (_, __) => Material(
            type: MaterialType.transparency,
            child: toContext.widget is Hero ? (toContext.widget as Hero).child : child,
          ),
        );
      },
      child: Material(
        type: MaterialType.transparency,
        child: child,
      ),
    );
  }
}

/// MorphContainer: Animasi morphing bentuk, warna, border-radius, dan ukuran berbasis Spring.
class MorphContainer extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color color;
  final BorderRadius borderRadius;
  final BoxBorder? border;
  final Duration duration;
  final double? width;
  final double? height;

  const MorphContainer({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.color = Colors.white,
    this.borderRadius = const BorderRadius.all(Radius.circular(14)),
    this.border,
    this.duration = const Duration(milliseconds: 340),
    this.width,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    final reduce = ReducedMotion.of(context);
    return AnimatedContainer(
      duration: reduce ? Duration.zero : duration,
      curve: SpringCurve.snappy,
      width: width,
      height: height,
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: borderRadius,
        border: border,
      ),
      child: child,
    );
  }
}

/// AnimatedLayoutBox: Layout animation otomatis saat isi bertambah/berkurang/expand.
class AnimatedLayoutBox extends StatelessWidget {
  final Widget child;
  final AlignmentGeometry alignment;
  final Duration duration;

  const AnimatedLayoutBox({
    super.key,
    required this.child,
    this.alignment = Alignment.topCenter,
    this.duration = const Duration(milliseconds: 320),
  });

  @override
  Widget build(BuildContext context) {
    if (ReducedMotion.of(context)) return child;
    return AnimatedSize(
      duration: duration,
      curve: SpringCurve.gentle,
      alignment: alignment,
      child: child,
    );
  }
}

/// ExitAnimatedSwitcher: Menggabungkan Spring enter animation + smooth Exit animation (fade + scale + slide)
/// saat elemen keluar dari layar atau saat filter tab diganti.
class ExitAnimatedSwitcher extends StatelessWidget {
  final Widget child;
  final Duration duration;

  const ExitAnimatedSwitcher({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 300),
  });

  @override
  Widget build(BuildContext context) {
    if (ReducedMotion.of(context)) return child;
    return AnimatedSwitcher(
      duration: duration,
      reverseDuration: const Duration(milliseconds: 220),
      switchInCurve: SpringCurve.gentle,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (widget, animation) {
        final slide = Tween<Offset>(
          begin: const Offset(0.0, 0.04),
          end: Offset.zero,
        ).animate(animation);
        final scale = Tween<double>(begin: 0.97, end: 1.0).animate(animation);
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: slide,
            child: ScaleTransition(scale: scale, child: widget),
          ),
        );
      },
      child: child,
    );
  }
}

/// RollingDigitText: Animasi Rolling Numbers (roda angka vertikal per digit) seperti odometer/jam digital.
class RollingDigitText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final Duration duration;

  const RollingDigitText({
    super.key,
    required this.text,
    required this.style,
    this.duration = const Duration(milliseconds: 320),
  });

  @override
  Widget build(BuildContext context) {
    final reduce = ReducedMotion.of(context);
    if (reduce) {
      return Text(text, style: style);
    }

    final chars = text.split('');
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < chars.length; i++)
          ClipRect(
            child: AnimatedSwitcher(
              duration: duration,
              switchInCurve: SpringCurve.snappy,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) {
                final isIncoming = child.key == ValueKey<String>('pos_${i}_${chars[i]}');
                final offsetTween = Tween<Offset>(
                  begin: isIncoming ? const Offset(0, 0.85) : const Offset(0, -0.85),
                  end: Offset.zero,
                );
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: offsetTween.animate(animation),
                    child: child,
                  ),
                );
              },
              child: Text(
                chars[i],
                key: ValueKey<String>('pos_${i}_${chars[i]}'),
                style: style,
              ),
            ),
          ),
      ],
    );
  }
}

/// 1. BouncyPress: Taktil Spring scale + haptic, patuh Reduced Motion.
class BouncyPress extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scaleFactor;
  final bool enableHaptic;

  const BouncyPress({
    super.key,
    required this.child,
    this.onTap,
    this.scaleFactor = 0.945,
    this.enableHaptic = true,
  });

  @override
  State<BouncyPress> createState() => _BouncyPressState();
}

class _BouncyPressState extends State<BouncyPress>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 95),
      reverseDuration: const Duration(milliseconds: 260),
    );
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: widget.scaleFactor,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutQuad,
      reverseCurve: SpringCurve.snappy,
    ));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails details) {
    if (widget.onTap == null) return;
    if (widget.enableHaptic) {
      HapticFeedback.lightImpact();
    }
    setState(() => _isPressed = true);
    if (!ReducedMotion.of(context)) {
      _controller.forward();
    }
  }

  void _onTapUp(TapUpDetails details) {
    if (_isPressed) {
      setState(() => _isPressed = false);
    }
    if (!ReducedMotion.of(context)) {
      _controller.reverse();
    }
    widget.onTap?.call();
  }

  void _onTapCancel() {
    if (_isPressed) {
      setState(() => _isPressed = false);
    }
    if (!ReducedMotion.of(context)) {
      _controller.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: _onTapDown,
      onTapUp: _onTapUp,
      onTapCancel: _onTapCancel,
      child: AnimatedBuilder(
        animation: _scaleAnimation,
        builder: (context, child) => Transform.scale(
          scale: _scaleAnimation.value,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 90),
            opacity: _isPressed ? 0.86 : 1.0,
            child: child,
          ),
        ),
        child: widget.child,
      ),
    );
  }
}

/// 2. BouncyCard: Kartu Putih & Hijau modern dengan animasi Spring & Layout.
class BouncyCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color? color;
  final BorderRadius? borderRadius;
  final Border? border;
  final double elevation;

  const BouncyCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding,
    this.margin,
    this.color,
    this.borderRadius,
    this.border,
    this.elevation = 0,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveRadius = borderRadius ?? BorderRadius.circular(AppTheme.radiusLG);
    return Padding(
      padding: margin ?? EdgeInsets.zero,
      child: BouncyPress(
        onTap: onTap,
        scaleFactor: 0.978,
        child: Material(
          color: color ?? Colors.white,
          elevation: elevation,
          shadowColor: AppTheme.primary.withValues(alpha: 0.06),
          borderRadius: effectiveRadius,
          child: AnimatedLayoutBox(
            child: Container(
              padding: padding ?? const EdgeInsets.all(AppTheme.spaceMD),
              decoration: BoxDecoration(
                borderRadius: effectiveRadius,
                border: border ?? Border.all(color: AppTheme.divider, width: 1.1),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// 3. StaggeredSlideFade: Staggered entrance dengan Spring physics & Reduced Motion guard.
class StaggeredSlideFade extends StatefulWidget {
  final Widget child;
  final int index;
  final Duration baseDelay;
  final Duration duration;
  final Offset offset;

  const StaggeredSlideFade({
    super.key,
    required this.child,
    this.index = 0,
    this.baseDelay = const Duration(milliseconds: 45),
    this.duration = const Duration(milliseconds: 420),
    this.offset = const Offset(0, 0.065),
  });

  @override
  State<StaggeredSlideFade> createState() => _StaggeredSlideFadeState();
}

class _StaggeredSlideFadeState extends State<StaggeredSlideFade>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );
    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    );
    _slideAnimation = Tween<Offset>(
      begin: widget.offset,
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: SpringCurve.gentle,
    ));
    _scaleAnimation = Tween<double>(
      begin: 0.975,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: SpringCurve.gentle,
    ));

    final delay = widget.baseDelay * math.min(widget.index, 8);
    Future.delayed(delay, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (ReducedMotion.of(context)) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: ScaleTransition(
          scale: _scaleAnimation,
          child: widget.child,
        ),
      ),
    );
  }
}

/// 4. PulsingBadge: Detak lembut hijau yang otomatis berhenti saat Reduced Motion aktif.
class PulsingBadge extends StatefulWidget {
  final Widget child;
  final Color pulseColor;
  final bool isPulsing;

  const PulsingBadge({
    super.key,
    required this.child,
    this.pulseColor = AppTheme.secondary,
    this.isPulsing = true,
  });

  @override
  State<PulsingBadge> createState() => _PulsingBadgeState();
}

class _PulsingBadgeState extends State<PulsingBadge>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _pulseAnimation = Tween<double>(begin: 0.95, end: 1.05).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOutSine),
    );

    if (widget.isPulsing) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(PulsingBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPulsing && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!widget.isPulsing && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 1.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isPulsing || ReducedMotion.of(context)) return widget.child;
    return AnimatedBuilder(
      animation: _pulseAnimation,
      builder: (context, child) => Transform.scale(
        scale: _pulseAnimation.value,
        child: child,
      ),
      child: widget.child,
    );
  }
}

/// 5. AnimatedCounterText: Rolling Numbers halus untuk nominal Rupiah & angka statistik.
class AnimatedCounterText extends StatefulWidget {
  final num value;
  final String prefix;
  final String suffix;
  final TextStyle? style;
  final Duration duration;
  final bool isCurrency;

  const AnimatedCounterText({
    super.key,
    required this.value,
    this.prefix = '',
    this.suffix = '',
    this.style,
    this.duration = const Duration(milliseconds: 850),
    this.isCurrency = false,
  });

  @override
  State<AnimatedCounterText> createState() => _AnimatedCounterTextState();
}

class _AnimatedCounterTextState extends State<AnimatedCounterText>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;
  double _oldValue = 0.0;

  @override
  void initState() {
    super.initState();
    _oldValue = widget.value.toDouble();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    _animation = Tween<double>(begin: 0.0, end: widget.value.toDouble())
        .animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    _controller.forward();
  }

  @override
  void didUpdateWidget(AnimatedCounterText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _oldValue = oldWidget.value.toDouble();
      _animation = Tween<double>(begin: _oldValue, end: widget.value.toDouble())
          .animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
      _controller.reset();
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _formatNumber(num n) {
    if (widget.isCurrency) {
      final intVal = n.round();
      final str = intVal.toString();
      final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
      final formatted = str.replaceAllMapped(reg, (Match m) => '${m[1]}.');
      return 'Rp $formatted';
    }
    return n.round().toString();
  }

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = widget.style ?? const TextStyle(fontWeight: FontWeight.w700);
    if (ReducedMotion.of(context)) {
      return Text(
        '${widget.prefix}${_formatNumber(widget.value)}${widget.suffix}',
        style: effectiveStyle,
      );
    }
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, _) {
        final text = '${widget.prefix}${_formatNumber(_animation.value)}${widget.suffix}';
        return RollingDigitText(
          text: text,
          style: effectiveStyle,
          duration: const Duration(milliseconds: 180),
        );
      },
    );
  }
}

/// 6. BouncyBookmarkButton: Morph + Spring toggle dalam warna Putih & Hijau.
class BouncyBookmarkButton extends StatefulWidget {
  final bool initialIsBookmarked;
  final ValueChanged<bool>? onChanged;
  final Color activeColor;
  final Color inactiveColor;
  final double size;

  const BouncyBookmarkButton({
    super.key,
    this.initialIsBookmarked = false,
    this.onChanged,
    this.activeColor = AppTheme.primary,
    this.inactiveColor = AppTheme.textMuted,
    this.size = 22.0,
  });

  @override
  State<BouncyBookmarkButton> createState() => _BouncyBookmarkButtonState();
}

class _BouncyBookmarkButtonState extends State<BouncyBookmarkButton>
    with SingleTickerProviderStateMixin {
  late bool _isBookmarked;
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _isBookmarked = widget.initialIsBookmarked;
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.32), weight: 50),
      TweenSequenceItem(tween: Tween(begin: 1.32, end: 1.0), weight: 50),
    ]).animate(CurvedAnimation(parent: _controller, curve: SpringCurve.snappy));
  }

  @override
  void didUpdateWidget(BouncyBookmarkButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialIsBookmarked != widget.initialIsBookmarked) {
      setState(() => _isBookmarked = widget.initialIsBookmarked);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggle() {
    HapticFeedback.lightImpact();
    setState(() => _isBookmarked = !_isBookmarked);
    if (!ReducedMotion.of(context)) {
      _controller.reset();
      _controller.forward();
    }
    widget.onChanged?.call(_isBookmarked);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggle,
      child: MorphContainer(
        padding: const EdgeInsets.all(6.0),
        color: _isBookmarked ? AppTheme.softGreen : Colors.transparent,
        borderRadius: BorderRadius.circular(_isBookmarked ? 10 : 20),
        child: ScaleTransition(
          scale: _scaleAnimation,
          child: Icon(
            _isBookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
            color: _isBookmarked ? widget.activeColor : widget.inactiveColor,
            size: widget.size,
          ),
        ),
      ),
    );
  }
}

/// 7. AdaptiveResponsiveContainer
class AdaptiveResponsiveContainer extends StatelessWidget {
  final Widget child;
  final double maxContentWidth;
  final EdgeInsetsGeometry padding;

  const AdaptiveResponsiveContainer({
    super.key,
    required this.child,
    this.maxContentWidth = 600.0,
    this.padding = const EdgeInsets.symmetric(horizontal: AppTheme.spaceMD),
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: math.min(constraints.maxWidth, maxContentWidth),
            ),
            child: Padding(
              padding: padding,
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// 8. AnimatedRefreshButton: Tombol refresh taktil dengan efek tekan pegas, putaran 360°,
/// halo hijau aktif, getaran haptik, dan indikator selesai.
class AnimatedRefreshButton extends StatefulWidget {
  final Future<void> Function() onRefresh;
  final Color? color;
  final String tooltip;

  const AnimatedRefreshButton({
    super.key,
    required this.onRefresh,
    this.color,
    this.tooltip = 'Segarkan Data',
  });

  @override
  State<AnimatedRefreshButton> createState() => _AnimatedRefreshButtonState();
}

class _AnimatedRefreshButtonState extends State<AnimatedRefreshButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  bool _isRefreshing = false;
  bool _justSynced = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 680),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handlePress() async {
    if (_isRefreshing) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _isRefreshing = true;
      _justSynced = false;
    });
    if (!ReducedMotion.of(context)) {
      _controller.repeat();
    }

    try {
      await widget.onRefresh();
      HapticFeedback.selectionClick();
    } finally {
      if (mounted) {
        _controller.stop();
        _controller.reset();
        setState(() {
          _isRefreshing = false;
          _justSynced = true;
        });
        Future.delayed(const Duration(milliseconds: 1100), () {
          if (mounted) setState(() => _justSynced = false);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.color ?? Colors.white;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: BouncyPress(
        scaleFactor: 0.85,
        onTap: _isRefreshing ? null : _handlePress,
        child: MorphContainer(
          padding: const EdgeInsets.all(7),
          color: (_isRefreshing || _justSynced)
              ? Colors.white.withValues(alpha: 0.18)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          child: RotationTransition(
            turns: _controller,
            child: Icon(
              _justSynced ? Icons.check_rounded : Icons.refresh_rounded,
              color: fg,
              size: 21,
            ),
          ),
        ),
      ),
    );
  }
}

/// 9. TactileRefreshIndicator: Pull-to-refresh murni Putih & Hijau dengan getaran haptik
/// saat ditarik dan saat selesai, tanpa teks overlay yang menghalangi spinner.
class TactileRefreshIndicator extends StatelessWidget {
  final Future<void> Function() onRefresh;
  final Widget child;

  const TactileRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
  });

  Future<void> _handleRefresh() async {
    HapticFeedback.mediumImpact();
    try {
      await onRefresh();
      HapticFeedback.selectionClick();
    } finally {}
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: Colors.white,
      backgroundColor: AppTheme.primary,
      strokeWidth: 2.6,
      displacement: 32,
      onRefresh: _handleRefresh,
      child: child,
    );
  }
}
