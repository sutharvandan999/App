import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'core.dart';
import 'hud.dart';
import 'setup.dart';

class LibraryPage extends StatelessWidget {
  const LibraryPage({super.key});

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          hudTitle('Library', size: 26),
          const SizedBox(height: 14),
          const _Tile(name: 'Food scan', hint: 'Photo of a meal. Calories and protein, estimated.', page: FoodPage()),
          const _Tile(name: 'Music', hint: 'Songs from this phone, with play, pause and next.', page: MusicPage()),
          const _Tile(name: 'Notes and memory', hint: 'Quick notes, and facts Ultron should remember.', page: NotesPage()),
          const _Tile(name: 'Body weight and max', hint: 'Weight log, change over time, one-rep max.', page: WeightPage()),
          const _Tile(name: 'Setup', hint: 'Keys, voice, language, city and phone access.', page: SetupPage()),
        ],
      );
}

class _Tile extends StatelessWidget {
  final String name;
  final String hint;
  final Widget page;
  const _Tile({required this.name, required this.hint, required this.page});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: GestureDetector(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
          child: Panel(
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  hudText(name, size: 17, w: FontWeight.w500),
                  const SizedBox(height: 4),
                  hudText(hint, size: 13, c: muted),
                ]),
              ),
              const Icon(Icons.chevron_right, color: muted),
            ]),
          ),
        ),
      );
}

class FoodPage extends StatefulWidget {
  const FoodPage({super.key});

  @override
  State<FoodPage> createState() => _FoodPageState();
}

class _FoodPageState extends State<FoodPage> {
  Uint8List? img;
  String out = '';
  bool busy = false;

  Future<void> pick(ImageSource src) async {
    final x = await ImagePicker().pickImage(source: src, maxWidth: 1024, imageQuality: 70);
    if (x == null) return;
    final b = await x.readAsBytes();
    setState(() {
      img = b;
      busy = true;
      out = '';
    });
    final r = await core.look(b);
    if (!mounted) return;
    setState(() {
      out = r;
      busy = false;
    });
  }

  @override
  Widget build(BuildContext context) => SubPage(
        title: 'Food scan',
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            if (core.gemKey.isEmpty) ...[
              hudText('Food scan uses your Google AI Studio key. Add it in Setup.', size: 13, c: warn),
              const SizedBox(height: 12),
            ],
            if (img != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Image.memory(img!, height: 240, width: double.infinity, fit: BoxFit.cover),
              ),
              const SizedBox(height: 12),
            ],
            Row(children: [
              Expanded(
                child: FilledButton(onPressed: () => pick(ImageSource.camera), child: const Text('Camera')),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(onPressed: () => pick(ImageSource.gallery), child: const Text('Gallery')),
              ),
            ]),
            const SizedBox(height: 12),
            if (busy) hudText('Looking at your meal', c: muted),
            if (out.isNotEmpty) ...[
              Panel(child: hudText(out)),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: () => core.speakLine(out, 'calm'), child: const Text('Read it to me')),
            ],
          ],
        ),
      );
}

class MusicPage extends StatelessWidget {
  const MusicPage({super.key});

  @override
  Widget build(BuildContext context) => SubPage(
        title: 'Music',
        child: ListenableBuilder(
          listenable: core,
          builder: (_, __) => ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            children: [
              Panel(
                child: Row(children: [
                  Expanded(child: hudText(core.title, size: 16, w: FontWeight.w500)),
                  IconButton(
                    onPressed: core.toggle,
                    icon: Icon(core.playing ? Icons.pause : Icons.play_arrow, color: accent),
                  ),
                  IconButton(
                    onPressed: core.next,
                    icon: const Icon(Icons.skip_next, color: accent),
                  ),
                ]),
              ),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: core.pickSongs, child: const Text('Choose songs from this phone')),
              const SizedBox(height: 14),
              hudLabel('${core.songs.length} songs'),
              for (var i = 0; i < core.songs.length; i++)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: hudText(
                    core.songs[i].split('/').last,
                    size: 14,
                    c: i == core.idx ? accent : ink,
                  ),
                  onTap: () => core.playAt(i),
                ),
            ],
          ),
        ),
      );
}

class NotesPage extends StatefulWidget {
  const NotesPage({super.key});

  @override
  State<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends State<NotesPage> {
  final nc = TextEditingController();
  final fc = TextEditingController();

  @override
  void dispose() {
    nc.dispose();
    fc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SubPage(
        title: 'Notes and memory',
        child: ListenableBuilder(
          listenable: core,
          builder: (_, __) => ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            children: [
              hudLabel('Notes'),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: TextField(controller: nc, decoration: deco('New note'))),
                IconButton(
                  icon: const Icon(Icons.add, color: accent),
                  onPressed: () {
                    final t = nc.text.trim();
                    if (t.isEmpty) return;
                    core.addNote(t);
                    nc.clear();
                  },
                ),
              ]),
              for (var i = 0; i < core.notes.length; i++)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: hudText(core.notes[i], size: 15),
                  trailing: IconButton(
                    icon: const Icon(Icons.close, size: 18, color: muted),
                    onPressed: () => core.delNote(i),
                  ),
                ),
              const SizedBox(height: 24),
              hudLabel('Things Ultron remembers'),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: TextField(controller: fc, decoration: deco('For example: I train at 6 am'))),
                IconButton(
                  icon: const Icon(Icons.add, color: accent),
                  onPressed: () {
                    final t = fc.text.trim();
                    if (t.isEmpty) return;
                    core.addFact(t);
                    fc.clear();
                  },
                ),
              ]),
              const SizedBox(height: 8),
              if (core.facts.isEmpty)
                hudText('Nothing yet. Ultron uses these facts when it answers you.', c: muted),
              for (var i = 0; i < core.facts.length; i++)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: hudText(core.facts[i], size: 15),
                  trailing: IconButton(
                    icon: const Icon(Icons.close, size: 18, color: muted),
                    onPressed: () => core.delFact(i),
                  ),
                ),
            ],
          ),
        ),
      );
}

class WeightPage extends StatefulWidget {
  const WeightPage({super.key});

  @override
  State<WeightPage> createState() => _WeightPageState();
}

class _WeightPageState extends State<WeightPage> {
  final kg = TextEditingController();
  final w = TextEditingController();
  final reps = TextEditingController();
  String rm = '';

  @override
  void dispose() {
    kg.dispose();
    w.dispose();
    reps.dispose();
    super.dispose();
  }

  void calc() {
    final a = double.tryParse(w.text);
    final b = int.tryParse(reps.text);
    if (a == null || b == null || b < 1) return;
    final x = a * (1 + b / 30);
    setState(() {
      rm = 'One-rep max about ${x.toStringAsFixed(1)} kg. '
          '80 percent is ${(x * .8).toStringAsFixed(1)} kg, '
          '70 percent is ${(x * .7).toStringAsFixed(1)} kg.';
    });
  }

  @override
  Widget build(BuildContext context) {
    const kbd = TextInputType.numberWithOptions(decimal: true);
    return SubPage(
      title: 'Body weight and max',
      child: ListenableBuilder(
        listenable: core,
        builder: (_, __) {
          final ws = core.weights;
          final first = ws.isEmpty ? 0.0 : (double.tryParse(ws.first.split('|')[1]) ?? 0.0);
          final last = ws.isEmpty ? 0.0 : (double.tryParse(ws.last.split('|')[1]) ?? 0.0);
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            children: [
              hudLabel('Body weight'),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: TextField(controller: kg, keyboardType: kbd, decoration: deco('Today, in kg'))),
                IconButton(
                  icon: const Icon(Icons.add, color: accent),
                  onPressed: () {
                    final v = kg.text.trim();
                    if (double.tryParse(v) == null) return;
                    core.addWeight(v);
                    kg.clear();
                  },
                ),
              ]),
              const SizedBox(height: 12),
              if (ws.length > 1)
                Panel(
                  child: hudText('Change since the first entry: ${(last - first).toStringAsFixed(1)} kg'),
                ),
              const SizedBox(height: 8),
              for (final e in ws.reversed.take(8))
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(children: [
                    hudNum(e.split('|')[0], size: 13, c: muted),
                    const Spacer(),
                    hudNum('${e.split('|')[1]} kg', size: 15),
                  ]),
                ),
              const SizedBox(height: 26),
              hudLabel('One-rep max estimate'),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: TextField(controller: w, keyboardType: kbd, decoration: deco('Weight, kg'))),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: reps,
                    keyboardType: TextInputType.number,
                    decoration: deco('Reps'),
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              FilledButton(onPressed: calc, child: const Text('Calculate')),
              if (rm.isNotEmpty) ...[
                const SizedBox(height: 12),
                Panel(child: hudText(rm)),
              ],
            ],
          );
        },
      ),
    );
  }
}
