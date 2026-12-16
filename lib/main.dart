import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show FontFeature;
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart';

const owner = 'Vandan';
const bg = Color(0xFF0F1112), s1 = Color(0xFF161819), s2 = Color(0xFF1D2022);
const tx = Color(0xFFE8ECEC), tx2 = Color(0xFF9AA3A5), tx3 = Color(0xFF687073);
const accent = Color(0xFF3FC8B4), onAccent = Color(0xFF06201C);
const hair = Color(0x14FFFFFF);

const plan = {
  'Push': [['Push-ups', 4, '15'], ['Dumbbell press', 4, '10'], ['Shoulder press', 3, '10'], ['Triceps dips', 3, '12']],
  'Pull': [['Dumbbell rows', 4, '10'], ['Biceps curls', 3, '12'], ['Rear delt raise', 3, '15'], ['Hammer curls', 3, '12']],
  'Legs': [['Squats', 4, '15'], ['Lunges', 3, '12'], ['Romanian deadlift', 4, '10'], ['Calf raises', 4, '20']],
};

Widget t(String s, {double size = 14, Color c = tx, FontWeight w = FontWeight.w400}) => Text(s,
    style: TextStyle(fontSize: size, color: c, fontWeight: w, fontFeatures: const [FontFeature.tabularFigures()]));

BoxDecoration card([Color c = s1]) =>
    BoxDecoration(color: c, borderRadius: BorderRadius.circular(12), border: Border.all(color: hair));

InputDecoration deco(String l) => InputDecoration(
    labelText: l,
    filled: true,
    fillColor: s1,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: hair)));

Uint8List wav(Uint8List pcm) {
  final h = ByteData(44);
  void tag(int o, String x) {
    for (var i = 0; i < 4; i++) {
      h.setUint8(o + i, x.codeUnitAt(i));
    }
  }
  tag(0, 'RIFF');
  h.setUint32(4, 36 + pcm.length, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  h.setUint32(16, 16, Endian.little);
  h.setUint16(20, 1, Endian.little);
  h.setUint16(22, 1, Endian.little);
  h.setUint32(24, 24000, Endian.little);
  h.setUint32(28, 48000, Endian.little);
  h.setUint16(32, 2, Endian.little);
  h.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  h.setUint32(40, pcm.length, Endian.little);
  return (BytesBuilder()..add(h.buffer.asUint8List())..add(pcm)).toBytes();
}

const gbase = 'https://generativelanguage.googleapis.com/v1beta/models/';

class Core extends ChangeNotifier {
  late final player = AudioPlayer();
  late final tts = FlutterTts();
  late final voice = AudioPlayer();
  bool hooked = false, natural = true;
  String lang = 'en-IN', gem = '', provider = 'groq', voiceError = '';
  List<String> songs = [];
  int idx = -1;
  bool playing = false;
  String key = '';
  late SharedPreferences prefs;

  Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    key = prefs.getString('groq') ?? '';
    songs = prefs.getStringList('songs') ?? [];
    lang = prefs.getString('lang') ?? 'en-IN';
    gem = prefs.getString('gem') ?? '';
    provider = prefs.getString('provider') ?? 'groq';
    natural = prefs.getBool('natural') ?? true;
  }

  String get langName => lang == 'hi-IN' ? 'Hindi' : lang == 'gu-IN' ? 'Gujarati' : 'English';

  String get sys =>
      'You are Ultron, the personal and home-gym assistant of Suthar Vandan. Call him Vandan. Answer briefly in $langName, in plain spoken sentences without markdown. Begin every reply with exactly one mood tag in square brackets, one of [cheerful], [calm], [firm], [excited], [warm], chosen to fit what you say.';

  List<String> get notes => prefs.getStringList('notes') ?? [];
  void addNote(String n) {
    prefs.setStringList('notes', [n, ...notes]);
    notifyListeners();
  }

  void delNote(int i) {
    prefs.setStringList('notes', [...notes]..removeAt(i));
    notifyListeners();
  }

  List<String> get weights => prefs.getStringList('weights') ?? [];
  void addWeight(String w) {
    prefs.setStringList('weights', [...weights, '${today()}|$w']);
    notifyListeners();
  }

  Future<String> askGemini(List<Map<String, String>> h) async {
    if (gem.isEmpty) return '[calm] Add your Google AI Studio key in Setup first.';
    try {
      final r = await http.post(Uri.parse('${gbase}gemini-flash-latest:generateContent'),
          headers: {'x-goog-api-key': gem, 'Content-Type': 'application/json'},
          body: jsonEncode({
            'systemInstruction': {'parts': [{'text': sys}]},
            'contents': [for (final m in h) {'role': m['role'] == 'user' ? 'user' : 'model', 'parts': [{'text': m['content']}]}]
          }));
      return jsonDecode(utf8.decode(r.bodyBytes))['candidates'][0]['content']['parts'][0]['text'];
    } catch (_) {
      return '[calm] I could not reach Gemini. Check the key and the connection.';
    }
  }

  Future<String> look(Uint8List b) async {
    try {
      final r = await http.post(Uri.parse('${gbase}gemini-flash-latest:generateContent'),
          headers: {'x-goog-api-key': gem, 'Content-Type': 'application/json'},
          body: jsonEncode({
            'contents': [{'parts': [
              {'inlineData': {'mimeType': 'image/jpeg', 'data': base64Encode(b)}},
              {'text': 'Identify the food in this photo. Estimate calories, protein, carbs and fat for the portion shown. Reply in short plain lines, then one line saying it is an estimate.'}
            ]}]
          }));
      return jsonDecode(utf8.decode(r.bodyBytes))['candidates'][0]['content']['parts'][0]['text'];
    } catch (_) {
      return 'Could not analyse the photo. Check the key and the connection.';
    }
  }

  String get title => idx < 0 ? 'Nothing playing' : songs[idx].split('/').last.replaceAll(RegExp(r'\.\w+$'), '');

  Future<void> pick() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.audio, allowMultiple: true);
    if (r == null) return;
    songs = r.paths.whereType<String>().toList();
    idx = -1;
    await prefs.setStringList('songs', songs);
    notifyListeners();
  }

  Future<void> play(int i) async {
    if (songs.isEmpty) return;
    idx = i % songs.length;
    try {
      if (!hooked) {
        hooked = true;
        player.onPlayerComplete.listen((_) => next());
      }
      await player.play(DeviceFileSource(songs[idx]));
      playing = true;
    } catch (_) {
      playing = false;
    }
    notifyListeners();
  }

  Future<void> toggle() async {
    if (idx < 0) return play(0);
    playing ? await player.pause() : await player.resume();
    playing = !playing;
    notifyListeners();
  }

  Future<void> next() => play(idx + 1);
  Future<void> say(String s, [String mood = 'warm']) async {
    if (natural && gem.isNotEmpty) {
      int code = 0;
      try {
        final r = await http.post(Uri.parse('${gbase}gemini-3.1-flash-tts-preview:generateContent'),
            headers: {'x-goog-api-key': gem, 'Content-Type': 'application/json'},
            body: jsonEncode({
              'contents': [{'parts': [{'text': 'Say in a $mood, natural, human tone: $s'}]}],
              'generationConfig': {
                'responseModalities': ['AUDIO'],
                'speechConfig': {'voiceConfig': {'prebuiltVoiceConfig': {'voiceName': 'Kore'}}}
              }
            }));
        code = r.statusCode;
        final d = jsonDecode(r.body)['candidates'][0]['content']['parts'][0]['inlineData']['data'];
        await voice.play(BytesSource(wav(base64Decode(d))));
        voiceError = '';
        return;
      } catch (_) {
        voiceError = 'Natural voice failed (code $code), using the phone voice.';
      }
    }
    try {
      await tts.setLanguage(lang);
      await tts.setSpeechRate(.5);
      await tts.speak(s);
    } catch (_) {}
  }

  Future<String> ask(List<Map<String, String>> h) async {
    if (provider == 'gemini') return askGemini(h);
    if (key.isEmpty) return 'Add your Groq key in Setup first (gear on the Ultron tab).';
    try {
      final r = await http.post(Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
          headers: {'Authorization': 'Bearer $key', 'Content-Type': 'application/json'},
          body: jsonEncode({
            'model': 'llama-3.3-70b-versatile',
            'messages': [
              {'role': 'system', 'content': sys},
              ...h
            ]
          }));
      return jsonDecode(utf8.decode(r.bodyBytes))['choices'][0]['message']['content'];
    } catch (_) {
      return 'I could not reach Groq. Check the key and the connection.';
    }
  }
}

final core = Core();

String today() => DateTime.now().toIso8601String().substring(0, 10);

int streak() {
  final days = (core.prefs.getStringList('days') ?? []).toSet();
  var d = DateTime.now();
  var n = 0;
  if (!days.contains(today())) d = d.subtract(const Duration(days: 1));
  while (days.contains(d.toIso8601String().substring(0, 10))) {
    n++;
    d = d.subtract(const Duration(days: 1));
  }
  return n;
}

void main() {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    String? err;
    try {
      await core.init();
    } catch (e) {
      err = '$e';
    }
    runApp(MaterialApp(
      title: 'Ultron',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: bg,
        colorScheme: const ColorScheme.dark(primary: accent, onPrimary: onAccent, surface: s1),
        navigationBarTheme: const NavigationBarThemeData(backgroundColor: s1, indicatorColor: s2),
      ),
      home: err == null ? const Shell() : ErrorPage(err),
    ));
  }, (e, s) {});
}

class ErrorPage extends StatelessWidget {
  final String e;
  const ErrorPage(this.e, {super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(20), children: [
            t('Ultron could not start', size: 24, w: FontWeight.w500),
            const SizedBox(height: 12),
            SelectableText(e, style: const TextStyle(color: tx2)),
          ]),
        ),
      );
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int i = 0;
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(child: IndexedStack(index: i, children: const [Train(), Talk(), Food(), Music(), Tools()])),
        bottomNavigationBar: NavigationBar(
          selectedIndex: i,
          onDestinationSelected: (v) => setState(() => i = v),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.fitness_center, size: 20), label: 'Train'),
            NavigationDestination(icon: Icon(Icons.graphic_eq, size: 20), label: 'Ultron'),
            NavigationDestination(icon: Icon(Icons.restaurant_outlined, size: 20), label: 'Food'),
            NavigationDestination(icon: Icon(Icons.library_music_outlined, size: 20), label: 'Music'),
            NavigationDestination(icon: Icon(Icons.handyman_outlined, size: 20), label: 'Tools'),
          ],
        ),
      );
}

class Train extends StatefulWidget {
  const Train({super.key});
  @override
  State<Train> createState() => _TrainState();
}

class _TrainState extends State<Train> {
  String day = 'Push';
  final done = <String, int>{};
  int rest = 0;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    final j = core.prefs.getString('done');
    if (j != null) {
      final m = jsonDecode(j);
      if (m['date'] == today()) done.addAll(Map<String, int>.from(m['done']));
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  void brief() => core.say('Good day, $owner. Today is $day day with ${plan[day]!.length} exercises. Your streak is ${streak()} days.', 'warm and upbeat');

  void startRest() {
    timer?.cancel();
    setState(() => rest = 60);
    timer = Timer.periodic(const Duration(seconds: 1), (x) {
      if (!mounted) {
        x.cancel();
        return;
      }
      if (rest <= 1) {
        x.cancel();
        core.say('Rest is over, $owner. Next set.', 'firm and energetic');
      }
      setState(() => rest = math.max(0, rest - 1));
    });
  }

  Future<void> start() async {
    if (!core.playing) await core.toggle();
    core.say('Ready, $owner. $day day. Let us begin.', 'energetic');
  }

  @override
  Widget build(BuildContext context) {
    final list = plan[day]!;
    return ListView(padding: const EdgeInsets.fromLTRB(20, 24, 20, 24), children: [
      t('$day day', size: 28, w: FontWeight.w500),
      const SizedBox(height: 4),
      t('Streak ${streak()} days · rest timer runs 60 seconds', c: tx2),
      const SizedBox(height: 16),
      Row(children: [
        for (final d in plan.keys)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(label: Text(d), selected: day == d, onSelected: (_) => setState(() => day = d)),
          ),
      ]),
      const SizedBox(height: 16),
      Row(children: [
        for (final e in [['Streak', '${streak()}d'], ['Sets today', '${done.values.fold(0, (a, b) => a + b)}'], ['Exercises', '${list.length}']])
          Expanded(
            child: Container(
              margin: EdgeInsets.only(right: e[0] == 'Exercises' ? 0 : 8),
              padding: const EdgeInsets.all(12),
              decoration: card(),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [t(e[1], size: 20, w: FontWeight.w500), t(e[0], size: 12, c: tx2)]),
            ),
          ),
      ]),
      const SizedBox(height: 16),
      Container(
        height: 240,
        decoration: card(),
        child: Stack(alignment: Alignment.center, children: [
          Padding(padding: const EdgeInsets.all(20), child: CustomPaint(size: Size.infinite, painter: Dial(rest / 60))),
          Column(mainAxisSize: MainAxisSize.min, children: [
            t(rest == 0 ? 'Ready' : '$rest', size: 44, w: FontWeight.w500),
            t(rest == 0 ? 'Log a set to start rest' : 'seconds of rest', c: tx2),
          ]),
        ]),
      ),
      const SizedBox(height: 12),
      FilledButton(onPressed: start, child: const Text('Start workout with music')),
      const SizedBox(height: 8),
      OutlinedButton(onPressed: brief, child: const Text('Brief me')),
      const SizedBox(height: 24),
      for (var n = 0; n < list.length; n++) ...[
        Container(
          padding: const EdgeInsets.all(16),
          decoration: card(),
          child: Row(children: [
            Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              t(list[n][0] as String, size: 16, w: FontWeight.w500),
              const SizedBox(height: 4),
              t('${list[n][1]} sets of ${list[n][2]}', c: tx2),
            ])),
            OutlinedButton(
              onPressed: () {
                final k = '$day$n';
                setState(() => done[k] = math.min((list[n][1] as int), (done[k] ?? 0) + 1));
                core.prefs.setString('done', jsonEncode({'date': today(), 'done': done}));
                final ds = core.prefs.getStringList('days') ?? [];
                if (!ds.contains(today())) core.prefs.setStringList('days', [...ds, today()]);
                startRest();
              },
              child: Text('${done['$day$n'] ?? 0} / ${list[n][1]}'),
            ),
          ]),
        ),
        const SizedBox(height: 8),
      ],
    ]);
  }
}

class Dial extends CustomPainter {
  final double f;
  Dial(this.f);
  @override
  void paint(Canvas c, Size s) {
    final m = s.center(Offset.zero);
    final r = s.shortestSide / 2;
    for (var i = 0; i < 60; i++) {
      final a = -math.pi / 2 + i * math.pi / 30;
      final on = i < (f * 60).round();
      final p = Paint()
        ..color = (on ? accent : const Color(0x1FFFFFFF))
        ..strokeWidth = on ? 3 : 2
        ..strokeCap = StrokeCap.round;
      final d = Offset(math.cos(a), math.sin(a));
      c.drawLine(m + d * (r - 12), m + d * r, p);
    }
  }

  @override
  bool shouldRepaint(Dial o) => o.f != f;
}

class Talk extends StatefulWidget {
  const Talk({super.key});
  @override
  State<Talk> createState() => _TalkState();
}

class _TalkState extends State<Talk> {
  final msgs = <Map<String, String>>[];
  final ctl = TextEditingController();
  final stt = SpeechToText();
  bool listening = false, busy = false;

  Future<void> send(String text) async {
    text = text.trim();
    if (text.isEmpty) return;
    ctl.clear();
    setState(() {
      msgs.add({'role': 'user', 'content': text});
      busy = true;
    });
    final l = text.toLowerCase();
    String reply;
    if (l.contains('next song')) {
      await core.next();
      reply = 'Next song.';
    } else if (l.startsWith('note ')) {
      core.addNote(text.substring(5));
      reply = 'Note saved.';
    } else if (l.contains('pause') || l.contains('stop music')) {
      if (core.playing) await core.toggle();
      reply = 'Music paused.';
    } else if (l.contains('play music')) {
      if (!core.playing) await core.toggle();
      reply = 'Playing your music.';
    } else {
      reply = await core.ask(msgs.length > 10 ? msgs.sublist(msgs.length - 10) : msgs);
    }
    var mood = 'warm';
    final mt = RegExp(r'^\[(\w+)\]\s*').firstMatch(reply);
    if (mt != null) {
      mood = mt.group(1)!;
      reply = reply.substring(mt.end);
    }
    setState(() {
      msgs.add({'role': 'assistant', 'content': reply});
      busy = false;
    });
    core.say(reply, mood);
  }

  Future<void> mic() async {
    if (listening) {
      await stt.stop();
      setState(() => listening = false);
      return;
    }
    if (!await stt.initialize()) return;
    setState(() => listening = true);
    stt.listen(localeId: core.lang.replaceAll('-', '_'), onResult: (r) {
      if (r.finalResult) {
        setState(() => listening = false);
        send(r.recognizedWords);
      }
    });
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
        child: Column(children: [
          Row(children: [
            Expanded(child: t('Ultron', size: 28, w: FontWeight.w500)),
            IconButton(
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => Scaffold(appBar: AppBar(title: const Text('Setup'), backgroundColor: bg), body: const Setup()))),
            ),
          ]),
          const SizedBox(height: 4),
          Align(alignment: Alignment.centerLeft, child: t('Ask anything, $owner', c: tx2)),
          const SizedBox(height: 16),
          Expanded(
            child: ListView(children: [
              for (final m in msgs)
                Align(
                  alignment: m['role'] == 'user' ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    constraints: const BoxConstraints(maxWidth: 300),
                    decoration: card(m['role'] == 'user' ? s2 : s1),
                    child: t(m['content']!),
                  ),
                ),
              if (busy) t('Thinking', c: tx3),
            ]),
          ),
          Row(children: [
            Expanded(
              child: TextField(
                controller: ctl,
                onSubmitted: send,
                decoration: InputDecoration(
                  hintText: 'Message',
                  filled: true,
                  fillColor: s1,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: hair)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: mic,
              icon: Icon(listening ? Icons.stop : Icons.mic),
              style: IconButton.styleFrom(minimumSize: const Size(56, 56), backgroundColor: accent, foregroundColor: onAccent),
            ),
          ]),
        ]),
      );
}

class Music extends StatelessWidget {
  const Music({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: core,
        builder: (_, __) => ListView(padding: const EdgeInsets.fromLTRB(20, 24, 20, 24), children: [
          t('Music', size: 28, w: FontWeight.w500),
          const SizedBox(height: 4),
          t('${core.songs.length} songs from this phone', c: tx2),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: card(),
            child: Row(children: [
              Expanded(child: t(core.title, size: 16, w: FontWeight.w500)),
              IconButton(onPressed: core.toggle, icon: Icon(core.playing ? Icons.pause : Icons.play_arrow)),
              IconButton(onPressed: core.next, icon: const Icon(Icons.skip_next)),
            ]),
          ),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: core.pick, child: const Text('Choose songs')),
          const SizedBox(height: 16),
          for (var i = 0; i < core.songs.length; i++)
            ListTile(
              dense: true,
              title: t(core.songs[i].split('/').last, c: i == core.idx ? accent : tx),
              onTap: () => core.play(i),
            ),
        ]),
      );
}

class Setup extends StatefulWidget {
  const Setup({super.key});
  @override
  State<Setup> createState() => _SetupState();
}

class _SetupState extends State<Setup> {
  final ctl = TextEditingController(text: core.key);
  final gctl = TextEditingController(text: core.gem);
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.fromLTRB(20, 24, 20, 24), children: [
        t('Setup', size: 28, w: FontWeight.w500),
        const SizedBox(height: 4),
        t('The key is stored only on this phone', c: tx2),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          value: core.lang,
          decoration: InputDecoration(
            labelText: 'Voice language',
            filled: true,
            fillColor: s1,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: hair)),
          ),
          items: const [
            DropdownMenuItem(value: 'en-IN', child: Text('English')),
            DropdownMenuItem(value: 'hi-IN', child: Text('Hindi')),
            DropdownMenuItem(value: 'gu-IN', child: Text('Gujarati')),
          ],
          onChanged: (v) {
            core.lang = v ?? 'en-IN';
            core.prefs.setString('lang', core.lang);
          },
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: core.provider,
          decoration: deco('Chat brain'),
          items: const [DropdownMenuItem(value: 'groq', child: Text('Groq')), DropdownMenuItem(value: 'gemini', child: Text('Google Gemini'))],
          onChanged: (v) {
            core.provider = v ?? 'groq';
            core.prefs.setString('provider', core.provider);
          },
        ),
        const SizedBox(height: 12),
        TextField(controller: gctl, obscureText: true, decoration: deco('Google AI Studio key')),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Natural voice (needs Google key)'),
          value: core.natural,
          onChanged: (v) => setState(() {
            core.natural = v;
            core.prefs.setBool('natural', v);
          }),
        ),
        if (core.voiceError.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 12), child: t(core.voiceError, c: tx2)),
        TextField(
          controller: ctl,
          obscureText: true,
          decoration: InputDecoration(
            labelText: 'Groq API key',
            filled: true,
            fillColor: s1,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: hair)),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () async {
            core.key = ctl.text.trim();
            core.gem = gctl.text.trim();
            await core.prefs.setString('gem', core.gem);
            await core.prefs.setString('groq', core.key);
            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved')));
          },
          child: const Text('Save'),
        ),
      ]);
}

class Food extends StatefulWidget {
  const Food({super.key});
  @override
  State<Food> createState() => _FoodState();
}

class _FoodState extends State<Food> {
  String out = '';
  bool busy = false;
  Uint8List? img;

  Future<void> pick(ImageSource src) async {
    if (core.gem.isEmpty) {
      setState(() => out = 'Add your Google AI Studio key first (gear on the Ultron tab).');
      return;
    }
    final x = await ImagePicker().pickImage(source: src, maxWidth: 1024, imageQuality: 70);
    if (x == null) return;
    final b = await x.readAsBytes();
    setState(() {
      img = b;
      busy = true;
      out = '';
    });
    final r = await core.look(b);
    setState(() {
      out = r;
      busy = false;
    });
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.fromLTRB(20, 24, 20, 24), children: [
        t('Food', size: 28, w: FontWeight.w500),
        const SizedBox(height: 4),
        t('Photo of a meal in, calories and protein out', c: tx2),
        const SizedBox(height: 16),
        if (img != null) ...[
          ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(img!, height: 220, width: double.infinity, fit: BoxFit.cover)),
          const SizedBox(height: 12),
        ],
        Row(children: [
          Expanded(child: FilledButton(onPressed: () => pick(ImageSource.camera), child: const Text('Camera'))),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton(onPressed: () => pick(ImageSource.gallery), child: const Text('Gallery'))),
        ]),
        const SizedBox(height: 12),
        if (busy) t('Looking at your meal', c: tx3),
        if (out.isNotEmpty) ...[
          Container(width: double.infinity, padding: const EdgeInsets.all(16), decoration: card(), child: t(out)),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: () => core.say(out, 'calm and clear'), child: const Text('Read it to me')),
        ],
      ]);
}

class Tools extends StatefulWidget {
  const Tools({super.key});
  @override
  State<Tools> createState() => _ToolsState();
}

class _ToolsState extends State<Tools> {
  final note = TextEditingController(), kg = TextEditingController(), w = TextEditingController(), reps = TextEditingController();
  String rm = '';

  Widget box(String title, List<Widget> c) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: card(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [t(title, size: 16, w: FontWeight.w500), const SizedBox(height: 12), ...c]),
      );

  void calc() {
    final a = double.tryParse(w.text), b = int.tryParse(reps.text);
    if (a == null || b == null || b < 1) return;
    final x = a * (1 + b / 30);
    setState(() => rm = 'Estimated 1RM ${x.toStringAsFixed(1)} kg · 80% ${(x * .8).toStringAsFixed(1)} · 70% ${(x * .7).toStringAsFixed(1)}');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: core,
        builder: (_, __) {
          final ws = core.weights;
          final first = ws.isEmpty ? 0.0 : double.tryParse(ws.first.split('|')[1]) ?? 0;
          final last = ws.isEmpty ? 0.0 : double.tryParse(ws.last.split('|')[1]) ?? 0;
          const num = TextInputType.numberWithOptions(decimal: true);
          return ListView(padding: const EdgeInsets.fromLTRB(20, 24, 20, 24), children: [
            t('Tools', size: 28, w: FontWeight.w500),
            const SizedBox(height: 16),
            box('Notes', [
              Row(children: [
                Expanded(child: TextField(controller: note, decoration: deco('New note'))),
                IconButton(
                  icon: const Icon(Icons.add),
                  onPressed: () {
                    if (note.text.trim().isEmpty) return;
                    core.addNote(note.text.trim());
                    note.clear();
                  },
                ),
              ]),
              for (var i = 0; i < core.notes.length; i++)
                ListTile(dense: true, contentPadding: EdgeInsets.zero, title: t(core.notes[i]), trailing: IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => core.delNote(i))),
            ]),
            box('Body weight', [
              Row(children: [
                Expanded(child: TextField(controller: kg, keyboardType: num, decoration: deco('Today in kg'))),
                IconButton(
                  icon: const Icon(Icons.add),
                  onPressed: () {
                    if (double.tryParse(kg.text) == null) return;
                    core.addWeight(kg.text.trim());
                    kg.clear();
                  },
                ),
              ]),
              if (ws.length > 1) Padding(padding: const EdgeInsets.only(top: 8), child: t('Change since first entry: ${(last - first).toStringAsFixed(1)} kg', c: tx2)),
              for (final e in ws.reversed.take(5)) Padding(padding: const EdgeInsets.only(top: 4), child: t('${e.split('|')[0]}   ${e.split('|')[1]} kg', c: tx2)),
            ]),
            box('One-rep max', [
              Row(children: [
                Expanded(child: TextField(controller: w, keyboardType: num, decoration: deco('Weight kg'))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: reps, keyboardType: TextInputType.number, decoration: deco('Reps'))),
              ]),
              const SizedBox(height: 8),
              FilledButton(onPressed: calc, child: const Text('Calculate')),
              if (rm.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: t(rm, c: tx2)),
            ]),
          ]);
        },
      );
}
