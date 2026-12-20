import 'package:flutter/material.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:permission_handler/permission_handler.dart';

import 'core.dart';
import 'hud.dart';

class SetupPage extends StatefulWidget {
  const SetupPage({super.key});

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  final groq = TextEditingController();
  final gem = TextEditingController();
  final pico = TextEditingController();
  final tm = TextEditingController();
  final cy = TextEditingController();
  late Future<bool> offReady = core.offlineModelReady();

  @override
  void initState() {
    super.initState();
    groq.text = core.groqKey;
    gem.text = core.gemKey;
    pico.text = core.picoKey;
    tm.text = core.ttsModel;
    cy.text = core.city;
  }

  @override
  void dispose() {
    for (final c in [groq, gem, pico, tm, cy]) {
      c.dispose();
    }
    super.dispose();
  }

  void snack(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  }

  Future<void> save() async {
    final oldPico = core.picoKey;
    final newPico = pico.text.trim();
    await core.put('groq', groq.text.trim());
    await core.put('gem', gem.text.trim());
    await core.put('pico', newPico);
    final m = tm.text.trim();
    await core.put('ttsModel', m.isEmpty ? defaultTts : m);
    await core.put('city', cy.text.trim());
    if (oldPico != newPico) await core.resetWake();
    snack('Saved');
  }

  Future<void> downloadModel() async {
    await core.downloadOffline();
    if (!mounted) return;
    setState(() => offReady = core.offlineModelReady());
  }

  Future<void> micCheck() async {
    final st = await Permission.microphone.request();
    snack(st.isGranted ? 'Microphone allowed' : 'Microphone blocked. Allow it in phone settings.');
  }

  Future<void> contactsCheck() async {
    final ok = await FlutterContacts.requestPermission(readonly: true);
    snack(ok ? 'Contacts allowed' : 'Contacts blocked. Allow them in phone settings.');
  }

  Widget section(String title, List<Widget> kids) => Padding(
        padding: const EdgeInsets.only(bottom: 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          hudLabel(title),
          const SizedBox(height: 8),
          Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: kids)),
        ]),
      );

  @override
  Widget build(BuildContext context) => SubPage(
        title: 'Setup',
        child: ListenableBuilder(
          listenable: core,
          builder: (_, __) => ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              section('Hey Ultron', [
                hudText(
                  'Hey Ultron listens on the phone. Without a Picovoice key it uses the offline speech model, so download that first.',
                  size: 13,
                  c: muted,
                ),
                const SizedBox(height: 12),
                TextField(controller: pico, obscureText: true, decoration: deco('Picovoice access key')),
                const SizedBox(height: 10),
                hudText(
                  core.wakeReady
                      ? 'Ready. Turn on the switch on the Ultron tab.'
                      : (core.wakeError.isNotEmpty ? core.wakeError : 'Not started yet.'),
                  size: 13,
                  c: core.wakeError.isNotEmpty ? warn : muted,
                ),
                const SizedBox(height: 10),
                hudText(
                  'Optional. Get a key at console.picovoice.ai for a more accurate wake word, then add assets/hey_ultron.ppn to the repo.',
                  size: 12,
                  c: muted,
                ),
              ]),
              section('Offline speech', [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: hudText('Use offline speech'),
                  subtitle: hudText(
                    'Vosk listens on the phone, with no internet and no system beep.',
                    size: 12,
                    c: muted,
                  ),
                  value: core.offlineOn,
                  onChanged: (v) => core.put('offline', v),
                ),
                FutureBuilder<bool>(
                  future: offReady,
                  builder: (_, s) => hudText(
                    s.data == true
                        ? 'English model installed.'
                        : 'English model not installed yet, about 40 MB.',
                    size: 13,
                    c: muted,
                  ),
                ),
                if (core.offlineStatus.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  hudText(core.offlineStatus, size: 12, c: muted),
                ],
                const SizedBox(height: 10),
                OutlinedButton(onPressed: downloadModel, child: const Text('Download offline model')),
              ]),
              section('Chat brain', [
                DropdownButtonFormField<String>(
                  value: core.provider,
                  dropdownColor: panel,
                  decoration: deco('Chat brain'),
                  items: const [
                    DropdownMenuItem(value: 'groq', child: Text('Groq')),
                    DropdownMenuItem(value: 'gemini', child: Text('Google Gemini')),
                  ],
                  onChanged: (v) => core.put('provider', v ?? 'groq'),
                ),
                const SizedBox(height: 12),
                TextField(controller: groq, obscureText: true, decoration: deco('Groq API key')),
                const SizedBox(height: 12),
                TextField(controller: gem, obscureText: true, decoration: deco('Google AI Studio key')),
              ]),
              section('Voice', [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: hudText('Natural voice'),
                  subtitle: hudText('Groq or Gemini voices. Off uses the phone voice.', size: 12, c: muted),
                  value: core.natural,
                  onChanged: (v) => core.put('natural', v),
                ),
                DropdownButtonFormField<String>(
                  value: core.voice,
                  dropdownColor: panel,
                  decoration: deco('Ultron voice'),
                  items: const [
                    DropdownMenuItem(value: 'daniel', child: Text('Daniel, Groq')),
                    DropdownMenuItem(value: 'troy', child: Text('Troy, Groq')),
                    DropdownMenuItem(value: 'austin', child: Text('Austin, Groq')),
                    DropdownMenuItem(value: 'diana', child: Text('Diana, Groq')),
                    DropdownMenuItem(value: 'hannah', child: Text('Hannah, Groq')),
                    DropdownMenuItem(value: 'autumn', child: Text('Autumn, Groq')),
                    DropdownMenuItem(value: 'Charon', child: Text('Charon, Gemini, deep')),
                    DropdownMenuItem(value: 'Orus', child: Text('Orus, Gemini, firm')),
                    DropdownMenuItem(value: 'Fenrir', child: Text('Fenrir, Gemini, excitable')),
                    DropdownMenuItem(value: 'Puck', child: Text('Puck, Gemini, upbeat')),
                  ],
                  onChanged: (v) => core.put('voice', v ?? 'daniel'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: core.lang,
                  dropdownColor: panel,
                  decoration: deco('Language'),
                  items: const [
                    DropdownMenuItem(value: 'en-IN', child: Text('English')),
                    DropdownMenuItem(value: 'hi-IN', child: Text('Hindi')),
                    DropdownMenuItem(value: 'gu-IN', child: Text('Gujarati')),
                  ],
                  onChanged: (v) => core.put('lang', v ?? 'en-IN'),
                ),
                const SizedBox(height: 12),
                TextField(controller: tm, decoration: deco('Gemini voice model')),
                const SizedBox(height: 6),
                hudText(
                  'If Gemini voices fail, check this model name in Google AI Studio and paste the current one here.',
                  size: 12,
                  c: muted,
                ),
                if (core.groqErr.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  hudText('Last Groq voice note: ${core.groqErr}', size: 12, c: muted),
                ],
                if (core.voiceError.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  hudText(core.voiceError, size: 12, c: warn),
                ],
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => core.speakLine('Hello Vandan. All systems are online.', 'warm'),
                  child: const Text('Test voice'),
                ),
              ]),
              section('Home', [
                TextField(controller: cy, decoration: deco('Your city, for weather')),
              ]),
              section('Phone access', [
                hudText('Ultron asks only for what it needs. Allow each one here.', size: 13, c: muted),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  OutlinedButton(onPressed: micCheck, child: const Text('Microphone')),
                  OutlinedButton(onPressed: contactsCheck, child: const Text('Contacts')),
                  OutlinedButton(onPressed: openAppSettings, child: const Text('App settings')),
                ]),
                const SizedBox(height: 10),
                hudText(
                  'For Hey Ultron to keep working in the background, set Ultron to Unrestricted battery use in App settings.',
                  size: 12,
                  c: muted,
                ),
              ]),
              FilledButton(onPressed: save, child: const Text('Save')),
            ],
          ),
        ),
      );
}
