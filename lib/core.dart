import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:android_intent_plus/android_intent.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:battery_plus/battery_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:porcupine_flutter/porcupine_manager.dart';
import 'package:archive/archive.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vosk_flutter_service/vosk_flutter.dart';

const owner = 'Vandan';
const gbase = 'https://generativelanguage.googleapis.com/v1beta/models/';
const groqChat = 'openai/gpt-oss-120b';
const groqTts = 'canopylabs/orpheus-v1-english';
const geminiChat = 'gemini-flash-latest';
const defaultTts = 'gemini-2.5-flash-preview-tts';
const voskModelName = 'vosk-model-small-en-us-0.15';
const voskUrl = 'https://alphacephei.com/vosk/models/vosk-model-small-en-us-0.15.zip';
const geminiVoices = ['Charon', 'Orus', 'Fenrir', 'Puck'];
const groqVoices = ['daniel', 'troy', 'austin', 'diana', 'hannah', 'autumn'];
const toneOk = {'cheerful', 'calm', 'excited', 'warm', 'friendly'};

class Ex {
  final String name;
  final int sets;
  final String reps;
  const Ex(this.name, this.sets, this.reps);
}

const plans = <String, List<Ex>>{
  'Push': [
    Ex('Push-ups', 4, '15'),
    Ex('Dumbbell press', 4, '10'),
    Ex('Shoulder press', 3, '10'),
    Ex('Triceps dips', 3, '12'),
  ],
  'Pull': [
    Ex('Dumbbell rows', 4, '10'),
    Ex('Biceps curls', 3, '12'),
    Ex('Rear delt raise', 3, '15'),
    Ex('Hammer curls', 3, '12'),
  ],
  'Legs': [
    Ex('Squats', 4, '15'),
    Ex('Lunges', 3, '12'),
    Ex('Romanian deadlift', 4, '10'),
    Ex('Calf raises', 4, '20'),
  ],
};

const weekPlan = ['Rest', 'Push', 'Pull', 'Legs', 'Push', 'Pull', 'Legs'];

String dayPlan(DateTime d) => weekPlan[d.weekday % 7];

String today() => DateTime.now().toIso8601String().substring(0, 10);

String hm(DateTime n) =>
    '${n.hour.toString().padLeft(2, '0')}:${n.minute.toString().padLeft(2, '0')}';

final _rnd = math.Random();

String choose(List<String> l) => l[_rnd.nextInt(l.length)];

int streakCount(List<String> dayList) {
  final ds = dayList.toSet();
  var d = DateTime.now();
  var n = 0;
  if (!ds.contains(today())) d = d.subtract(const Duration(days: 1));
  while (ds.contains(d.toIso8601String().substring(0, 10))) {
    n++;
    d = d.subtract(const Duration(days: 1));
  }
  return n;
}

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

class Core extends ChangeNotifier {
  late SharedPreferences prefs;
  final player = AudioPlayer();
  final voicePlayer = AudioPlayer();
  final tts = FlutterTts();
  final stt = SpeechToText();
  final msgs = <Map<String, String>>[];

  List<String> songs = [];
  int idx = -1;
  bool playing = false;
  bool handsFree = false;
  bool busy = false;
  bool sttReady = false;
  String state = 'idle';
  String heard = '';
  String voiceError = '';
  int rest = 0;
  Timer? _rt;
  Completer<void>? _spoken;
  PorcupineManager? _pm;
  bool wakeReady = false;
  String wakeError = '';
  String lastErr = '';
  String groqErr = '';
  String geminiErr = '';
  dynamic _vosk;
  dynamic _voskModel;
  dynamic _voskRec;
  dynamic _speech;
  Completer<String>? _voskWaiter;
  String offlineStatus = '';
  bool _usingVosk = false;
  String wakeHeard = '';

  Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    songs = prefs.getStringList('songs') ?? [];
    player.onPlayerComplete.listen((_) => next());
    await tts.awaitSpeakCompletion(true);
    try {
      await FlutterForegroundTask.init(
        androidNotificationOptions: AndroidNotificationOptions(
          channelId: 'ultron_wake',
          channelName: 'Hey Ultron',
          channelDescription: 'Shows while Hey Ultron is listening',
        ),
        iosNotificationOptions: IOSNotificationOptions(),
        foregroundTaskOptions: ForegroundTaskOptions(allowWakeLock: true),
      );
    } catch (_) {}
  }

  String get groqKey => prefs.getString('groq') ?? '';
  String get gemKey => prefs.getString('gem') ?? '';
  String get provider => prefs.getString('provider') ?? 'groq';
  bool get natural => prefs.getBool('natural') ?? true;
  String get voice => prefs.getString('voice') ?? 'daniel';
  String get lang => prefs.getString('lang') ?? 'en-IN';
  String get city => prefs.getString('city') ?? '';
  String get ttsModel => prefs.getString('ttsModel') ?? defaultTts;
  String get picoKey => prefs.getString('pico') ?? '';
  bool get offlineOn => prefs.getBool('offline') ?? true;
  List<String> get facts => prefs.getStringList('facts') ?? [];
  List<String> get notes => prefs.getStringList('notes') ?? [];
  List<String> get weights => prefs.getStringList('weights') ?? [];
  List<String> get log => prefs.getStringList('log') ?? [];
  List<String> get days => prefs.getStringList('days') ?? [];

  String get langName => lang == 'hi-IN' ? 'Hindi' : lang == 'gu-IN' ? 'Gujarati' : 'English';

  String get title => idx < 0 || songs.isEmpty
      ? 'Nothing playing'
      : songs[idx].split('/').last.replaceAll(RegExp(r'\.\w+$'), '');

  int get streak => streakCount(days);

  int get weekSessions {
    final cut = DateTime.now().subtract(const Duration(days: 7)).toIso8601String().substring(0, 10);
    return days.where((d) => d.compareTo(cut) >= 0).length;
  }

  Map<String, int> get doneToday {
    final j = prefs.getString('done');
    if (j == null) return {};
    final m = jsonDecode(j) as Map<String, dynamic>;
    if (m['date'] != today()) return {};
    return Map<String, int>.from(m['done'] as Map);
  }

  int get setsToday => doneToday.values.fold(0, (a, b) => a + b);

  String get statusLine {
    if (state == 'listening') return heard.isEmpty ? 'Listening' : heard;
    if (state == 'thinking') return 'Thinking';
    if (state == 'speaking') return 'Speaking';
    if (lastErr.isNotEmpty) return 'Could not hear. Try again.';
    if (handsFree && wakeReady) {
      return wakeHeard.isEmpty ? 'Say "Hey Ultron"' : 'Heard: $wakeHeard';
    }
    return 'Standing by';
  }

  String get sys {
    final n = DateTime.now();
    final know = facts.isEmpty ? 'none yet' : facts.join('; ');
    return 'You are Ultron, a Jarvis-style personal assistant on the phone of Suthar Vandan. '
        'Call him $owner. It is ${hm(n)} on ${today()}. '
        'Home city: ${city.isEmpty ? 'not set' : city}. Workout streak: $streak days. '
        'Reply in one or two short sentences under 180 characters, in plain spoken $langName, '
        'with no markdown or lists. Never repeat an earlier reply, and vary your wording. '
        'Begin with one mood tag in square brackets: [cheerful], [calm], [firm], [excited] or [warm]. '
        'For a phone action, add one more line that starts exactly with ACTION: followed by one JSON object '
        'from this list: {"do":"call","name":""}, {"do":"sms","name":"","text":""}, '
        '{"do":"alarm","hour":7,"min":30,"label":""}, {"do":"timer","seconds":600}, '
        '{"do":"open","app":"whatsapp|youtube|instagram|spotify|maps|gmail|camera|settings|wifi|bluetooth"}, '
        '{"do":"search","q":""}, {"do":"youtube","q":""}, {"do":"navigate","q":""}, '
        '{"do":"weather","city":""}, {"do":"battery"}, {"do":"time"}, '
        '{"do":"music","cmd":"play|pause|next"}, {"do":"note","text":""}, {"do":"remember","text":""}. '
        'Use remember when he states a lasting fact about himself. Use alarm for reminders too, '
        'with 24-hour time. Facts he asked you to remember: $know.';
  }

  Future<void> put(String k, Object v) async {
    if (v is String) {
      await prefs.setString(k, v);
    } else if (v is bool) {
      await prefs.setBool(k, v);
    } else if (v is List<String>) {
      await prefs.setStringList(k, v);
    }
    notifyListeners();
  }

  void addLog(String s) {
    put('log', ['${hm(DateTime.now())}|$s', ...log].take(40).toList());
  }

  Future<void> addNote(String t) async {
    await put('notes', [t, ...notes]);
    addLog('Note saved');
  }

  Future<void> delNote(int i) => put('notes', [...notes]..removeAt(i));

  Future<void> addFact(String t) async {
    await put('facts', [...facts, t]);
    addLog('Remembered a fact');
  }

  Future<void> delFact(int i) => put('facts', [...facts]..removeAt(i));

  Future<void> addWeight(String kg) => put('weights', [...weights, '${today()}|$kg']);

  Future<void> markSet(String day, int i) async {
    final ex = plans[day]![i];
    final d = doneToday;
    final k = '$day$i';
    d[k] = math.min(ex.sets, (d[k] ?? 0) + 1);
    await put('done', jsonEncode({'date': today(), 'done': d}));
    if (!days.contains(today())) await put('days', [...days, today()]);
    addLog('Set logged, ${ex.name}');
    startRest(60);
  }

  void startRest([int secs = 60]) {
    _rt?.cancel();
    rest = secs;
    notifyListeners();
    _rt = Timer.periodic(const Duration(seconds: 1), (t) {
      rest--;
      if (rest <= 0) {
        rest = 0;
        t.cancel();
        speakLine(
          choose(['Rest is over, $owner. Next set.', 'Time. Go again.', 'Back to it, $owner.', 'Ready when you are.']),
          'excited',
        );
      }
      notifyListeners();
    });
  }

  void skipRest() {
    _rt?.cancel();
    rest = 0;
    notifyListeners();
  }

  Future<void> pickSongs() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.audio, allowMultiple: true);
    if (r == null) return;
    songs = r.paths.whereType<String>().toList();
    idx = -1;
    await put('songs', songs);
  }

  Future<void> playAt(int i) async {
    if (songs.isEmpty) return;
    idx = i % songs.length;
    try {
      await player.play(DeviceFileSource(songs[idx]));
      playing = true;
    } catch (_) {
      playing = false;
    }
    notifyListeners();
  }

  Future<void> toggle() async {
    if (idx < 0) {
      await playAt(0);
      return;
    }
    if (playing) {
      await player.pause();
    } else {
      await player.resume();
    }
    playing = !playing;
    notifyListeners();
  }

  Future<void> next() => playAt(idx + 1);

  Future<bool> sayGemini(String s, String mood) async {
    if (gemKey.isEmpty) return false;
    try {
      final r = await http.post(
        Uri.parse('$gbase$ttsModel:generateContent'),
        headers: {'x-goog-api-key': gemKey, 'Content-Type': 'application/json'},
        body: jsonEncode({
          'contents': [
            {
              'parts': [
                {'text': 'Say in a $mood, calm and composed tone: $s'}
              ]
            }
          ],
          'generationConfig': {
            'responseModalities': ['AUDIO'],
            'speechConfig': {
              'voiceConfig': {
                'prebuiltVoiceConfig': {
                  'voiceName': geminiVoices.contains(voice) ? voice : 'Charon',
                }
              }
            },
          },
        }),
      );
      if (r.statusCode != 200) {
        geminiErr = 'Gemini voice: error ${r.statusCode}. Check the voice model name in Setup.';
        return false;
      }
      final d = jsonDecode(r.body)['candidates'][0]['content']['parts'][0]['inlineData']['data'] as String;
      geminiErr = '';
      await playBytes(wav(base64Decode(d)));
      return true;
    } catch (_) {
      geminiErr = 'Gemini voice failed. Check the connection and the voice model name.';
      return false;
    }
  }

  List<String> chunk(String s, int max) {
    final out = <String>[];
    var cur = '';
    for (final m in RegExp(r'[^.!?]+[.!?]*').allMatches(s)) {
      final p = m.group(0)!.trim();
      if (p.isEmpty) continue;
      if (cur.isNotEmpty && cur.length + p.length + 1 > max) {
        out.add(cur);
        cur = p;
      } else {
        cur = cur.isEmpty ? p : '$cur $p';
      }
    }
    if (cur.isNotEmpty) out.add(cur);
    return out;
  }

  String _groqMsg(http.Response r) {
    try {
      final j = jsonDecode(r.body);
      final e = j is Map ? j['error'] : null;
      final msg = e is Map ? e['message'] : null;
      return 'Groq voice: ${msg ?? 'error ${r.statusCode}'}.';
    } catch (_) {
      return 'Groq voice: error ${r.statusCode}.';
    }
  }

  Future<bool> sayGroq(String s, String mood) async {
    if (groqKey.isEmpty || lang != 'en-IN') return false;
    final v = groqVoices.contains(voice) ? voice : 'daniel';
    try {
      for (final c in chunk(s, 150)) {
        final text = c.length > 190 ? c.substring(0, 190) : c;
        final r = await http.post(
          Uri.parse('https://api.groq.com/openai/v1/audio/speech'),
          headers: {'Authorization': 'Bearer $groqKey', 'Content-Type': 'application/json'},
          body: jsonEncode({'model': groqTts, 'voice': v, 'input': text, 'response_format': 'wav'}),
        );
        if (r.statusCode != 200) {
          groqErr = _groqMsg(r);
          return false;
        }
        groqErr = '';
        await playBytes(r.bodyBytes);
      }
      return true;
    } catch (_) {
      groqErr = 'Groq voice could not connect.';
      return false;
    }
  }

  Future<void> playBytes(Uint8List b) async {
    final c = Completer<void>();
    _spoken = c;
    final sub = voicePlayer.onPlayerComplete.listen((_) {
      if (!c.isCompleted) c.complete();
    });
    try {
      await voicePlayer.play(BytesSource(b));
      await c.future.timeout(const Duration(seconds: 45), onTimeout: () {});
    } finally {
      await sub.cancel();
    }
  }

  Future<void> say(String s, [String mood = 'warm']) async {
    final m = toneOk.contains(mood) ? mood : 'warm';
    var ok = false;
    if (natural) {
      ok = geminiVoices.contains(voice)
          ? (await sayGemini(s, m)) || (await sayGroq(s, m))
          : (await sayGroq(s, m)) || (await sayGemini(s, m));
    }
    voiceError = ok || !natural ? '' : [geminiErr, groqErr].where((e) => e.isNotEmpty).join(' ');
    if (ok) return;
    try {
      await tts.setLanguage(lang);
      await tts.setSpeechRate(.5);
      await tts.speak(s);
    } catch (_) {}
  }

  Future<void> stopSpeaking() async {
    await voicePlayer.stop();
    await tts.stop();
    if (_spoken != null && !_spoken!.isCompleted) _spoken!.complete();
  }

  void _cap() {
    if (msgs.length > 40) msgs.removeRange(0, msgs.length - 40);
  }

  Uint8List chimePcm() {
    const rate = 24000;
    final out = BytesBuilder();
    for (final f in [880.0, 1320.0]) {
      final n = (rate * 0.16).round();
      for (var i = 0; i < n; i++) {
        final env = math.sin(math.pi * i / n);
        final s = (math.sin(2 * math.pi * f * i / rate) * env * 0.35 * 32767).round();
        final v = s & 0xFFFF;
        out.addByte(v & 0xFF);
        out.addByte((v >> 8) & 0xFF);
      }
    }
    return out.toBytes();
  }

  Future<void> speakLine(String s, String mood) async {
    msgs.add({'role': 'assistant', 'content': s});
    _cap();
    busy = true;
    state = 'speaking';
    notifyListeners();
    try {
      await say(s, mood);
    } finally {
      busy = false;
      state = 'idle';
      notifyListeners();
    }
  }

  Future<bool> offlineModelReady() async {
    final d = await getApplicationSupportDirectory();
    return Directory('${d.path}/$voskModelName').exists();
  }

  Future<String> hear(int secs) async {
    if (offlineOn && await offlineModelReady()) {
      try {
        return await hearOffline(secs);
      } catch (_) {
        lastErr = 'Offline speech failed. Using the phone speech engine.';
      }
    }
    return _hearOnline(secs);
  }

  String _voskText(String raw, String key) {
    try {
      final j = jsonDecode(raw);
      return '${j[key] ?? ''}'.trim();
    } catch (_) {
      return '';
    }
  }

  Future<void> _loadVosk() async {
    if (_speech != null) return;
    final d = await getApplicationSupportDirectory();
    final vosk = VoskFlutterPlugin.instance();
    _voskModel = await vosk.createModel('${d.path}/$voskModelName');
    _voskRec = await vosk.createRecognizer(model: _voskModel, sampleRate: 16000);
    final svc = await vosk.initSpeechService(_voskRec);
    svc.onPartial().listen((s) {
      if (_voskWaiter != null) {
        heard = _voskText(s, 'partial');
        notifyListeners();
      }
    });
    svc.onResult().listen((s) {
      final t = _voskText(s, 'text');
      final w = _voskWaiter;
      if (w != null) {
        if (t.isNotEmpty && !w.isCompleted) w.complete(t);
        return;
      }
      if (t.isEmpty || !handsFree || busy) return;
      wakeHeard = t;
      notifyListeners();
      final after = _wakeRest(t);
      if (after != null) _onWake(after);
    });
    _speech = svc;
  }

  String? _wakeRest(String t) {
    final m = RegExp(
      r'\b(ultron|altron|oltron|ultran|ultrin|old tron|alter on|ultra on|alt ron|ultra ron)\b',
      caseSensitive: false,
    ).firstMatch(t);
    if (m == null) return null;
    return t.substring(m.end).replaceFirst(RegExp(r'^[\s,.!?]+'), '').trim();
  }

  Future<void> _startVoskWake() async {
    if (!await offlineModelReady()) {
      handsFree = false;
      wakeError = 'Download the offline model in Setup first. Hey Ultron needs it when there is no Picovoice key.';
      notifyListeners();
      return;
    }
    await _loadVosk();
    _usingVosk = true;
    await _speech.start();
    wakeReady = true;
  }

  Future<String> hearOffline(int secs) async {
    await _loadVosk();
    final c = Completer<String>();
    _voskWaiter = c;
    state = 'listening';
    heard = '';
    lastErr = '';
    notifyListeners();
    try {
      await _speech.start();
      final out = await c.future.timeout(Duration(seconds: secs), onTimeout: () => heard);
      if (out.trim().isEmpty) lastErr = 'nothing heard';
      return out;
    } finally {
      _voskWaiter = null;
      try {
        await _speech.stop();
      } catch (_) {}
      state = 'idle';
      notifyListeners();
    }
  }

  Future<void> downloadOffline() async {
    final d = await getApplicationSupportDirectory();
    final zip = File('${d.path}/vosk-model.zip');
    final client = http.Client();
    offlineStatus = 'Downloading the offline model, about 40 MB...';
    notifyListeners();
    try {
      final resp = await client.send(http.Request('GET', Uri.parse(voskUrl)));
      if (resp.statusCode != 200) {
        throw 'Download failed with code ${resp.statusCode}.';
      }
      final sink = zip.openWrite();
      await resp.stream.pipe(sink);
      offlineStatus = 'Unpacking the model...';
      notifyListeners();
      final ar = ZipDecoder().decodeBytes(await zip.readAsBytes());
      for (final f in ar) {
        if (!f.isFile) continue;
        final out = File('${d.path}/${f.name}');
        await out.create(recursive: true);
        await out.writeAsBytes(f.content as List<int>);
      }
      if (await zip.exists()) await zip.delete();
      offlineStatus = 'Offline model ready.';
    } catch (e) {
      offlineStatus = 'Could not download the offline model. $e';
    } finally {
      client.close();
      notifyListeners();
    }
  }

  Future<String> _hearOnline(int secs) async {

    try {
      if (!sttReady) {
        sttReady = await stt.initialize(onError: (e) {
          lastErr = '${e.errorMsg}';
        });
      }
      if (!sttReady) {
        lastErr = 'Speech recognition is not available on this phone.';
        return '';
      }
      final want = lang.replaceAll('-', '_');
      final locs = await stt.locales();
      String? loc;
      if (locs.any((l) => l.localeId == want)) {
        loc = want;
      } else if (lang.startsWith('en')) {
        for (final l in locs) {
          if (l.localeId.startsWith('en')) {
            loc = l.localeId;
            break;
          }
        }
      }
      final c = Completer<String>();
      state = 'listening';
      heard = '';
      lastErr = '';
      notifyListeners();
      await stt.listen(
        localeId: loc,
        listenFor: Duration(seconds: secs),
        pauseFor: const Duration(milliseconds: 1500),
        onResult: (r) {
          heard = r.recognizedWords;
          notifyListeners();
          if (r.finalResult && !c.isCompleted) c.complete(r.recognizedWords);
        },
      );
      final out = await c.future.timeout(Duration(seconds: secs + 4), onTimeout: () => heard);
      await stt.stop();
      if (out.trim().isEmpty) lastErr = 'nothing heard';
      return out;
    } catch (_) {
      lastErr = 'microphone error';
      return '';
    } finally {
      state = 'idle';
      notifyListeners();
    }
  }

  Future<void> _pauseWake() async {
    try {
      if (_usingVosk) {
        if (_speech != null) await _speech.stop();
      } else {
        await _pm?.stop();
      }
    } catch (_) {}
  }

  Future<void> _restartWake() async {
    if (!handsFree || !wakeReady) return;
    try {
      if (_usingVosk) {
        if (_speech != null) await _speech.start();
      } else {
        await _pm?.start();
      }
    } catch (_) {}
  }

  Future<void> talkOnce() async {
    if (state == 'speaking') {
      await stopSpeaking();
      return;
    }
    if (busy) return;
    if (stt.isListening) {
      await stt.stop();
      return;
    }
    await _pauseWake();
    try {
      final t = await hear(10);
      if (t.trim().isNotEmpty) await handle(t);
    } finally {
      await _restartWake();
    }
  }

  Future<PorcupineManager> _makeWake() async {
    final data = await rootBundle.load('assets/hey_ultron.ppn');
    final dir = await getApplicationSupportDirectory();
    final f = File('${dir.path}/hey_ultron.ppn');
    await f.writeAsBytes(data.buffer.asUint8List(), flush: true);
    return PorcupineManager.fromKeywordPaths(
      picoKey,
      [f.path],
      (int i) => _onWake(),
      errorCallback: (e) {
        handsFree = false;
        wakeReady = false;
        wakeError = 'Wake word stopped: $e';
        notifyListeners();
      },
    );
  }

  Future<void> startWake() async {
    wakeError = '';
    wakeReady = false;
    try {
      if (picoKey.isEmpty) {
        await _startVoskWake();
      } else {
        _usingVosk = false;
        _pm ??= await _makeWake();
        await _pm!.start();
        wakeReady = true;
      }
    } catch (_) {
      handsFree = false;
      wakeError = picoKey.isEmpty
          ? 'Hey Ultron could not start offline. Check the offline model in Setup.'
          : 'Hey Ultron could not start. Check the Picovoice key and assets/hey_ultron.ppn.';
    }
    notifyListeners();
  }

  Future<void> resetWake() async {
    try {
      await _pm?.delete();
    } catch (_) {}
    _pm = null;
    wakeReady = false;
  }

  Future<void> setHandsFree(bool v) async {
    if (v) {
      final mic = await Permission.microphone.request();
      if (!mic.isGranted) {
        handsFree = false;
        wakeError = 'Allow the microphone for Ultron, then turn this on again.';
        notifyListeners();
        return;
      }
      await Permission.notification.request();
      handsFree = true;
      notifyListeners();
      await _startKeepAlive();
      await startWake();
    } else {
      handsFree = false;
      await _pauseWake();
      await _stopKeepAlive();
      wakeError = '';
      state = 'idle';
      notifyListeners();
    }
  }

  Future<void> _startKeepAlive() async {
    try {
      if (await FlutterForegroundTask.isRunningService) return;
      await FlutterForegroundTask.startService(
        serviceId: 256,
        notificationTitle: 'Hey Ultron is listening',
        notificationText: 'Say "Hey Ultron" any time',
        serviceTypes: [ForegroundServiceTypes.microphone],
      );
    } catch (_) {}
  }

  Future<void> _stopKeepAlive() async {
    try {
      await FlutterForegroundTask.stopService();
    } catch (_) {}
  }

  Future<void> _onWake([String preset = '']) async {
    if (busy || !handsFree) return;
    busy = true;
    state = 'listening';
    notifyListeners();
    try {
      await _pauseWake();
      await playBytes(wav(chimePcm()));
      final cmd = preset.isNotEmpty ? preset : await hear(8);
      if (cmd.trim().isNotEmpty) {
        busy = false;
        await handle(cmd);
      }
    } finally {
      busy = false;
      state = 'idle';
      notifyListeners();
      await _restartWake();
    }
  }

  Future<void> onAppPaused() => _pauseWake();

  Future<void> onAppResumed() => _restartWake();

  Future<void> handle(String text) async {
    text = text.trim();
    if (text.isEmpty) return;
    busy = true;
    state = 'thinking';
    msgs.add({'role': 'user', 'content': text});
    _cap();
    notifyListeners();
    try {
      final l = text.toLowerCase();
      var out = '';
      var mood = 'warm';
      if (l.startsWith('note ')) {
        await addNote(text.substring(5));
        out = choose(['Noted.', 'Saved to your notes.', 'Written down.']);
      } else if (l.contains('next song') || l.contains('skip song')) {
        await next();
        out = choose(['Skipping.', 'Next one.', 'Switching it up.']);
      } else if (l.contains('pause music') || l.contains('stop music')) {
        if (playing) await toggle();
        out = choose(['Paused.', 'Music off.']);
      } else if (l.contains('play music') || l.contains('play song')) {
        if (!playing) await toggle();
        out = choose(['Music is on.', 'Playing.']);
      } else if (l.contains('battery')) {
        final b = await battery().catchError((_) => -1);
        out = b < 0 ? 'I could not read the battery.' : 'Battery is at $b percent.';
      } else if (l == 'time' || l.contains('what time')) {
        out = 'It is ${hm(DateTime.now())}.';
      } else if (l == 'stop' || l.contains('stop talking')) {
        await stopSpeaking();
      } else {
        var raw = await brain(msgs.length > 10 ? msgs.sublist(msgs.length - 10) : msgs);
        final mt = RegExp(r'^\s*\[(\w+)\]\s*').firstMatch(raw);
        if (mt != null) {
          mood = mt.group(1)!;
          raw = raw.substring(mt.end);
        }
        final am = RegExp(r'ACTION:\s*(\{.*\})', dotAll: true).firstMatch(raw);
        out = (am == null ? raw : raw.substring(0, am.start)).trim();
        if (am != null) {
          try {
            final extra = await act(jsonDecode(am.group(1)!) as Map<String, dynamic>);
            out = extra ?? (out.isEmpty ? choose(['Done.', 'On it.']) : out);
          } catch (_) {
            out = 'That did not work. Check the permission in Setup.';
          }
        }
      }
      if (out.isNotEmpty) await speakLine(out, mood);
    } finally {
      busy = false;
      state = 'idle';
      notifyListeners();
    }
  }

  Future<void> run(Map<String, dynamic> a, String ok) async {
    String r;
    try {
      r = await act(a) ?? ok;
    } catch (_) {
      r = 'That did not work. Check the permission in Setup.';
    }
    await speakLine(r, 'calm');
  }

  Future<void> brief() async {
    final n = DateTime.now();
    final p = plans[dayPlan(n)];
    final bat = await battery().catchError((_) => -1);
    final greet = n.hour < 12 ? 'Good morning' : n.hour < 17 ? 'Good afternoon' : 'Good evening';
    final plan = p == null
        ? 'It is a rest day, so a walk will do.'
        : 'Today is ${dayPlan(n)} day with ${p.length} exercises.';
    final bline = bat < 0 ? '' : ' Battery is at $bat percent.';
    await speakLine('$greet, $owner. $plan Your streak is $streak days.$bline', 'warm');
  }

  Future<void> quickWeather() async => speakLine(await weather(city), 'calm');

  Future<void> quickBattery() async {
    final b = await battery().catchError((_) => -1);
    await speakLine(b < 0 ? 'I could not read the battery.' : 'Battery is at $b percent.', 'calm');
  }

  Future<String> brain(List<Map<String, String>> h) async {
    final key = provider == 'gemini' ? gemKey : groqKey;
    if (key.isEmpty) {
      return provider == 'gemini'
          ? '[calm] Add your Google AI Studio key in Setup first.'
          : '[calm] Add your Groq key in Setup first.';
    }
    try {
      return provider == 'gemini' ? await askGemini(h) : await askGroq(h);
    } catch (_) {
      return '[calm] I could not reach the chat service. Check the connection and the key in Setup.';
    }
  }

  Future<String> askGroq(List<Map<String, String>> h) async {
    final r = await http.post(
      Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
      headers: {'Authorization': 'Bearer $groqKey', 'Content-Type': 'application/json'},
      body: jsonEncode({
        'model': groqChat,
        'reasoning_effort': 'low',
        'messages': [
          {'role': 'system', 'content': sys},
          ...h,
        ],
      }),
    );
    final j = jsonDecode(utf8.decode(r.bodyBytes));
    if (r.statusCode != 200) return '[calm] Groq said: ${j['error']?['message'] ?? r.statusCode}';
    return j['choices'][0]['message']['content'] as String;
  }

  Future<String> askGemini(List<Map<String, String>> h) async {
    final r = await http.post(
      Uri.parse('$gbase$geminiChat:generateContent'),
      headers: {'x-goog-api-key': gemKey, 'Content-Type': 'application/json'},
      body: jsonEncode({
        'systemInstruction': {
          'parts': [
            {'text': sys}
          ]
        },
        'contents': [
          for (final m in h)
            {
              'role': m['role'] == 'user' ? 'user' : 'model',
              'parts': [
                {'text': m['content']}
              ]
            }
        ],
      }),
    );
    final j = jsonDecode(utf8.decode(r.bodyBytes));
    if (r.statusCode != 200) return '[calm] Gemini said: ${j['error']?['message'] ?? r.statusCode}';
    return j['candidates'][0]['content']['parts'][0]['text'] as String;
  }

  Future<String> look(Uint8List b) async {
    if (gemKey.isEmpty) return 'Add your Google AI Studio key in Setup first.';
    try {
      final r = await http.post(
        Uri.parse('$gbase$geminiChat:generateContent'),
        headers: {'x-goog-api-key': gemKey, 'Content-Type': 'application/json'},
        body: jsonEncode({
          'contents': [
            {
              'parts': [
                {
                  'inlineData': {'mimeType': 'image/jpeg', 'data': base64Encode(b)}
                },
                {
                  'text': 'Identify the food in this photo. Estimate calories, protein, carbs and fat for the portion shown. Reply in short plain lines, then one line saying it is an estimate.'
                },
              ]
            }
          ],
        }),
      );
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      if (r.statusCode != 200) return 'Gemini said: ${j['error']?['message'] ?? r.statusCode}';
      return j['candidates'][0]['content']['parts'][0]['text'] as String;
    } catch (_) {
      return 'Could not analyse the photo. Check the connection and the key.';
    }
  }

  Future<bool> open(String u) async {
    try {
      return await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  Future<String?> phoneOf(String name) async {
    if (!await FlutterContacts.requestPermission(readonly: true)) return null;
    final all = await FlutterContacts.getContacts(withProperties: true);
    final n = name.toLowerCase().trim();
    for (final c in all) {
      if (c.displayName.toLowerCase().contains(n) && c.phones.isNotEmpty) {
        return c.phones.first.number;
      }
    }
    return null;
  }

  Future<int> battery() => Battery().batteryLevel;

  Future<Map<String, String>?> weatherData(String place) async {
    try {
      final geo = await http.get(Uri.parse(
          'https://geocoding-api.open-meteo.com/v1/search?count=1&name=${Uri.encodeQueryComponent(place)}'));
      final g = (jsonDecode(geo.body)['results'] as List)[0] as Map<String, dynamic>;
      final wx = await http.get(Uri.parse(
          'https://api.open-meteo.com/v1/forecast?latitude=${g['latitude']}&longitude=${g['longitude']}&current=temperature_2m,weather_code,wind_speed_10m'));
      final w = jsonDecode(wx.body)['current'] as Map<String, dynamic>;
      final k = (w['weather_code'] as num).toInt();
      final sky = k == 0
          ? 'clear'
          : k < 4
              ? 'partly cloudy'
              : k < 50
                  ? 'foggy'
                  : k < 70
                      ? 'rainy'
                      : k < 80
                          ? 'snowy'
                          : k < 95
                              ? 'showery'
                              : 'stormy';
      return {
        'name': '${g['name']}',
        'temp': '${(w['temperature_2m'] as num).round()}',
        'sky': sky,
        'wind': '${(w['wind_speed_10m'] as num).round()}',
      };
    } catch (_) {
      return null;
    }
  }

  Future<String> weather(String place) async {
    if (place.trim().isEmpty) return 'Tell me the city, or set your city in Setup.';
    final d = await weatherData(place);
    if (d == null) return 'I could not get the weather for $place.';
    return '${d['name']}: ${d['temp']} degrees, ${d['sky']}, wind ${d['wind']} kilometres an hour.';
  }

  Future<String?> act(Map<String, dynamic> a) async {
    final d = '${a['do']}';
    if (d == 'call' || d == 'sms') {
      final name = '${a['name']}';
      final n = await phoneOf(name);
      if (n == null) {
        return 'I could not find $name in your contacts. Check contacts access in Setup.';
      }
      final body = Uri.encodeQueryComponent('${a['text'] ?? ''}');
      await open(d == 'call' ? 'tel:$n' : 'sms:$n?body=$body');
      addLog(d == 'call' ? 'Dialer opened for $name' : 'Message opened for $name');
      return null;
    }
    if (d == 'alarm') {
      final h = ((a['hour'] ?? 7) as num).toInt();
      final m = ((a['min'] ?? 0) as num).toInt();
      await AndroidIntent(
        action: 'android.intent.action.SET_ALARM',
        arguments: {
          'android.intent.extra.alarm.HOUR': h,
          'android.intent.extra.alarm.MINUTES': m,
          'android.intent.extra.alarm.MESSAGE': '${a['label'] ?? 'Ultron'}',
          'android.intent.extra.alarm.SKIP_UI': true,
        },
      ).launch();
      addLog('Alarm set for ${hm(DateTime(2000, 1, 1, h, m))}');
      return null;
    }
    if (d == 'timer') {
      final s = ((a['seconds'] ?? 60) as num).toInt();
      await AndroidIntent(
        action: 'android.intent.action.SET_TIMER',
        arguments: {
          'android.intent.extra.alarm.LENGTH': s,
          'android.intent.extra.alarm.SKIP_UI': true,
        },
      ).launch();
      addLog('Timer for ${(s / 60).round()} min');
      return null;
    }
    if (d == 'open') {
      final k = '${a['app']}'.toLowerCase();
      const web = {
        'whatsapp': 'whatsapp://send',
        'youtube': 'vnd.youtube://',
        'instagram': 'instagram://app',
        'spotify': 'spotify:',
        'maps': 'geo:0,0?q=',
        'gmail': 'mailto:',
      };
      const sysApps = {
        'camera': 'android.media.action.IMAGE_CAPTURE',
        'settings': 'android.settings.SETTINGS',
        'wifi': 'android.settings.WIFI_SETTINGS',
        'bluetooth': 'android.settings.BLUETOOTH_SETTINGS',
      };
      if (sysApps.containsKey(k)) {
        await AndroidIntent(action: sysApps[k]!).launch();
      } else if (!(web.containsKey(k) && await open(web[k]!))) {
        return 'I could not open $k.';
      }
      addLog('Opened $k');
      return null;
    }
    if (d == 'search' || d == 'youtube' || d == 'navigate') {
      final q = Uri.encodeQueryComponent('${a['q'] ?? ''}');
      if (d == 'search') {
        await open('https://www.google.com/search?q=$q');
      } else if (d == 'youtube') {
        await open('https://www.youtube.com/results?search_query=$q');
      } else {
        if (!await open('google.navigation:q=$q')) await open('geo:0,0?q=$q');
      }
      addLog('$d: ${a['q'] ?? ''}');
      return null;
    }
    if (d == 'weather') {
      final c0 = '${a['city'] ?? ''}'.trim();
      return await weather(c0.isEmpty ? city : c0);
    }
    if (d == 'battery') {
      final b = await battery().catchError((_) => -1);
      return b < 0 ? 'I could not read the battery.' : 'Battery is at $b percent.';
    }
    if (d == 'time') return 'It is ${hm(DateTime.now())}.';
    if (d == 'music') {
      final c = '${a['cmd']}';
      if (c == 'next') {
        await next();
      } else if ((c == 'play') != playing) {
        await toggle();
      }
      addLog('Music: $c');
      return null;
    }
    if (d == 'note') {
      await addNote('${a['text'] ?? ''}');
      return null;
    }
    if (d == 'remember') {
      await addFact('${a['text'] ?? ''}');
      return null;
    }
    return null;
  }
}

final core = Core();
