import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'core.dart';
import 'hud.dart';

class RestDial extends CustomPainter {
  final double f;
  const RestDial(this.f);

  @override
  void paint(Canvas c, Size s) {
    final m = s.center(Offset.zero);
    final r = s.shortestSide / 2 - 4;
    c.drawCircle(
      m,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = line,
    );
    c.drawArc(
      Rect.fromCircle(center: m, radius: r),
      -math.pi / 2,
      2 * math.pi * f.clamp(0.0, 1.0),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = accent,
    );
  }

  @override
  bool shouldRepaint(RestDial o) => o.f != f;
}

class TrainPage extends StatefulWidget {
  const TrainPage({super.key});

  @override
  State<TrainPage> createState() => _TrainPageState();
}

class _TrainPageState extends State<TrainPage> {
  late String day = plans.containsKey(dayPlan(DateTime.now())) ? dayPlan(DateTime.now()) : 'Push';

  void startSession() {
    if (core.songs.isEmpty) {
      core.speakLine('No songs yet. Add some in Library, then Music.', 'calm');
      return;
    }
    if (!core.playing) core.toggle();
    core.speakLine(
      choose([
        'Ready, $owner. $day day. Let us begin.',
        '$day day, then. Make it count, $owner.',
        'Music is up. $day day starts now.',
      ]),
      'excited',
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: core,
        builder: (_, __) {
          final list = plans[day]!;
          final done = core.doneToday;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            children: [
              hudTitle('Train', size: 26),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: Stat(name: 'This week', value: '${core.weekSessions}', hint: 'sessions')),
                const SizedBox(width: 10),
                Expanded(child: Stat(name: 'Streak', value: '${core.streak}', hint: 'days in a row')),
                const SizedBox(width: 10),
                Expanded(child: Stat(name: 'Sets today', value: '${core.setsToday}', hint: 'logged')),
              ]),
              const SizedBox(height: 18),
              Wrap(spacing: 8, children: [
                for (final d in plans.keys)
                  ChoiceChip(
                    label: Text(d),
                    selected: day == d,
                    onSelected: (_) => setState(() => day = d),
                  ),
              ]),
              const SizedBox(height: 16),
              Panel(
                child: Row(children: [
                  SizedBox(
                    width: 92,
                    height: 92,
                    child: CustomPaint(
                      painter: RestDial(core.rest / 60),
                      child: Center(
                        child: hudNum(
                          core.rest == 0 ? 'Ready' : '${core.rest}',
                          size: core.rest == 0 ? 14 : 26,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      hudText(core.rest == 0 ? 'Rest timer' : 'Resting', size: 16, w: FontWeight.w500),
                      const SizedBox(height: 4),
                      hudText('Starts 60 seconds after each logged set.', size: 13, c: muted),
                      if (core.rest > 0)
                        TextButton(onPressed: core.skipRest, child: const Text('Skip rest')),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: startSession,
                child: Text(core.playing ? 'Session running' : 'Start session with music'),
              ),
              const SizedBox(height: 22),
              hudLabel('$day exercises. Tap a circle to log a set.'),
              const SizedBox(height: 8),
              for (var i = 0; i < list.length; i++) ...[
                Panel(
                  pad: const EdgeInsets.all(14),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        hudText(list[i].name, size: 16, w: FontWeight.w500),
                        const SizedBox(height: 4),
                        hudNum('${list[i].sets} × ${list[i].reps}', size: 13, c: muted),
                      ]),
                    ),
                    for (var n = 0; n < list[i].sets; n++)
                      Padding(
                        padding: const EdgeInsets.only(left: 7),
                        child: GestureDetector(
                          onTap: n < (done['$day$i'] ?? 0) ? null : () => core.markSet(day, i),
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: accent),
                              color: n < (done['$day$i'] ?? 0) ? accent : null,
                            ),
                          ),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(height: 8),
              ],
            ],
          );
        },
      );
}
