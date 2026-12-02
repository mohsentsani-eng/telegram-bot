import 'package:flutter/material.dart';

Duration motionDuration(BuildContext context, int milliseconds) =>
    MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : Duration(milliseconds: milliseconds);

/// Finite, event-driven motion. The child keeps its state when [event] changes.
class MotionBeat extends StatefulWidget {
  const MotionBeat({
    super.key,
    required this.event,
    required this.builder,
    required this.child,
    this.milliseconds = 420,
    this.playOnMount = true,
  });

  final Object? event;
  final TransitionBuilderWithProgress builder;
  final Widget child;
  final int milliseconds;
  final bool playOnMount;

  @override
  State<MotionBeat> createState() => _MotionBeatState();
}

typedef TransitionBuilderWithProgress = Widget Function(
  BuildContext context,
  double progress,
  Widget child,
);

class _MotionBeatState extends State<MotionBeat>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, value: 1);
  bool _started = false;

  void _play() {
    final duration = motionDuration(context, widget.milliseconds);
    if (duration == Duration.zero) {
      _controller.value = 1;
    } else {
      _controller.duration = duration;
      _controller.forward(from: 0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started && widget.playOnMount) _play();
    if (MediaQuery.disableAnimationsOf(context)) _controller.value = 1;
    _started = true;
  }

  @override
  void didUpdateWidget(MotionBeat oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.event != widget.event) _play();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) =>
            widget.builder(context, _controller.value, child!),
      );
}

/// Preserves the underlying Material button's focus, keyboard and ink behavior.
class MotionPress extends StatefulWidget {
  const MotionPress({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<MotionPress> createState() => _MotionPressState();
}

class _MotionPressState extends State<MotionPress> {
  int? _pointer;

  void _release(PointerEvent event) {
    if (_pointer == event.pointer) setState(() => _pointer = null);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (event) {
          if (widget.enabled && _pointer == null) {
            setState(() => _pointer = event.pointer);
          }
        },
        onPointerUp: _release,
        onPointerCancel: _release,
        child: AnimatedScale(
          scale: widget.enabled &&
                  _pointer != null &&
                  !MediaQuery.disableAnimationsOf(context)
              ? .965
              : 1,
          curve: Curves.easeOutCubic,
          duration: motionDuration(context, 110),
          child: widget.child,
        ),
      );
}

Widget motionArrival(BuildContext context, double progress, Widget child) {
  final arrived = Curves.easeOutCubic.transform(progress);
  return Transform.translate(
    offset: Offset(0, 10 * (1 - arrived)),
    child: Opacity(opacity: .86 + .14 * arrived, child: child),
  );
}

class ApexPageTransitions extends PageTransitionsBuilder {
  const ApexPageTransitions();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context) || route.fullscreenDialog)
      return child;
    final eased = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    return FadeTransition(
      opacity: Tween<double>(begin: .82, end: 1).animate(eased),
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, .035), end: Offset.zero)
            .animate(eased),
        child: child,
      ),
    );
  }
}
