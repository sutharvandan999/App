import 'package:flutter/material.dart';

import 'core.dart';
import 'hud.dart';
import 'setup.dart';

class TalkPage extends StatefulWidget {
  const TalkPage({super.key});

  @override
  State<TalkPage> createState() => _TalkPageState();
}

class _TalkPageState extends State<TalkPage> {
  final ctl = TextEditingController();

  static const chips = [
    'What can you do?',
    'Plan my workout',
    'Set a 10 minute timer',
    'Battery level',
    'Play music',
    'What time is it',
  ];

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  void send(String v) {
    final t = v.trim();
    ctl.clear();
    if (t.isNotEmpty) core.handle(t);
  }

  Widget bubble(Map<String, String> m) {
    final me = m['role'] == 'user';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Align(
        alignment: me ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 300),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          decoration: BoxDecoration(
            color: me ? null : panel,
            border: me ? null : const Border(left: BorderSide(color: accent, width: 2)),
          ),
          child: hudText(m['content'] ?? '', size: me ? 14 : 16, c: me ? muted : ink),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: core,
        builder: (_, __) {
          final all = core.msgs;
          final recent = all.length > 14 ? all.sublist(all.length - 14) : all;
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Column(children: [
              Row(children: [
                Expanded(child: hudTitle('Ultron', size: 26)),
                if (core.state == 'speaking')
                  TextButton(onPressed: core.stopSpeaking, child: const Text('Stop')),
                IconButton(
                  icon: const Icon(Icons.tune, color: muted),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SetupPage()),
                  ),
                ),
              ]),
              GestureDetector(
                onTap: core.talkOnce,
                child: Reactor(state: core.state, size: 190),
              ),
              const SizedBox(height: 4),
              hudText(core.statusLine, c: muted),
              if (core.voiceError.isNotEmpty) hudText(core.voiceError, size: 12, c: warn),
              const SizedBox(height: 10),
              Expanded(
                child: recent.isEmpty
                    ? Center(
                        child: hudText('Say "Hey Ultron" or tap the ring. Or pick a suggestion below.', c: muted),
                      )
                    : ListView(
                        reverse: true,
                        children: [for (final m in recent.reversed) bubble(m)],
                      ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 38,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final c in chips)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ActionChip(label: Text(c), onPressed: () => core.handle(c)),
                      ),
                  ],
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: hudText('Hey Ultron, hands-free'),
                subtitle: hudText('Works while the app is open and the screen is on', size: 12, c: muted),
                value: core.handsFree,
                onChanged: core.setHandsFree,
              ),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: ctl,
                    onSubmitted: send,
                    decoration: deco('Type to Ultron'),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: () => send(ctl.text),
                  icon: const Icon(Icons.arrow_upward),
                ),
              ]),
            ]),
          );
        },
      );
}
