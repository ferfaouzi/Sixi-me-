import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petit_animateur/core/platform.dart';
import 'package:petit_animateur/core/providers.dart';
import 'package:petit_animateur/data/tabular.dart';
import 'package:petit_animateur/features/classes/classes_page.dart';
import 'package:petit_animateur/features/classes/demo_class.dart';
import 'package:petit_animateur/features/dashboard/home_page.dart';
import 'package:petit_animateur/features/display/board_page.dart';
import 'package:petit_animateur/features/evaluation/evaluation_page.dart';
import 'package:petit_animateur/features/lesson/prepare_page.dart';
import 'package:petit_animateur/features/lesson/session_controller.dart';
import 'package:petit_animateur/features/lesson/session_page.dart';
import 'package:petit_animateur/features/settings/settings_page.dart';
import 'package:petit_animateur/features/timer/session_engine.dart';
import 'package:petit_animateur/features/training/training_page.dart';
import 'package:petit_animateur/features/voice/voice_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'helpers.dart';

/// Les 18 scénarios du cahier des charges (§ 23), joués dans l'application réelle.
void main() {
  setUpAll(loadFonts);
  const pin = AppSettings(pinSet: true);

  SessionCtl ctl(WidgetTester t) => containerOf(t).read(sessionProvider.notifier);
  LiveSession? live(WidgetTester t) => containerOf(t).read(sessionProvider);

  /// Laisse passer [s] secondes de vraie séance, par sauts de [by].
  Future<void> pass(WidgetTester t, Env e, int s, {int by = 5}) async {
    for (var i = 0; i < s; i += by) {
      e.clock.add(Duration(seconds: by));
      await t.pump(const Duration(milliseconds: 500));
    }
    await settle(t, 2);
  }

  Future<T> db<T>(WidgetTester t, Future<T> Function() f) async => (await t.runAsync(f)) as T;

  Future<Env> lesson(WidgetTester t, {Size size = const Size(900, 1400), Widget home = const SizedBox(), Widget page = const SessionPage()}) async {
    final e = await pumpApp(t, size: size, settings: pin, home: home, seed: createDemoClass);
    final s = await db(t, () => e.repo.students(1));
    // Lancé hors de runAsync pour que la minuterie suive l'horloge du test.
    ctl(t).begin(topic: library[0], classId: 1, animator: s[0]).ignore();
    await settle(t);
    t.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => page));
    await settle(t);
    return e;
  }

  Future<void> talk(WidgetTester t, String name, String card) async {
    await tap(t, find.widgetWithText(ActionChip, name));
    await tap(t, find.text(card));
  }

  testWidgets('1. Séance complète de 15 minutes, de l’accueil à l’évaluation', (t) async {
    final e = await pumpApp(t, size: const Size(900, 1400), seed: createDemoClass);
    await tap(t, find.text('فضاء المعلّم(ة)'));
    await t.enterText(find.byType(TextField).at(0), '2468');
    await t.enterText(find.byType(TextField).at(1), '2468');
    await tap(t, find.text('دخول'));
    await tap(t, find.text('كتبته'));
    await tap(t, find.text('ابدئي حصّة الآن'));
    await tap(t, find.text('ابدئي الحصّة الآن'));
    expect(find.byType(SessionPage), findsOneWidget);
    await tap(t, find.text('ابدأ'));
    const seconds = [60, 120, 60, 360, 180, 120];
    for (var i = 0; i < 6; i++) {
      expect(live(t)!.engine.index, i);
      expect(find.text(lessonSteps[i].ar), findsWidgets);
      if (i == 3) await talk(t, live(t)!.participants[2].name, 'أقدّم مثالًا');
      await pass(t, e, seconds[i]);
      expect(live(t)!.engine.stepRemaining, 0);
      await tap(t, find.byIcon(Icons.skip_next_rounded));
    }
    expect(live(t)!.engine.state, RunState.finished);
    expect(live(t)!.engine.totalSpent, 900);
    await tap(t, find.text('إنهاء وتقييم'));
    expect(find.byType(EvaluationPage), findsOneWidget);
    await tap(t, find.widgetWithText(ListTile, 'المنشّط'));
    expect(find.byType(GradePage), findsOneWidget);
    await tap(t, find.text('حفظ التقييم'));
    final log = await db(t, () => e.repo.sessionLog());
    expect((log.single['status'], log.single['spent'], log.single['speakers']), ('done', 900, 1));
    expect(await db(t, () => e.repo.evaluations(classId: 1)), hasLength(1));
  });

  testWidgets('2. Élève absent : tour reporté, puis prioritaire à son retour', (t) async {
    final e = await pumpApp(t, size: const Size(900, 1400), settings: pin, home: const ClassPage(1), seed: createDemoClass);
    final all = await db(t, () => e.repo.students(1));
    String next() => t.widget<Text>(find.byWidgetPredicate((w) => w is Text && w.style?.fontFamily == 'Lalezar' && w.style?.fontSize == 30)).data!;
    final first = next();
    await tap(t, find.text('غائب: تأجيل الدور'));
    expect(next(), isNot(first));
    final s = all.firstWhere((x) => x.name == first);
    expect(await db(t, () => e.repo.absentOn(1, '2027-01-11')), {s.id});
    // Le lendemain, il est de retour.
    e.clock.add(const Duration(days: 1));
    await t.pumpWidget(const SizedBox());
    final e2 = await pumpApp(t, size: const Size(900, 1400), settings: pin, repo: e.repo, home: const SizedBox());
    e2.clock.add(const Duration(days: 1));
    t.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => const ClassPage(1)));
    await settle(t);
    expect(next(), first);
  });

  testWidgets('3. Élève timide : proposé sans obligation, peut répondre par une carte', (t) async {
    await lesson(t);
    ctl(t).goTo(3);
    await settle(t);
    expect(find.textContaining('لم يتكلّموا بعد'), findsOneWidget);
    expect(find.textContaining('أن يجيب بكلمة أو ببطاقة'), findsOneWidget);
  });

  testWidgets('4. Élève qui finit trop vite : question bonus et retour au débat', (t) async {
    final e = await lesson(t);
    await tap(t, find.text('ابدأ'));
    await pass(t, e, 60);
    ctl(t).goTo(5);
    await settle(t);
    expect(find.textContaining('سؤال إضافي'), findsOneWidget);
    await tap(t, find.text('عودة للحوار'));
    expect(live(t)!.engine.index, 3);
  });

  testWidgets('5. Avis différents : cartes accord et désaccord enregistrées', (t) async {
    final e = await lesson(t);
    final p = live(t)!.participants;
    await talk(t, p[0].name, 'أوافق وأعلّل');
    await talk(t, p[1].name, 'أختلف باحترام');
    final r = await db(t, () => e.repo.interventions(live(t)!.id!));
    expect(r.map((x) => x['card']).toSet(), hasLength(2));
    await tap(t, find.byIcon(Icons.undo_rounded));
    expect(await db(t, () => e.repo.interventions(live(t)!.id!)), hasLength(1));
  });

  testWidgets('6. Élève qui monopolise : signalé à l’enseignante avec une phrase polie', (t) async {
    await lesson(t);
    final p = live(t)!.participants;
    for (var i = 0; i < 5; i++) {
      await t.runAsync(() => ctl(t).addTalk(p[3].id, 'idea'));
    }
    await settle(t);
    expect(find.textContaining('${p[3].name} تدخّل كثيرًا'), findsOneWidget);
  });

  testWidgets('7. Interruption : pause, le temps ne court plus', (t) async {
    final e = await lesson(t);
    await tap(t, find.text('ابدأ'));
    await pass(t, e, 30);
    await tap(t, find.text('إيقاف مؤقّت'));
    e.clock.add(const Duration(minutes: 20));
    await settle(t);
    expect(live(t)!.engine.stepSpent, 30);
    await tap(t, find.text('واصل'));
    await pass(t, e, 10);
    expect(live(t)!.engine.stepSpent, 40);
  });

  testWidgets('8. Rotation de l’écran : même séance, aucun débordement', (t) async {
    final e = await lesson(t, size: const Size(412, 915));
    await tap(t, find.text('ابدأ'));
    await pass(t, e, 25);
    for (final s in const [Size(915, 412), Size(412, 915), Size(1280, 800)]) {
      t.view.physicalSize = s;
      await settle(t);
      expect(t.takeException(), isNull);
      expect(live(t)!.engine.stepSpent, 25);
      expect(find.byType(SessionPage), findsOneWidget);
    }
  });

  test('9. Sans Internet : aucun code réseau, permission Internet retirée', () {
    final code = Directory('lib').listSync(recursive: true).whereType<File>().map((f) => f.readAsStringSync()).join();
    for (final w in ['HttpClient', 'package:http', 'Image.network', 'NetworkImage', 'WebSocket', 'Socket.connect']) {
      expect(code.contains(w), isFalse, reason: w);
    }
    final m = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(RegExp(r'android\.permission\.INTERNET"\s+tools:node="remove"').hasMatch(m), isTrue);
  });

  testWidgets('10. Télévision : souris, télécommande et retour', (t) async {
    final e = await lesson(t, size: const Size(1920, 1080), page: const BoardPage(BoardMode.tv, guarded: true));
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(960, 500));
    await mouse.down(const Offset(960, 500));
    await mouse.up();
    await settle(t);
    await mouse.moveTo(t.getCenter(find.text('ابدأ')));
    await mouse.down(t.getCenter(find.text('ابدأ')));
    await mouse.up();
    await settle(t);
    expect(live(t)!.engine.state, RunState.running);
    await t.sendKeyEvent(LogicalKeyboardKey.mediaPlayPause);
    expect(live(t)!.engine.state, RunState.paused);
    await t.sendKeyEvent(LogicalKeyboardKey.pageDown);
    expect(live(t)!.engine.index, 1);
    await t.sendKeyEvent(LogicalKeyboardKey.pageUp);
    expect(live(t)!.engine.index, 0);
    await mouse.removePointer();
    // Bouton central de la télécommande sur l'accueil : le premier bouton est sélectionné.
    await t.pumpWidget(const SizedBox());
    await pumpApp(t, size: const Size(960, 540), repo: e.repo, settings: const AppSettings(pinSet: true, layout: 'tablet'));
    await t.runAsync(() => ctl(t).abort());
    await settle(t);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.select);
    await settle(t);
    expect(find.text('كيف تريد أن تشارك الآن؟'), findsOneWidget);
  });

  testWidgets('11. Application fermée puis rouverte : séance retrouvée en pause', (t) async {
    final e = await lesson(t);
    await tap(t, find.text('ابدأ'));
    await pass(t, e, 60);
    await tap(t, find.byIcon(Icons.skip_next_rounded));
    await talk(t, live(t)!.participants[0].name, 'أعبّر عن رأيي');
    await pass(t, e, 20);
    await t.pumpWidget(const SizedBox()); // l'application est tuée
    await pumpApp(t, settings: pin, repo: e.repo, size: const Size(900, 1400));
    expect(find.textContaining('حصّة جارية'), findsOneWidget);
    final s = live(t)!;
    expect((s.engine.index, s.engine.state, s.talks.length), (1, RunState.paused, 1));
    expect(s.engine.totalSpent, greaterThanOrEqualTo(75)); // enregistré toutes les 5 s environ
  });

  testWidgets('12. Sauvegarde puis restauration depuis les réglages', (t) async {
    final e = await pumpApp(t, size: const Size(900, 2600), settings: pin, home: const SettingsPage(), seed: createDemoClass);
    await tap(t, find.text('نسخة احتياطية'));
    final file = e.files.saved.entries.single;
    await db(t, () => e.repo.deleteClass(1));
    e.files.next = Picked(file.key, file.value);
    await tap(t, find.text('استرجاع'));
    await tap(t, find.text('ملفّ من الجهاز…'));
    await tap(t, find.text('تأكيد'));
    expect(find.text('تمّ الاسترجاع'), findsOneWidget);
    expect(await db(t, () => e.repo.students(1)), hasLength(35));
    // Fichier abîmé : refusé, données intactes.
    e.files.next = Picked('x.json', Uint8List.fromList(utf8.encode('{}')));
    await tap(t, find.text('استرجاع'));
    await tap(t, find.text('ملفّ من الجهاز…'));
    await tap(t, find.text('تأكيد'));
    expect(find.textContaining('لم يتغيّر شيء'), findsOneWidget);
    expect(await db(t, () => e.repo.students(1)), hasLength(35));
  });

  testWidgets('13. Classe de 35 : 34 participants affichés, séance en cours', (t) async {
    await lesson(t);
    expect(live(t)!.participants, hasLength(34));
    expect(find.byType(ActionChip), findsNWidgets(34));
  });

  testWidgets('14. Export PDF du rapport de classe', (t) async {
    final e = await pumpApp(t, size: const Size(900, 1400), settings: pin, home: const ClassPage(1), seed: createDemoClass);
    await tap(t, find.byIcon(Icons.ios_share_rounded));
    await tap(t, find.text('تقرير PDF'));
    for (var i = 0; i < 40 && e.files.saved.isEmpty; i++) {
      await settle(t, 2);
      for (final x in ['حفظ في الجهاز']) {
        if (find.text(x).evaluate().isNotEmpty) await tap(t, find.text(x));
      }
    }
    expect(ascii.decode(e.files.saved.values.single.sublist(0, 5)), '%PDF-');
  });

  testWidgets('15. Import CSV et Excel, fichier illisible refusé', (t) async {
    final e = await pumpApp(t, size: const Size(900, 1400), settings: pin, home: const ClassPage(1), seed: (r) => r.addClass('6 أ', '2026-2027'));
    Future<void> import(String n, List<int> b) async {
      e.files.next = Picked(n, Uint8List.fromList(b));
      await tap(t, find.text('استيراد Excel/CSV'));
      if (find.text('تأكيد').evaluate().isNotEmpty) await tap(t, find.text('تأكيد'));
    }

    await import('a.csv', utf8.encode('الاسم;القسم\nريم;6\nأنس;6\n'));
    expect(find.text('ريم'), findsWidgets);
    await import('b.xlsx', toXlsx({'s': [['الاسم'], ['ليلى'], ['ريم']]}));
    expect(find.textContaining('وتُجوهل 1'), findsOneWidget);
    await import('c.xlsx', [1, 2, 3]);
    expect(find.textContaining('ملفّ غير صالح'), findsOneWidget);
    expect(await db(t, () => e.repo.students(1)), hasLength(3));
  });

  Future<Env> training(WidgetTester t) => pumpApp(t, size: const Size(900, 1400), home: const Scaffold(body: SpeakTrainer(keywords: ['التعاون'])));

  testWidgets('16. Micro refusé : message clair, entraînement possible quand même', (t) async {
    final e = await training(t);
    for (final m in [MicStatus.denied, MicStatus.blocked, MicStatus.noEngine, MicStatus.noArabic]) {
      e.voice.mic = m;
      await tap(t, find.text('تكلّم'));
      expect(find.text(micMessage(m)), findsOneWidget);
    }
    await tap(t, find.text('تكلّمت'));
    expect(find.textContaining('رائع!'), findsOneWidget);
  });

  testWidgets('17. Appareil lent : images bloquées 4 s, durée totale toujours exacte', (t) async {
    final e = await lesson(t, size: const Size(360, 640));
    ctl(t).setAuto(true);
    ctl(t).toggle();
    await pass(t, e, 904, by: 4);
    expect(live(t)!.engine.state, RunState.finished);
    expect(live(t)!.engine.totalSpent, 900);
  });

  testWidgets('18. Erreur de reconnaissance vocale : jamais bloquant ni blessant', (t) async {
    final e = await training(t);
    for (final code in ['error_network', 'error_language_not_supported', 'error_no_match', 'autre']) {
      e.voice.error = code;
      await tap(t, find.text('تكلّم'));
      expect(find.text(sttErrorMessage(code, true)), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    }
    e.voice
      ..error = null
      ..say = 'أحبّ التعاون مع أصدقائي في القسم';
    await tap(t, find.text('تكلّم'));
    expect(e.voice.onDevice, isTrue);
    expect(find.textContaining('أحسنت استعمال كلمة «التعاون»'), findsOneWidget);
  });

  testWidgets('« Prépare-moi la séance de demain » : proposition complète, modifiable, enregistrée', (t) async {
    final e = await pumpApp(t, size: const Size(900, 1400), settings: pin, home: const TeacherHome(), seed: createDemoClass);
    await tap(t, find.text('حضّرلي حصة الغد'));
    expect(find.byType(PreparePage), findsOneWidget);
    await tap(t, find.text('حفظ التحضير'));
    final p = (await db(t, () => e.repo.plans())).single;
    expect(p['day'], '2027-01-12');
    expect(p['animator'], isNotNull);
    expect(jsonDecode(p['script'] as String), isNotEmpty);
  });

  testWidgets('PIN : mauvais code refusé, code de secours accepté', (t) async {
    final r = await db(t, openRepo);
    final code = await db(t, () => PinService(r).setPin('1357'));
    await pumpApp(t, settings: pin, repo: r, size: const Size(900, 1400));
    await tap(t, find.text('فضاء المعلّم(ة)'));
    await t.enterText(find.byType(TextField), '1111');
    await tap(t, find.text('دخول'));
    expect(find.text('رمز غير صحيح'), findsOneWidget);
    await tap(t, find.text('نسيت الرقم السرّي'));
    await t.enterText(find.byType(TextField), code);
    await tap(t, find.text('دخول'));
    expect(find.text('إعادة الرقم'), findsOneWidget);
  });

  test('Mise à jour de la base v1 vers v2 sans perte', () async {
    sqfliteFfiInit();
    final dir = Directory.systemTemp.createTempSync('pa_v1');
    addTearDown(() => dir.deleteSync(recursive: true));
    final old = await openVersion1('${dir.path}/a.db');
    await old.insert('classes', {'name': 'ق'});
    await old.insert('students', {'class_id': 1, 'name': 'ريم'});
    await old.close();
    final r = await openRepo('${dir.path}/a.db');
    expect((await r.students(1)).single.name, 'ريم');
    await r.db.close();
  });
}
