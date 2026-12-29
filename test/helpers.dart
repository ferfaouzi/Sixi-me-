import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petit_animateur/app.dart';
import 'package:petit_animateur/core/lang.dart';
import 'package:petit_animateur/core/platform.dart';
import 'package:petit_animateur/core/providers.dart';
import 'package:petit_animateur/data/repository.dart';
import 'package:petit_animateur/data/topic_parser.dart';
import 'package:petit_animateur/database/app_database.dart';
import 'package:petit_animateur/features/dashboard/home_page.dart';
import 'package:petit_animateur/features/voice/voice_service.dart';
import 'package:petit_animateur/models/models.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Les 155 fiches réelles, lues depuis les fichiers de l'application.
final library = [
  for (final c in topicCategories)
    if (c.id != 'X') ...parseTopics(File('assets/topics/${c.id}.txt').readAsStringSync(), c.id)
];

Future<Repository> openRepo([String path = inMemoryDatabasePath]) async {
  sqfliteFfiInit();
  final repo = Repository(await openAppDatabase(databaseFactoryFfiNoIsolate, path));
  await repo.syncLibrary(library, 'test');
  return repo;
}

/// Horloge que le test avance lui-même.
class FakeClock {
  DateTime now = DateTime(2027, 1, 11, 9);
  DateTime call() => now;
  void add(Duration d) => now = now.add(d);
}

class FakeFiles implements FileGateway {
  final Directory dir;
  Picked? next;
  Object? error;
  final saved = <String, Uint8List>{};
  FakeFiles(this.dir);
  @override
  Future<Picked?> pick(List<String> ext) async => error == null ? next : throw error!;
  @override
  Future<bool> save(String name, Uint8List bytes, String mime) async {
    saved[name] = bytes;
    return true;
  }

  @override
  Future<void> share(String name, Uint8List bytes, String mime) async => saved[name] = bytes;
  @override
  Future<Directory> privateDir(String sub) async => Directory('${dir.path}/$sub')..createSync(recursive: true);
}

class FakeVoice implements VoiceEngine {
  bool arabic = true;
  MicStatus mic = MicStatus.ok;
  String? say, error;
  final spoken = <String>[];
  bool? onDevice;
  @override
  Future<bool> arabicVoice() async => arabic;
  @override
  Future<void> speak(String text, {bool slow = false}) async => spoken.add(text);
  @override
  Future<void> stopSpeaking() async {}
  @override
  Future<MicStatus> prepareMic() async => mic;
  @override
  Future<void> listen(
      {required bool onDevice,
      required void Function(String, bool) onText,
      required void Function(String) onError}) async {
    this.onDevice = onDevice;
    if (error != null) return onError(error!);
    if (say != null) onText(say!, true);
  }

  @override
  Future<void> stopListening() async {}
}

class Env {
  final Repository repo;
  final FakeClock clock = FakeClock();
  final FakeFiles files;
  final FakeVoice voice = FakeVoice();
  Env(this.repo, this.files);
}

Future<void> loadFonts() async {
  for (final (family, files) in [
    ('Tajawal', ['Tajawal-Regular', 'Tajawal-Medium', 'Tajawal-Bold', 'Tajawal-ExtraBold']),
    ('Lalezar', ['Lalezar-Regular'])
  ]) {
    final l = FontLoader(family);
    for (final f in files) {
      l.addFont(Future.value(ByteData.sublistView(File('assets/fonts/$f.ttf').readAsBytesSync())));
    }
    await l.load();
  }
  final icons = File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final l = FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
    await l.load();
  }
}

/// Monte l'application entière sur une vraie base SQLite en mémoire.
Future<Env> pumpApp(WidgetTester tester,
    {Size size = const Size(412, 915),
    Widget home = const HomePage(),
    AppSettings settings = const AppSettings(),
    Repository? repo,
    Future<void> Function(Repository)? seed}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  Lang.fr = settings.french;
  addTearDown(() => Lang.fr = false);
  final r = repo ?? (await tester.runAsync(openRepo))!;
  if (seed != null) await tester.runAsync(() => seed(r));
  final dir = Directory.systemTemp.createTempSync('pa_test');
  addTearDown(() => dir.deleteSync(recursive: true));
  final env = Env(r, FakeFiles(dir));
  await tester.pumpWidget(ProviderScope(
    key: UniqueKey(),
    retry: (_, _) => null,
    overrides: [
      repoProvider.overrideWithValue(r),
      settingsProvider.overrideWith(() => SettingsCtl(settings)),
      filesProvider.overrideWithValue(env.files),
      voiceProvider.overrideWithValue(env.voice),
      clockProvider.overrideWithValue(env.clock.call),
    ],
    child: RepaintBoundary(key: const ValueKey('shot'), child: PetitAnimateurApp(home: home)),
  ));
  await settle(tester);
  return env;
}

/// Laisse finir base de données, images et animations (les minuteries périodiques interdisent pumpAndSettle).
Future<void> settle(WidgetTester tester, [int n = 6]) async {
  for (var i = 0; i < n; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 12)));
    await tester.pump(const Duration(milliseconds: 120));
  }
}

Future<void> tap(WidgetTester tester, Finder f) async {
  if (f.evaluate().isEmpty) {
    await tester.scrollUntilVisible(f, 250, scrollable: find.byType(Scrollable).first);
  }
  await tester.ensureVisible(f.first);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(f.first);
  await settle(tester);
}

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(PetitAnimateurApp)));

/// Enregistre une capture si SHOTS=dossier est défini.
Future<void> shot(WidgetTester tester, String name) async {
  final out = Platform.environment['SHOTS'];
  if (out == null) return;
  await tester.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e, onError: (_, _) {});
    }
  });
  await settle(tester, 3);
  await tester.runAsync(() async {
    final b = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
    final img = await b.toImage();
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$out/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(data!.buffer.asUint8List());
  });
}

Future<Database> openVersion1(String path) => openAppDatabase(databaseFactoryFfiNoIsolate, path, version: 1);
