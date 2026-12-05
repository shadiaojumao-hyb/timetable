import 'dart:async';

import 'package:flutter/material.dart';

class CountdownText extends StatefulWidget {
  const CountdownText({
    super.key,
    required this.target,
    this.style,
    this.finished = '已开始',
  });

  final DateTime target;
  final TextStyle? style;
  final String finished;

  @override
  State<CountdownText> createState() => _CountdownTextState();
}

class _CountdownTextState extends State<CountdownText> {
  final _remaining = ValueNotifier(Duration.zero);
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(CountdownText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target != widget.target) _start();
  }

  void _start() {
    _timer?.cancel();
    _tick();
    if (_remaining.value > Duration.zero) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    }
  }

  void _tick() {
    _remaining.value = widget.target.difference(DateTime.now());
    if (_remaining.value <= Duration.zero) _timer?.cancel();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _remaining.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: ValueListenableBuilder(
      valueListenable: _remaining,
      builder: (_, duration, _) {
        final hours = duration.inHours.remainder(24).toString().padLeft(2, '0');
        final minutes = duration.inMinutes
            .remainder(60)
            .toString()
            .padLeft(2, '0');
        final seconds = duration.inSeconds
            .remainder(60)
            .toString()
            .padLeft(2, '0');
        return Text(
          duration <= Duration.zero
              ? widget.finished
              : '${duration.inDays}天 $hours:$minutes:$seconds',
          style: widget.style,
        );
      },
    ),
  );
}
