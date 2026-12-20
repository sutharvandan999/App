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
    return Align(
      alignment: me ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        constraints: const BoxConstraints(maxWidth: 300),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: me ? const Color(0xFF123A3A) : panel,
          borderRadius: BorderRadius.circular(18),
        ),
        child: hudText(m['content'] ?? '', size: me ? 14 : 16),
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
                child: Reactor(state: core.state, size: 180),
              ),
              const SizedBox(height: 6),
              hudText(core.statusLine, c: muted),
              if (core.wakeError.isNotEmpty) ...[
                const SizedBox(height: 4),
                hudText(core.wakeError, size: 12, c: warn),
              ],
              if (core.voiceError.isNotEmpty) ...[
                const SizedBox(height: 4),
                hudText(core.voiceError, size: 12, c: warn),
              ],
              const SizedBox(height: 10),
              Expanded(
                child: recent.isEmpty
                    ? Center(
                        child: hudText(
                          'Say "Hey Ultron" or tap the ring. Or pick a suggestion below.',
                          c: muted,
                        ),
                      )
                    : ListView(
                        reverse: true,
                        children: [for (final m in recent.reversed) bubble(m)],
                      ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final c in chips)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ActionChip(
                          label: Text(c),
                          backgroundColor: panel,
                          side: const BorderSide(color: line),
                          onPressed: () => core.handle(c),
                        ),
                      ),
                  ],
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: hudText('Hey Ultron, always listening'),
                subtitle: hudText(
                  core.wakeReady
                      ? 'On. Works while the app is open.'
                      : 'Needs the offline model, or a Picovoice key.',
                  size: 12,
                  c: muted,
                ),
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
