import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show FontFeature;
import 'package:android_intent_plus/android_intent.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:battery_plus/battery_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:url_launcher/url_launcher.dart';

const owner = 'Vandan';
const bg = Color(0xFF05090B), s1 = Color(0xFF0A1316), s2 = Color(0xFF10201F);
const tx = Color(0xFFE8ECEC), tx2 = Color(0xFF9AA3A5), tx3 = Color(0xFF687073);
const accent = Color(0xFF3FC8B4), onAccent = Color(0xFF06201C);
const hair = Color(0x333FC8B4);

const plan = {
  'Push': [['Push-ups', 4, '15'], ['Dumbbell press', 4, '10'], ['Shoulder press', 3, '10'], ['Triceps dips', 3, '12']],
  'Pull': [['Dumbbell rows', 4, '10'], ['Biceps curls', 3, '12'], ['Rear delt raise', 3, '15'], ['Hammer curls', 3, '12']],
  'Legs': [['Squats', 4, '15'], ['Lunges', 3, '12'], ['Romanian deadlift', 4, '10'], ['Calf raises', 4, '20']],
};

Widget t(String s, {double size = 14, Color c = tx, FontWeight w = FontWeight.w400}) => Text(s,
    style: TextStyle(fontSize: size, color: c, fontWeight: size >= 24 ? FontWeight.w300 : w, letterSpacing: size >= 24 ? 2 : 0, fontFeatures: const [FontFeature.tabularFigures()]));

BoxDecoration card([Color c = s1]) =>
    BoxDecoration(color: c, borderRadius: BorderRadius.circular(6), border: Border.all(color: hair));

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
  String lang = 'en-IN', gem = '', provider = 'groq', voiceError = '', state = 'idle', heard = '', voiceName = 'daniel';
  final stt = SpeechToText();
  final rnd = math.Random();
  final msgs = <Map<String, String>>[];
  bool handsFree = false, busy = false, sttReady = false;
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
    voiceName = prefs.getString('voice') ?? 'daniel';
  }

  String get langName => lang == 'hi-IN' ? 'Hindi' : lang == 'gu-IN' ? 'Gujarati' : 'English';

  String get sys {
    final n = DateTime.now();
    return 'You are Ultron, a Jarvis-style personal assistant that runs on the phone of Suthar Vandan; call him Vandan. Time now ${n.hour}:${n.minute.toString().padLeft(2, '0')}, date ${today()}. His workout streak is ${streak()} days. Speak like a calm, witty, capable assistant: one or two short sentences under 180 characters, plain spoken $langName, no markdown. Never reuse wording from your earlier replies; vary how you open and phrase things. Begin every reply with exactly one mood tag in square brackets, one of [cheerful], [calm], [firm], [excited], [warm]. You control the phone. When he asks for a phone action, write your short spoken line, then on a new line exactly ACTION: followed by one line of valid JSON, using one of: {"do":"call","name":""} {"do":"sms","name":"","text":""} {"do":"alarm","hour":0,"min":0,"label":""} (24-hour clock, also use this for reminders) {"do":"timer","seconds":0} {"do":"open","app":"whatsapp|youtube|instagram|spotify|maps|gmail|chrome|camera|settings|wifi|bluetooth"} {"do":"search","q":""} {"do":"youtube","q":""} {"do":"navigate","q":""} {"do":"weather","city":""} {"do":"battery"} {"do":"time"} {"do":"music","cmd":"play|pause|next"} {"do":"note","text":""} {"do":"remember","text":""}. Use remember when he tells you a lasting fact about himself. For weather without a city, use his home city from the facts, or ask. Facts about him: ${facts.join('; ')}.';
  }

  List<String> get facts => prefs.getStringList('facts') ?? [];
  void addFact(String f) {
    prefs.setStringList('facts', [...facts, f]);
    notifyListeners();
  }

  void delFact(int i) {
    prefs.setStringList('facts', [...facts]..removeAt(i));
    notifyListeners();
  }

  Future<bool> open(String u) async {
    try {
      return await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  Future<void> intent(String a, [Map<String, dynamic>? args]) => AndroidIntent(action: a, arguments: args).launch();

  Future<String?> phoneOf(String name) async {
    if (!await FlutterContacts.requestPermission(readonly: true)) return null;
    final all = await FlutterContacts.getContacts(withProperties: true);
    final n = name.toLowerCase();
    for (final c in all) {
      if (c.displayName.toLowerCase().contains(n) && c.phones.isNotEmpty) return c.phones.first.number;
    }
    return null;
  }

  Future<String> weather(String place) async {
    try {
      final g = jsonDecode((await http.get(Uri.parse('https://geocoding-api.open-meteo.com/v1/search?name=${Uri.encodeComponent(place)}&count=1'))).body)['results'][0];
      final w = jsonDecode((await http.get(Uri.parse('https://api.open-meteo.com/v1/forecast?latitude=${g['latitude']}&longitude=${g['longitude']}&current=temperature_2m,weather_code,wind_speed_10m'))).body)['current'];
      final k = w['weather_code'] as int;
      final sky = k == 0 ? 'clear' : k < 4 ? 'partly cloudy' : k < 50 ? 'foggy' : k < 70 ? 'rainy' : k < 80 ? 'snowy' : k < 95 ? 'showery' : 'stormy';
      return '${g['name']}: ${w['temperature_2m']} degrees, $sky, wind ${w['wind_speed_10m']} kilometres an hour.';
    } catch (_) {
      return 'I could not get the weather for $place.';
    }
  }

  Future<String?> act(Map a) async {
    final d = '${a['do']}';
    if (d == 'call' || d == 'sms') {
      final n = await phoneOf('${a['name']}');
      if (n == null) return 'I could not find ${a['name']} in your contacts, or contacts access is off.';
      await open(d == 'call' ? 'tel:$n' : 'sms:$n?body=${Uri.encodeComponent('${a['text'] ?? ''}')}');
    } else if (d == 'alarm') {
      await intent('android.intent.action.SET_ALARM', {'android.intent.extra.alarm.HOUR': a['hour'], 'android.intent.extra.alarm.MINUTES': a['min'], 'android.intent.extra.alarm.MESSAGE': '${a['label'] ?? 'Ultron'}', 'android.intent.extra.alarm.SKIP_UI': true});
    } else if (d == 'timer') {
      await intent('android.intent.action.SET_TIMER', {'android.intent.extra.alarm.LENGTH': a['seconds'], 'android.intent.extra.alarm.SKIP_UI': true});
    } else if (d == 'open') {
      const apps = {'whatsapp': 'whatsapp://send', 'youtube': 'vnd.youtube://', 'instagram': 'instagram://app', 'spotify': 'spotify:', 'maps': 'geo:0,0?q=', 'gmail': 'mailto:', 'chrome': 'https://www.google.com'};
      const sys = {'camera': 'android.media.action.IMAGE_CAPTURE', 'settings': 'android.settings.SETTINGS', 'wifi': 'android.settings.WIFI_SETTINGS', 'bluetooth': 'android.settings.BLUETOOTH_SETTINGS'};
      final k = '${a['app']}'.toLowerCase();
      if (sys.containsKey(k)) {
        await intent(sys[k]!);
      } else if (!(apps.containsKey(k) && await open(apps[k]!))) {
        return 'I could not open $k.';
      }
    } else if (d == 'search') {
      await open('https://www.google.com/search?q=${Uri.encodeComponent('${a['q']}')}');
    } else if (d == 'youtube') {
      await open('https://www.youtube.com/results?search_query=${Uri.encodeComponent('${a['q']}')}');
    } else if (d == 'navigate') {
      if (!await open('google.navigation:q=${Uri.encodeComponent('${a['q']}')}')) await open('geo:0,0?q=${Uri.encodeComponent('${a['q']}')}');
    } else if (d == 'weather') {
      return weather('${a['city']}');
    } else if (d == 'battery') {
      return 'Battery is at ${await Battery().batteryLevel} percent.';
    } else if (d == 'time') {
      final n = DateTime.now();
      return 'It is ${n.hour}:${n.minute.toString().padLeft(2, '0')}.';
    } else if (d == 'music') {
      final c = '${a['cmd']}';
      if (c == 'next') {
        await next();
      } else if ((c == 'play') != playing) {
        await toggle();
      }
    } else if (d == 'note') {
      addNote('${a['text']}');
    } else if (d == 'remember') {
      addFact('${a['text']}');
    }
    return null;
  }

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
  static const gv = ['Charon', 'Orus', 'Fenrir', 'Puck'];

  String choose(List<String> l) => l[rnd.nextInt(l.length)];

  Future<void> playBytes(Uint8List b) async {
    final done = voice.onPlayerComplete.first;
    await voice.play(BytesSource(b));
    try {
      await done.timeout(const Duration(seconds: 45));
    } catch (_) {}
  }

  Future<bool> sayGemini(String s, String mood) async {
    if (gem.isEmpty) return false;
    int code = 0;
    try {
      final r = await http.post(Uri.parse('${gbase}gemini-3.1-flash-tts-preview:generateContent'),
          headers: {'x-goog-api-key': gem, 'Content-Type': 'application/json'},
          body: jsonEncode({
            'contents': [{'parts': [{'text': 'Speak as Jarvis would: a calm, composed British AI assistant with dry wit, in a $mood tone. Say: $s'}]}],
            'generationConfig': {
              'responseModalities': ['AUDIO'],
              'speechConfig': {'voiceConfig': {'prebuiltVoiceConfig': {'voiceName': gv.contains(voiceName) ? voiceName : 'Charon'}}}
            }
          }));
      code = r.statusCode;
      final d = jsonDecode(r.body)['candidates'][0]['content']['parts'][0]['inlineData']['data'];
      await playBytes(wav(base64Decode(d)));
      return true;
    } catch (_) {
      voiceError = 'Gemini voice failed (code $code).';
      return false;
    }
  }

  Future<bool> sayGroq(String s, String mood) async {
    if (key.isEmpty || lang != 'en-IN') return false;
    int code = 0;
    try {
      final chunks = <String>[];
      var cur = '';
      for (final m in RegExp(r'[^.!?]+[.!?]*').allMatches(s)) {
        final p = m.group(0)!.trim();
        if (p.isEmpty) continue;
        if (cur.isNotEmpty && cur.length + p.length > 170) {
          chunks.add(cur);
          cur = '';
        }
        cur = cur.isEmpty ? p : '$cur $p';
      }
      if (cur.isNotEmpty) chunks.add(cur);
      for (final c in chunks) {
        final r = await http.post(Uri.parse('https://api.groq.com/openai/v1/audio/speech'),
            headers: {'Authorization': 'Bearer $key', 'Content-Type': 'application/json'},
            body: jsonEncode({
              'model': 'canopylabs/orpheus-v1-english',
              'voice': gv.contains(voiceName) ? 'daniel' : voiceName,
              'input': '[${mood.split(' ').first}] ${c.substring(0, math.min(c.length, 190))}',
              'response_format': 'wav'
            }));
        code = r.statusCode;
        if (code != 200) throw code;
        await playBytes(r.bodyBytes);
      }
      return true;
    } catch (_) {
      voiceError = 'Groq voice failed (code $code). If it says terms, accept the Orpheus terms in the Groq console playground.';
      return false;
    }
  }

  Future<void> say(String s, [String mood = 'warm']) async {
    busy = true;
    var ok = false;
    if (natural) {
      ok = gv.contains(voiceName) ? (await sayGemini(s, mood) || await sayGroq(s, mood)) : (await sayGroq(s, mood) || await sayGemini(s, mood));
    }
    if (ok) voiceError = '';
    if (!ok) {
      try {
        await tts.awaitSpeakCompletion(true);
        await tts.setLanguage(lang);
        await tts.setSpeechRate(.5);
        await tts.speak(s);
      } catch (_) {}
    }
    busy = false;
  }

  Future<String> hear(int secs) async {
    if (!sttReady) sttReady = await stt.initialize();
    if (!sttReady) return '';
    final c = Completer<String>();
    state = 'listening';
    heard = '';
    notifyListeners();
    await stt.listen(
        localeId: lang.replaceAll('-', '_'),
        listenFor: Duration(seconds: secs),
        pauseFor: const Duration(seconds: 3),
        onResult: (r) {
          heard = r.recognizedWords;
          notifyListeners();
          if (r.finalResult && !c.isCompleted) c.complete(r.recognizedWords);
        });
    final out = await c.future.timeout(Duration(seconds: secs + 3), onTimeout: () => heard);
    await stt.stop();
    state = 'idle';
    notifyListeners();
    return out;
  }

  Future<void> manual() async {
    if (busy) return;
    if (stt.isListening) {
      await stt.stop();
      return;
    }
    final t = await hear(10);
    if (t.trim().isNotEmpty) await handle(t);
  }

  void setHands(bool v) {
    handsFree = v;
    if (v) {
      loop();
    } else {
      stt.stop();
      state = 'idle';
    }
    notifyListeners();
  }

  Future<void> loop() async {
    while (handsFree) {
      if (busy) {
        await Future.delayed(const Duration(milliseconds: 400));
        continue;
      }
      final t = await hear(20);
      if (!sttReady) {
        handsFree = false;
        break;
      }
      final m = RegExp(r'(ultron|altron|oltron|ultran)').firstMatch(t.toLowerCase());
      if (m == null) {
        await Future.delayed(const Duration(milliseconds: 300));
        continue;
      }
      var cmd = t.substring(m.end).replaceFirst(RegExp(r'^[\s,.!?]+'), '');
      if (cmd.isEmpty) {
        await say(choose(['Yes, $owner?', 'Listening.', 'Go ahead.', 'At your service.', 'I am here.']));
        cmd = await hear(8);
      }
      if (cmd.trim().isNotEmpty) await handle(cmd);
    }
    state = 'idle';
    notifyListeners();
  }

  Future<void> handle(String text) async {
    text = text.trim();
    if (text.isEmpty) return;
    busy = true;
    msgs.add({'role': 'user', 'content': text});
    state = 'thinking';
    notifyListeners();
    final l = text.toLowerCase();
    String reply;
    var mood = 'warm';
    if (l.startsWith('note ')) {
      addNote(text.substring(5));
      reply = choose(['Noted.', 'Saved to your notes.', 'Got it, written down.']);
    } else if (l.contains('next song') || l.contains('skip song')) {
      await next();
      reply = choose(['Skipping.', 'Next one.', 'Here is another.', 'Switching it up.']);
    } else if (l.contains('pause') || l.contains('stop music')) {
      if (playing) await toggle();
      reply = choose(['Paused.', 'Music off.', 'Quiet it is.']);
    } else if (l.contains('play music') || l.contains('play song')) {
      if (!playing) await toggle();
      reply = choose(['Music is on.', 'Playing.', 'Back on, then.']);
    } else {
      reply = await ask(msgs.length > 10 ? msgs.sublist(msgs.length - 10) : msgs);
      final mt = RegExp(r'^\[(\w+)\]\s*').firstMatch(reply);
      if (mt != null) {
        mood = mt.group(1)!;
        reply = reply.substring(mt.end);
      }
      final am = RegExp(r'ACTION:\s*(\{.*\})', dotAll: true).firstMatch(reply);
      if (am != null) {
        reply = reply.substring(0, am.start).trim();
        try {
          final res = await act(jsonDecode(am.group(1)!));
          if (res != null) reply = res;
        } catch (_) {
          reply = 'That did not work. Check the permission and try again.';
        }
      }
      if (reply.isEmpty) reply = choose(['Done.', 'On it.', 'Right away.']);
    }
    msgs.add({'role': 'assistant', 'content': reply});
    state = 'speaking';
    notifyListeners();
    await say(reply, mood);
    state = 'idle';
    busy = false;
    notifyListeners();
  }

  Future<String> ask(List<Map<String, String>> h) async {
    if (provider == 'gemini') return askGemini(h);
    if (key.isEmpty) return 'Add your Groq key in Setup first (gear on the Ultron tab).';
    try {
      final r = await http.post(Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
          headers: {'Authorization': 'Bearer $key', 'Content-Type': 'application/json'},
          body: jsonEncode({
            'model': 'openai/gpt-oss-120b',
            'reasoning_effort': 'low',
            'messages': [
              {'role': 'system', 'content': sys},
              ...h
            ]
          }));
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      if (r.statusCode != 200) return '[calm] Groq said: ${j['error']?['message'] ?? r.statusCode}';
      return j['choices'][0]['message']['content'];
    } catch (e) {
      return '[calm] I could not reach Groq. $e';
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
        body: Stack(children: [
          const Positioned.fill(child: CustomPaint(painter: Space())),
          SafeArea(child: IndexedStack(index: i, children: const [Train(), Talk(), Food(), Music(), Tools()])),
          const Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: Hud()))),
        ]),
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
        core.say(core.choose(['Rest is over, $owner. Next set.', 'Time. Go again.', 'The clock is up. Next set.', 'Back to it, $owner.', 'Ready when you are. Next set.']), 'firm and energetic');
      }
      setState(() => rest = math.max(0, rest - 1));
    });
  }

  Future<void> start() async {
    if (!core.playing) await core.toggle();
    core.say(core.choose(['Ready, $owner. $day day. Let us begin.', '$day day, then. Make it count, $owner.', 'Music is up. $day day starts now.', 'Alright $owner, $day day. Show me what you have.']), 'energetic');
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

class _TalkState extends State<Talk> with SingleTickerProviderStateMixin {
  late final AnimationController ac = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
  final ctl = TextEditingController();

  @override
  void dispose() {
    ac.dispose();
    super.dispose();
  }

  String status() => core.state == 'listening'
      ? (core.heard.isEmpty ? 'Listening' : core.heard)
      : core.state == 'thinking'
          ? 'Thinking'
          : core.state == 'speaking'
              ? 'Speaking'
              : core.handsFree
                  ? 'Say "Hey Ultron"'
                  : 'Tap the ring to talk';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: core,
        builder: (_, __) {
          final recent = core.msgs.length > 6 ? core.msgs.sublist(core.msgs.length - 6) : core.msgs;
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Column(children: [
              Row(children: [
                Expanded(child: t('Ultron', size: 28, w: FontWeight.w500)),
                IconButton(
                  icon: const Icon(Icons.settings_outlined),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => Scaffold(appBar: AppBar(title: const Text('Setup'), backgroundColor: bg), body: const Setup()))),
                ),
              ]),
              const SizedBox(height: 8),
              GestureDetector(
                onTap: core.manual,
                child: AnimatedBuilder(animation: ac, builder: (_, __) => CustomPaint(size: const Size(250, 250), painter: Orb(ac.value, core.state, core.handsFree))),
              ),
              const SizedBox(height: 12),
              t(status(), size: 16, c: tx2),
              const SizedBox(height: 16),
              Expanded(
                child: ListView(children: [
                  for (final m in recent)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Align(
                        alignment: m['role'] == 'user' ? Alignment.centerRight : Alignment.centerLeft,
                        child: Text(m['content']!, textAlign: m['role'] == 'user' ? TextAlign.right : TextAlign.left, style: TextStyle(fontSize: m['role'] == 'user' ? 14 : 18, height: 1.35, color: m['role'] == 'user' ? tx3 : tx)),
                      ),
                    ),
                ]),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Hey Ultron hands-free'),
                subtitle: const Text('Works while the app is open and the screen is on'),
                value: core.handsFree,
                onChanged: core.setHands,
              ),
              Row(children: [
                Expanded(child: TextField(controller: ctl, onSubmitted: (v) { ctl.clear(); core.handle(v); }, decoration: deco('Type to Ultron'))),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: () {
                    final v = ctl.text;
                    ctl.clear();
                    core.handle(v);
                  },
                  icon: const Icon(Icons.arrow_upward),
                  style: IconButton.styleFrom(minimumSize: const Size(56, 56), backgroundColor: accent, foregroundColor: onAccent),
                ),
              ]),
            ]),
          );
        },
      );
}

class Space extends CustomPainter {
  const Space();
  @override
  void paint(Canvas c, Size s) {
    final r = math.Random(7);
    for (var i = 0; i < 80; i++) {
      c.drawCircle(Offset(r.nextDouble() * s.width, r.nextDouble() * s.height), r.nextDouble() * 1.2 + .3, Paint()..color = Color.fromRGBO(160, 230, 220, .1 + r.nextDouble() * .35));
    }
  }

  @override
  bool shouldRepaint(Space o) => false;
}

class Hud extends CustomPainter {
  const Hud();
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = const Color(0x663FC8B4)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    const m = 10.0, l = 22.0;
    for (final k in [[0, 0, 1, 1], [1, 0, -1, 1], [0, 1, 1, -1], [1, 1, -1, -1]]) {
      final x = k[0] * s.width + k[2] * m, y = k[1] * s.height + k[3] * m;
      c.drawLine(Offset(x, y), Offset(x + k[2] * l, y), p);
      c.drawLine(Offset(x, y), Offset(x, y + k[3] * l), p);
    }
  }

  @override
  bool shouldRepaint(Hud o) => false;
}

class Orb extends CustomPainter {
  final double t;
  final String st;
  final bool hf;
  Orb(this.t, this.st, this.hf);
  @override
  void paint(Canvas c, Size s) {
    final m = s.center(Offset.zero);
    final r = s.shortestSide / 2;
    final sp = st == 'thinking' ? 6 : st == 'speaking' ? 3 : st == 'listening' ? 2 : 1;
    final active = st != 'idle';
    final col = active || hf ? accent : const Color(0x663FC8B4);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = col;
    c.drawCircle(m, r - 2, ring);
    c.drawCircle(m, r * .62, ring);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = col;
    for (var k = 0; k < 3; k++) {
      c.drawArc(Rect.fromCircle(center: m, radius: r * .86), t * 2 * math.pi * sp + k * 2.09, 1.1, false, arc);
    }
    for (var i = 0; i < 48; i++) {
      final a = i * math.pi / 24 - t * 2 * math.pi * sp;
      final pulse = active ? (math.sin(t * 2 * math.pi * 12 + i * .7) + 1) / 2 : 0.0;
      final d = Offset(math.cos(a), math.sin(a));
      c.drawLine(m + d * (r * .66), m + d * (r * (.72 + pulse * (st == 'speaking' ? .1 : .04))), Paint()..color = col..strokeWidth = 2..strokeCap = StrokeCap.round);
    }
    final pulse = active ? (math.sin(t * 2 * math.pi * 6) + 1) / 2 : .3;
    c.drawCircle(m, r * .3, Paint()..color = accent.withAlpha((40 + pulse * 90).toInt())..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18));
    c.drawCircle(m, r * .17, Paint()..color = col);
  }

  @override
  bool shouldRepaint(Orb o) => true;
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
        DropdownButtonFormField<String>(
          value: core.voiceName,
          decoration: deco('Ultron voice'),
          items: const [
            DropdownMenuItem(value: 'daniel', child: Text('Daniel · Groq')),
            DropdownMenuItem(value: 'troy', child: Text('Troy · Groq')),
            DropdownMenuItem(value: 'austin', child: Text('Austin · Groq')),
            DropdownMenuItem(value: 'Charon', child: Text('Charon · Gemini, deep')),
            DropdownMenuItem(value: 'Orus', child: Text('Orus · Gemini, firm')),
            DropdownMenuItem(value: 'Fenrir', child: Text('Fenrir · Gemini')),
            DropdownMenuItem(value: 'Puck', child: Text('Puck · Gemini, lively')),
          ],
          onChanged: (v) {
            core.voiceName = v ?? 'daniel';
            core.prefs.setString('voice', core.voiceName);
          },
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () async {
            await core.say('Hello Vandan. All systems are online.');
            setState(() {});
          },
          child: const Text('Test voice'),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Natural voice'),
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
        Container(
          padding: const EdgeInsets.all(16),
          decoration: card(),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            t('Phone access', size: 16, w: FontWeight.w500),
            const SizedBox(height: 4),
            t('Ultron asks only for what it needs. Allow them here first.', c: tx2),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: [
              OutlinedButton(
                onPressed: () async {
                  final ok = await core.stt.initialize();
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? 'Microphone allowed' : 'Microphone blocked. Allow it in phone settings.')));
                },
                child: const Text('Microphone'),
              ),
              OutlinedButton(
                onPressed: () async {
                  final ok = await FlutterContacts.requestPermission(readonly: true);
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? 'Contacts allowed' : 'Contacts blocked. Allow them in phone settings.')));
                },
                child: const Text('Contacts'),
              ),
            ]),
          ]),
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
            box('Ultron remembers', [
              if (core.facts.isEmpty) t('Nothing yet. Tell Ultron: remember that I like early workouts.', c: tx2),
              for (var i = 0; i < core.facts.length; i++)
                ListTile(dense: true, contentPadding: EdgeInsets.zero, title: t(core.facts[i]), trailing: IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => core.delFact(i))),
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
