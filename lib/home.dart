import 'package:flutter/material.dart';

import 'core.dart';
import 'hud.dart';
import 'setup.dart';

const _wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

class HomePage extends StatefulWidget {
  final VoidCallback onTalk;
  final VoidCallback onTrain;
  const HomePage({super.key, required this.onTalk, required this.onTrain});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late Future<int> bat;
  late Future<Map<String, String>?> wx;
  String? cityUsed;

  @override
  void initState() {
    super.initState();
    bat = core.battery().catchError((_) => -1);
  }

  String _wHint(AsyncSnapshot<Map<String, String>?> s) {
    if (core.city.isEmpty) return 'Set your city in Setup';
    if (s.connectionState != ConnectionState.done) return 'Checking';
    return s.data == null ? 'Unavailable' : s.data!['sky']!;
  }

  String _bHint(AsyncSnapshot<int> s) =>
      s.connectionState != ConnectionState.done ? 'Checking' : 'Phone charge';

  Future<void> _alarm() async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.now());
    if (t == null || !mounted) return;
    await core.run(
      {'do': 'alarm', 'hour': t.hour, 'min': t.minute, 'label': 'Ultron'},
      'Alarm set for ${t.format(context)}.',
    );
  }

  Future<String?> _ask(String title, String hint) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: hudTitle(title, size: 20),
        content: TextField(controller: c, autofocus: true, decoration: deco(hint)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Go')),
        ],
      ),
    );
  }

  Future<void> _call() async {
    final n = await _ask('Call who?', 'Contact name');
    if (n == null || n.isEmpty) return;
    await core.run({'do': 'call', 'name': n}, 'Opening the dialer for $n.');
  }

  Future<void> _nav() async {
    final q = await _ask('Where to?', 'Place or address');
    if (q == null || q.isEmpty) return;
    await core.run({'do': 'navigate', 'q': q}, 'Starting directions to $q.');
  }

  @override
  Widget build(BuildContext context) {
    if (cityUsed != core.city) {
      cityUsed = core.city;
      wx = core.city.isEmpty
          ? Future<Map<String, String>?>.value(null)
          : core.weatherData(core.city);
    }
    final now = DateTime.now();
    final h = now.hour;
    final greet = h < 12 ? 'Good morning' : h < 17 ? 'Good afternoon' : 'Good evening';
    final dayName = dayPlan(now);
    final plan = plans[dayName];
    final when = '${_wd[now.weekday - 1]} ${now.day} ${_mo[now.month - 1]}  ${hm(now)}';

    return ListenableBuilder(
      listenable: core,
      builder: (_, __) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          Row(children: [
            Expanded(child: hudTitle('Ultron', size: 28)),
            IconButton(
              icon: const Icon(Icons.tune, color: muted),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SetupPage()),
              ),
            ),
          ]),
          hudNum(when, size: 13, c: muted),
          const SizedBox(height: 4),
          hudText('$greet, $owner', size: 17),
          const SizedBox(height: 18),
          Center(
            child: GestureDetector(
              onTap: widget.onTalk,
              child: Reactor(state: core.state, size: 210),
            ),
          ),
          const SizedBox(height: 10),
          Center(child: hudText(core.statusLine, c: muted)),
          const SizedBox(height: 22),
          Row(children: [
            Expanded(
              child: FutureBuilder<int>(
                future: bat,
                builder: (_, s) => Stat(
                  name: 'Battery',
                  value: s.hasData && s.data! >= 0 ? '${s.data}%' : '--',
                  hint: _bHint(s),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FutureBuilder<Map<String, String>?>(
                future: wx,
                builder: (_, s) => Stat(
                  name: 'Weather',
                  value: s.data == null ? '--' : '${s.data!['temp']}°',
                  hint: _wHint(s),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: Stat(
                name: 'Streak',
                value: '${core.streak} days',
                hint: '${core.weekSessions} sessions this week',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Stat(
                name: 'Sets today',
                value: '${core.setsToday}',
                hint: plan == null ? 'Rest day' : '${plan.length} exercises planned',
              ),
            ),
          ]),
          const SizedBox(height: 24),
          hudLabel('Today'),
          const SizedBox(height: 8),
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              hudTitle(plan == null ? 'Rest day' : '$dayName day', size: 22),
              const SizedBox(height: 12),
              if (plan != null)
                ...[
                  for (final e in plan)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(children: [
                        Expanded(child: hudText(e.name, size: 15)),
                        hudNum('${e.sets} × ${e.reps}', size: 14, c: muted),
                      ]),
                    ),
                ]
              else
                hudText('Take a walk or stretch today. You can still train from the Train tab.', c: muted),
              const SizedBox(height: 12),
              FilledButton(onPressed: widget.onTrain, child: const Text('Open training')),
            ]),
          ),
          const SizedBox(height: 24),
          hudLabel('Quick actions'),
          const SizedBox(height: 8),
          Panel(
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton(onPressed: core.brief, child: const Text('Brief me')),
              OutlinedButton(
                onPressed: () => core.run({'do': 'timer', 'seconds': 60}, 'One minute timer set.'),
                child: const Text('1 min timer'),
              ),
              OutlinedButton(
                onPressed: () => core.run({'do': 'timer', 'seconds': 300}, 'Five minute timer set.'),
                child: const Text('5 min timer'),
              ),
              OutlinedButton(onPressed: _alarm, child: const Text('Alarm')),
              OutlinedButton(onPressed: core.toggle, child: Text(core.playing ? 'Pause music' : 'Play music')),
              OutlinedButton(onPressed: core.next, child: const Text('Next song')),
              OutlinedButton(onPressed: core.quickWeather, child: const Text('Weather')),
              OutlinedButton(onPressed: core.quickBattery, child: const Text('Battery')),
              OutlinedButton(onPressed: _call, child: const Text('Call someone')),
              OutlinedButton(onPressed: _nav, child: const Text('Navigate')),
            ]),
          ),
          const SizedBox(height: 24),
          hudLabel('Activity'),
          const SizedBox(height: 8),
          Panel(
            child: core.log.isEmpty
                ? hudText('Nothing yet. What you ask Ultron to do will show here.', c: muted)
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final e in core.log.take(6))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(children: [
                          hudNum(e.split('|').first, size: 13, c: muted),
                          const SizedBox(width: 12),
                          Expanded(child: hudText(e.split('|').skip(1).join('|'), size: 14)),
                        ]),
                      ),
                  ]),
          ),
          const SizedBox(height: 24),
          hudLabel('Memory'),
          const SizedBox(height: 8),
          Panel(
            child: hudText(
              core.facts.isEmpty
                  ? 'Ultron remembers nothing yet. Try: Hey Ultron, remember that I train at six.'
                  : '${core.facts.length} things saved. Latest: ${core.facts.last}',
            ),
          ),
        ],
      ),
    );
  }
}
