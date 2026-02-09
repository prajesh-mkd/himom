import 'package:flutter/material.dart';
import 'dart:math' as math;

import '../theme/himom_theme.dart';

/// PulseIndicator - Visual "heartbeat" animation indicating active listening
/// 
/// Shows a pulsing animation when the service is actively monitoring,
/// providing reassurance to elderly users that Himom is protecting them.
class PulseIndicator extends StatefulWidget {
  final bool isActive;
  final double size;
  final Color? activeColor;
  final Color? inactiveColor;

  const PulseIndicator({
    super.key,
    required this.isActive,
    this.size = 120,
    this.activeColor,
    this.inactiveColor,
  });

  @override
  State<PulseIndicator> createState() => _PulseIndicatorState();
}

class _PulseIndicatorState extends State<PulseIndicator>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _opacityAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );

    _scaleAnimation = Tween<double>(begin: 1.0, end: 1.4).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );

    _opacityAnimation = Tween<double>(begin: 0.6, end: 0.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );

    if (widget.isActive) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(PulseIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive != oldWidget.isActive) {
      if (widget.isActive) {
        _controller.repeat();
      } else {
        _controller.stop();
        _controller.reset();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeColor = widget.activeColor ?? HimomTheme.statusActive;
    final inactiveColor = widget.inactiveColor ?? HimomTheme.statusInactive;
    final currentColor = widget.isActive ? activeColor : inactiveColor;

    return SizedBox(
      width: widget.size * 1.5,
      height: widget.size * 1.5,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Pulse rings
          if (widget.isActive) ...[
            AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                return Transform.scale(
                  scale: _scaleAnimation.value,
                  child: Container(
                    width: widget.size,
                    height: widget.size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: activeColor.withOpacity(_opacityAnimation.value),
                        width: 3,
                      ),
                    ),
                  ),
                );
              },
            ),
            AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                return Transform.scale(
                  scale: _scaleAnimation.value * 0.85,
                  child: Container(
                    width: widget.size,
                    height: widget.size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: activeColor.withOpacity(_opacityAnimation.value * 0.7),
                        width: 2,
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
          
          // Main circle
          Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: currentColor.withOpacity(0.15),
              border: Border.all(
                color: currentColor,
                width: 4,
              ),
              boxShadow: widget.isActive
                  ? [
                      BoxShadow(
                        color: activeColor.withOpacity(0.3),
                        blurRadius: 20,
                        spreadRadius: 5,
                      ),
                    ]
                  : null,
            ),
            child: Center(
              child: Icon(
                widget.isActive ? Icons.shield : Icons.shield_outlined,
                size: widget.size * 0.5,
                color: currentColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// StatusBadge - Small status indicator
class StatusBadge extends StatelessWidget {
  final bool isActive;
  final String label;

  const StatusBadge({
    super.key,
    required this.isActive,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: isActive
            ? HimomTheme.statusActive.withOpacity(0.15)
            : HimomTheme.statusInactive.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isActive ? HimomTheme.statusActive : HimomTheme.statusInactive,
          width: 2,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isActive ? HimomTheme.statusActive : HimomTheme.statusInactive,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: HimomTheme.statusText.copyWith(
              color: isActive ? HimomTheme.statusActive : HimomTheme.statusInactive,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// WaveformIndicator - Audio visualization
class WaveformIndicator extends StatefulWidget {
  final bool isActive;
  final int barCount;
  final double height;
  final Color? color;

  const WaveformIndicator({
    super.key,
    required this.isActive,
    this.barCount = 5,
    this.height = 40,
    this.color,
  });

  @override
  State<WaveformIndicator> createState() => _WaveformIndicatorState();
}

class _WaveformIndicatorState extends State<WaveformIndicator>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  final List<double> _heights = [];
  final math.Random _random = math.Random();

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    // Initialize random heights
    for (int i = 0; i < widget.barCount; i++) {
      _heights.add(0.3 + _random.nextDouble() * 0.7);
    }

    if (widget.isActive) {
      _controller.repeat();
    }

    _controller.addListener(() {
      if (_controller.status == AnimationStatus.completed) {
        setState(() {
          for (int i = 0; i < widget.barCount; i++) {
            _heights[i] = 0.3 + _random.nextDouble() * 0.7;
          }
        });
      }
    });
  }

  @override
  void didUpdateWidget(WaveformIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive != oldWidget.isActive) {
      if (widget.isActive) {
        _controller.repeat();
      } else {
        _controller.stop();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ??
        (widget.isActive ? HimomTheme.primaryBlue : HimomTheme.statusInactive);

    return SizedBox(
      height: widget.height,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(widget.barCount, (index) {
          return AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 6,
            height: widget.isActive
                ? widget.height * _heights[index]
                : widget.height * 0.2,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
            ),
          );
        }),
      ),
    );
  }
}
