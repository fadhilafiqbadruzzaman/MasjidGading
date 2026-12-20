// Komponen animasi kecil dan efek tekan tombol agar UI terasa lebih responsif.
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../Inti/Tema/TemaAplikasi.dart';

/// 1. BouncyPress: Micro-interaction tactile feedback with spring scale and haptic vibration
class BouncyPress extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scaleFactor;
  final bool enableHaptic;

  const BouncyPress({
    super.key,
    required this.child,
    this.onTap,
    this.scaleFactor = 0.96,
    this.enableHaptic = true,
  });

  @override
  State<BouncyPress> createState() => _BouncyPressState();
}

class _BouncyPressState extends State<BouncyPress>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
      reverseDuration: const Duration(milliseconds: 180),
    );
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: widget.scaleFactor,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeOutBack,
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
    _controller.forward();
  }

  void _onTapUp(TapUpDetails details) {
    _controller.reverse();
    widget.onTap?.call();
  }

  void _onTapCancel() {
    _controller.reverse();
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
          child: child,
        ),
        child: widget.child,
      ),
    );
  }
}

/// 2. BouncyCard: Interactive card with smooth touch scale, elevation change, and border glow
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
        scaleFactor: 0.975,
        child: Material(
          color: color ?? Theme.of(context).cardColor,
          elevation: elevation,
          shadowColor: Colors.black.withOpacity(0.06),
          borderRadius: effectiveRadius,
          child: Container(
            padding: padding ?? const EdgeInsets.all(AppTheme.spaceMD),
            decoration: BoxDecoration(
              borderRadius: effectiveRadius,
              border: border ?? Border.all(color: Colors.grey.withOpacity(0.12)),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// 3. StaggeredSlideFade: Staggered entrance animation for lists and cards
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
    this.baseDelay = const Duration(milliseconds: 40),
    this.duration = const Duration(milliseconds: 350),
    this.offset = const Offset(0, 0.08),
  });

  @override
  State<StaggeredSlideFade> createState() => _StaggeredSlideFadeState();
}

class _StaggeredSlideFadeState extends State<StaggeredSlideFade>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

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
      curve: Curves.easeOutCubic,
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
    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: widget.child,
      ),
    );
  }
}

/// 4. PulsingBadge: Gentle animated breathing pulse for active/urgent tags
class PulsingBadge extends StatefulWidget {
  final Widget child;
  final Color pulseColor;
  final bool isPulsing;

  const PulsingBadge({
    super.key,
    required this.child,
    this.pulseColor = const Color(0xFF10B981),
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
    if (!widget.isPulsing) return widget.child;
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

/// 5. AnimatedCounterText: Micro-interaction that rolls numbers up smoothly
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
    this.duration = const Duration(milliseconds: 800),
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
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, _) {
        final text = '${widget.prefix}${_formatNumber(_animation.value)}${widget.suffix}';
        return Text(text, style: widget.style);
      },
    );
  }
}

/// 6. BouncyBookmarkButton: Micro-interaction with burst bounce and heart/bookmark toggle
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
    this.activeColor = const Color(0xFF047857),
    this.inactiveColor = const Color(0xFF9CA3AF),
    this.size = 24.0,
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
      duration: const Duration(milliseconds: 250),
    );
    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.35), weight: 50),
      TweenSequenceItem(tween: Tween(begin: 1.35, end: 1.0), weight: 50),
    ]).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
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
    _controller.reset();
    _controller.forward();
    widget.onChanged?.call(_isBookmarked);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggle,
      child: Padding(
        padding: const EdgeInsets.all(6.0),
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

/// 7. AdaptiveResponsiveContainer: Prevents cutoffs, overflow 23px, and scales smoothly across any mobile screen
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

/// 6. AnimatedRefreshButton: micro-interaction with 360-degree rotation spin, scale bounce, and haptic feedback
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

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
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
    setState(() => _isRefreshing = true);
    _controller.repeat();

    try {
      await widget.onRefresh();
    } finally {
      if (mounted) {
        _controller.stop();
        _controller.reset();
        setState(() => _isRefreshing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return BouncyPress(
      onTap: _isRefreshing ? null : _handlePress,
      child: RotationTransition(
        turns: _controller,
        child: IconButton(
          icon: Icon(Icons.refresh_rounded, color: widget.color ?? Colors.white),
          tooltip: widget.tooltip,
          onPressed: _isRefreshing ? null : _handlePress,
        ),
      ),
    );
  }
}

