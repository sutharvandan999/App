import 'dart:math' as math;

import 'package:flutter/material.dart';

const bg = Color(0xFF03070A);
const panel = Color(0xFF07131A);
const line = Color(0x2E3FD3C0);
const accent = Color(0xFF3FD3C0);
const accentDim = Color(0x663FD3C0);
const onAccent = Color(0xFF021A17);
const ink = Color(0xFFE6F1F0);
const muted = Color(0xFF7C9695);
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

InputDecoration deco(String l) => InputDecoration(
      labelText: l,
      labelStyle: const TextStyle(color: muted),
      filled: true,
      fillColor: panel,
      enabledBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(4)),
        borderSide: BorderSide(color: line),
      ),
      focusedBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(4)),
        borderSide: BorderSide(color: accent),
      ),
    );

class Brackets extends CustomPainter {
  const Brackets();

  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = accent
      ..strokeWidth = 2;
    const k = 12.0;
    final w = s.width;
    final h = s.height;
    c.drawLine(const Offset(0, 0), const Offset(k, 0), p);
    c.drawLine(const Offset(0, 0), const Offset(0, k), p);
    c.drawLine(Offset(w, 0), Offset(w - k, 0), p);
    c.drawLine(Offset(w, 0), Offset(w, k), p);
    c.drawLine(Offset(0, h), Offset(k, h), p);
    c.drawLine(Offset(0, h), Offset(0, h - k), p);
    c.drawLine(Offset(w, h), Offset(w - k, h), p);
    c.drawLine(Offset(w, h), Offset(w, h - k), p);
  }

  @override
  bool shouldRepaint(Brackets o) => false;
}

class GridBg extends CustomPainter {
  const GridBg();

  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = const Color(0x0D3FD3C0)
      ..strokeWidth = 1;
    for (double x = 0; x < s.width; x += 40) {
      c.drawLine(Offset(x, 0), Offset(x, s.height), p);
    }
    for (double y = 0; y < s.height; y += 40) {
      c.drawLine(Offset(0, y), Offset(s.width, y), p);
    }
  }

  @override
  bool shouldRepaint(GridBg o) => false;
}

class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry pad;
  const Panel({super.key, required this.child, this.pad = const EdgeInsets.all(16)});

  @override
  Widget build(BuildContext context) => CustomPaint(
        foregroundPainter: const Brackets(),
        child: Container(
          width: double.infinity,
          padding: pad,
          decoration: BoxDecoration(color: panel, border: Border.all(color: line)),
          child: child,
        ),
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
        body: Stack(children: [
          const Positioned.fill(child: CustomPaint(painter: GridBg())),
          Positioned.fill(child: SafeArea(top: false, child: child)),
        ]),
      );
}
