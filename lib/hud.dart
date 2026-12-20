import 'dart:math' as math;

import 'package:flutter/material.dart';

const bg = Color(0xFF040A0D);
const panel = Color(0xFF0A161B);
const line = Color(0x2E3FD3C0);
const accent = Color(0xFF3FD3C0);
const accentDim = Color(0x663FD3C0);
const onAccent = Color(0xFF021A17);
const ink = Color(0xFFE6F1F0);
const muted = Color(0xFF86A09E);
const warn = Color(0xFFE0A458);

Widget hudTitle(String s, {double size = 28}) => Text(
      s,
      style: TextStyle(fontSize: size, fontWeight: FontWeight.w400, color: ink),
    );

Widget hudLabel(String s) => Text(
      s,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: muted),
    );

Widget hudText(String s, {double size = 15, Color c = ink, FontWeight w = FontWeight.w400}) => Text(
      s,
      style: TextStyle(fontSize: size, color: c, fontWeight: w, height: 1.4),
    );

Widget hudNum(String s, {double size = 22, Color c = ink}) => Text(
      s,
      style: TextStyle(fontFamily: 'monospace', fontSize: size, color: c),
    );

OutlineInputBorder _border(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: c),
    );

InputDecoration deco(String l) => InputDecoration(
      labelText: l,
      labelStyle: const TextStyle(color: muted),
      filled: true,
      fillColor: panel,
      border: _border(line),
      enabledBorder: _border(line),
      focusedBorder: _border(accent),
    );

class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry pad;
  const Panel({super.key, required this.child, this.pad = const EdgeInsets.all(16)});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: pad,
        decoration: BoxDecoration(
          color: panel,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: line),
        ),
        child: child,
      );
}

class Stat extends StatelessWidget {
  final String name;
  final String value;
  final String hint;
  const Stat({super.key, required this.name, required this.value, this.hint = ''});

  @override
  Widget build(BuildContext context) => Panel(
        pad: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            hudLabel(name),
            const SizedBox(height: 10),
            hudNum(value, size: 24),
            if (hint.isNotEmpty) ...[
              const SizedBox(height: 4),
              hudText(hint, size: 12, c: muted),
            ],
          ],
        ),
      );
}

class Reactor extends StatefulWidget {
  final String state;
  final double size;
  const Reactor({super.key, required this.state, this.size = 200});

  @override
  State<Reactor> createState() => _ReactorState();
}

class _ReactorState extends State<Reactor> with SingleTickerProviderStateMixin {
  late final AnimationController ac =
      AnimationController(vsync: this, duration: const Duration(seconds: 10));

  @override
  void initState() {
    super.initState();
    if (widget.state != 'idle') ac.repeat();
  }

  @override
  void didUpdateWidget(Reactor old) {
    super.didUpdateWidget(old);
    if (widget.state != 'idle') {
      if (!ac.isAnimating) ac.repeat();
    } else {
      ac.stop();
    }
  }

  @override
  void dispose() {
    ac.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: ac,
        builder: (_, __) => CustomPaint(
          size: Size.square(widget.size),
          painter: ReactorPainter(ac.value, widget.state),
        ),
      );
}

class ReactorPainter extends CustomPainter {
  final double t;
  final String st;
  const ReactorPainter(this.t, this.st);

  @override
  void paint(Canvas c, Size s) {
    final m = s.center(Offset.zero);
    final r = s.shortestSide / 2 - 3;
    final active = st != 'idle';
    final spin = st == 'thinking' ? 3.0 : st == 'speaking' ? 2.0 : st == 'listening' ? 1.5 : 0.4;
    final ang = t * 2 * math.pi;
    final col = active ? accent : accentDim;

    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = accentDim;
    c.drawCircle(m, r, ring);
    c.drawCircle(m, r * .74, ring);

    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = col;
    for (var k = 0; k < 3; k++) {
      c.drawArc(Rect.fromCircle(center: m, radius: r * .9), ang * spin + k * 2.094, .8, false, arc);
    }

    final tick = Paint()
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..color = col;
    for (var i = 0; i < 60; i++) {
      final a = i * math.pi / 30 - ang * spin * .5;
      final d = Offset(math.cos(a), math.sin(a));
      final pulse = active ? (math.sin(ang * 6 + i * .5) + 1) / 2 : 0.0;
      c.drawLine(m + d * (r * .8), m + d * (r * (.8 + .08 * pulse)), tick);
    }

    c.drawCircle(m, r * .14, Paint()..color = col);
  }

  @override
  bool shouldRepaint(ReactorPainter o) => true;
}

class SubPage extends StatelessWidget {
  final String title;
  final Widget child;
  const SubPage({super.key, required this.title, required this.child});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: bg,
        appBar: AppBar(
          backgroundColor: bg,
          elevation: 0,
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w400)),
        ),
        body: SafeArea(top: false, child: child),
      );
}
