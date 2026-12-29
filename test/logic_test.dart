import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:petit_animateur/core/providers.dart';
import 'package:petit_animateur/data/repository.dart';
import 'package:petit_animateur/data/tabular.dart';
import 'package:petit_animateur/data/topic_parser.dart';
import 'package:petit_animateur/features/classes/demo_class.dart';
import 'package:petit_animateur/features/lesson/prepare_page.dart';
import 'package:petit_animateur/features/lesson/turns.dart';
import 'package:petit_animateur/features/timer/session_engine.dart';
import 'package:petit_animateur/features/voice/voice_service.dart';
import 'package:petit_animateur/models/models.dart';
import 'helpers.dart';

void main() {
  group('Bibliothèque', () {
    test('155 sujets, numérotés de 1 à 155, tous complets', () {
      expect(library.map((t) => t.id).toList(), List.generate(155, (i) => i + 1));
      for (final t in library) {
        expect(missingFields(t), isEmpty, reason: 'sujet ${t.id}');
        for (final a in t.acts) {
          expect(speechActs.keys, contains(a), reason: 'sujet ${t.id}');
        }
      }
    });

    test('aucun titre ni long texte répété entre deux fiches', () {
      expect(library.map((t) => t.title).toSet().length, 155);
      final seen = <String, int>{};
      for (final t in library) {
        for (final f in topicFields) {
          for (final v in f.list ? t.l(f.key) : [t.s(f.key)]) {
            if (v.length < 30 || f.key == 'words') continue; // une définition peut servir deux fois
            expect(seen.containsKey(v), isFalse, reason: '${t.id} répète ${seen[v]} : $v');
            seen[v] = t.id;
          }
        }
      }
    });

    test('chaque illustration citée existe', () {
      for (final t in library) {
        expect(t.images, hasLength(3), reason: 'sujet ${t.id}');
        for (final i in t.images) {
          expect(File('assets/images/art/$i.png').existsSync(), isTrue, reason: 'sujet ${t.id} : $i');
        }
      }
    });
  });

  group('Chronomètre', () {
    late FakeClock c;
    late SessionEngine e;
    setUp(() {
      c = FakeClock();
      e = SessionEngine(clock: c.call);
    });

    test('15 minutes : 1, 2, 1, 6, 3, 2', () {
      expect(e.planned, [60, 120, 60, 360, 180, 120]);
      expect(e.totalPlanned, 900);
    });

    test("sans autorisation, il ne change jamais d'étape seul", () {
      e.start();
      final events = <EngineEvent>[];
      for (var i = 0; i < 300; i++) {
        c.add(const Duration(seconds: 1));
        events.add(e.tick());
      }
      expect(e.index, 0);
      expect(e.stepRemaining, -240);
      expect(events.where((x) => x == EngineEvent.warning), hasLength(1));
      expect(events.where((x) => x == EngineEvent.stepOver), hasLength(1));
    });

    test('en mode automatique, exactement 900 s même sur un appareil lent', () {
      e.autoAdvance = true;
      e.start();
      final r = Random(4);
      var elapsed = 0;
      while (e.state != RunState.finished) {
        final step = 200 + r.nextInt(7000); // image bloquée jusqu'à 7 s
        elapsed += step;
        c.add(Duration(milliseconds: step));
        e.tick();
        expect(elapsed, lessThan(920000));
      }
      expect(e.totalSpent, 900);
      expect(e.spentMs, [60000, 120000, 60000, 360000, 180000, 120000]);
    });

    test('la pause arrête le temps', () {
      e.start();
      c.add(const Duration(seconds: 20));
      e.pause();
      c.add(const Duration(minutes: 9));
      e.resume();
      c.add(const Duration(seconds: 5));
      e.tick();
      expect(e.stepSpent, 25);
    });

    test('horloge système reculée : pas de temps négatif', () {
      e.start();
      c.add(const Duration(seconds: 10));
      e.tick();
      c.add(const Duration(hours: -1));
      e.tick();
      expect(e.stepSpent, 10);
    });

    test('suivant, précédent, saut, correction', () {
      e.start();
      e.next();
      expect(e.index, 1);
      e.adjust(30);
      expect(e.stepRemaining, 150);
      e.adjust(-600);
      expect(e.stepRemaining, 0);
      e.previous();
      expect(e.index, 0);
      expect(e.stepRemaining, greaterThanOrEqualTo(60));
      e.goTo(5);
      expect(e.next(), EngineEvent.finished);
      expect(e.totalRemaining, 0);
      e.previous();
      expect(e.state, RunState.paused);
    });

    test('sauvegardé puis relu : même étape, même temps, en pause', () {
      e.start();
      c.add(const Duration(seconds: 42));
      e.tick();
      e.next();
      final r = SessionEngine.fromJson(e.toJson(), clock: c.call);
      expect((r.index, r.spentMs[0], r.state), (1, 42000, RunState.paused));
    });
  });

  group('Tour équitable', () {
    Student st(int id, String n, {bool d = false}) => Student(id, 1, n, '', 1, d);
    test('reporté, puis moins de passages, puis plus ancien ; absents exclus', () {
      final all = [st(1, 'أ'), st(2, 'ب'), st(3, 'ت', d: true), st(4, 'ث'), st(5, 'ج')];
      final h = {
        1: TurnInfo(1, DateTime(2027, 1, 5)),
        2: TurnInfo(1, DateTime(2027, 1, 4)),
        3: TurnInfo(3, DateTime(2027, 1, 6)),
      };
      expect(fairOrder(all, h, {5}).map((s) => s.id), [3, 4, 2, 1]);
    });

    test('sur 70 séances, chacun des 35 élèves passe exactement deux fois', () {
      final all = [for (var i = 0; i < 35; i++) st(i, demoNames[i])];
      final h = <int, TurnInfo>{};
      final r = Random(1);
      for (var d = 0; d < 70; d++) {
        final s = fairDraw(all, h, {}, r)!;
        h[s.id] = TurnInfo((h[s.id]?.count ?? 0) + 1, DateTime(2027).add(Duration(days: d)));
      }
      expect(h.values.map((x) => x.count).toSet(), {2});
    });

    test('élève qui monopolise la parole', () {
      expect(dominantSpeaker({1: 5, 2: 1, 3: 1}), 1);
      expect(dominantSpeaker({1: 2, 2: 2, 3: 2}), isNull);
      expect(dominantSpeaker({}), isNull);
    });
  });

  group('Import et export de tableaux', () {
    test('CSV UTF-8, UTF-16 et Windows-1256 donnent les mêmes noms', () {
      const csv = 'رقم;الاسم واللقب\n1;سلمى بن علي\n2;"قيس; الصغير"\n';
      final expected = ['سلمى بن علي', 'قيس; الصغير'];
      final u16 = [0xFF, 0xFE, for (final c in csv.codeUnits) ...[c & 0xFF, c >> 8]];
      const w = {'ر': 0xD1, 'ق': 0xDE, 'م': 0xE3, 'ا': 0xC7, 'ل': 0xE1, 'س': 0xD3, 'و': 0xE6, 'ب': 0xC8, 'ى': 0xEC, 'ن': 0xE4, 'ع': 0xDA, 'ي': 0xED, 'ص': 0xD5, 'غ': 0xDB};
      final cp = [for (final c in csv.split('')) w[c] ?? c.codeUnitAt(0)];
      for (final b in [utf8.encode(csv), [0xEF, 0xBB, 0xBF, ...utf8.encode(csv)], u16, cp]) {
        expect(extractNames(readTable('a.csv', Uint8List.fromList(b))), expected);
      }
    });

    test('colonnes prénom et nom séparées, ou liste sans titre', () {
      expect(extractNames(parseCsv('الاسم,اللقب\nسلمى,بن علي')), ['سلمى بن علي']);
      expect(extractNames(parseCsv('1,ريم\n2,أنس')), ['ريم', 'أنس']);
      expect(extractNames(parseCsv('')), isEmpty);
    });

    test('Excel relu à l’identique, formules neutralisées dans le CSV', () {
      final x = toXlsx({'قائمة': [['الاسم', 'n'], ['ريم', 3], ['أنس', 4.5]]});
      expect(extractNames(readTable('a.xlsx', x)), ['ريم', 'أنس']);
      expect(utf8.decode(toCsv([['=1+1']])), contains("'=1+1"));
    });
  });

  group('Encouragements vocaux', () {
    test('toujours bienveillants, jamais de note', () {
      expect(encourage(''), contains('أعد المحاولة'));
      expect(encourage('نعم صحيح'), contains('بداية جيّدة'));
      expect(encourage('أحبّ التعاون لأنّه يساعد الجميع'), contains('مثال'));
      expect(encourage('أرى أن العمل معا أفضل لأن الوقت يمر مثلا في التنظيف'), contains('حجّة ومثال'));
      for (final m in MicStatus.values.skip(1)) {
        expect(micMessage(m), isNotEmpty);
      }
    });
  });

  test("« Séance de demain » : sujet non traité et adapté au niveau", () {
    final done = {for (final t in library.take(100)) t.id};
    for (var i = 0; i < 50; i++) {
      final t = suggestTopic(library, done, 2, Random(i))!;
      expect(done.contains(t.id), isFalse);
      expect(t.difficulty, 2);
    }
  });

  group('Données locales', () {
    late Repository repo;
    setUp(() async => repo = await openRepo());
    tearDown(() => repo.db.close());

    Future<(int, List<Student>)> seed() async {
      final c = await createDemoClass(repo);
      return (c, await repo.students(c));
    }

    test('classe de 35, doublons ignorés sans tenir compte des signes', () async {
      final (c, s) = await seed();
      expect(s, hasLength(35));
      final r = await repo.addStudents(c, ['ادم  التجريبى', 'جديد', '']);
      expect((r.added, r.duplicates), (1, 1));
    });

    test('sujets personnels illimités, sujets fournis protégés', () async {
      for (var i = 0; i < 60; i++) {
        await repo.saveCustomTopic(title: 'موضوع $i', cat: 'X', difficulty: 1, data: {'q': 'سؤال $i؟'});
      }
      expect(await repo.topics(), hasLength(215));
      expect(() => repo.saveCustomTopic(id: 3, title: 'x', cat: 'A', difficulty: 1, data: {}), throwsArgumentError);
      await repo.deleteCustomTopic(3);
      await repo.syncLibrary(library, 'nouvelle');
      expect(await repo.topics(), hasLength(215));
    });

    test('évaluation sur 20 et niveau qualitatif', () async {
      final (c, s) = await seed();
      for (final g in ['animator', 'participant']) {
        final k = await repo.criteria(g);
        expect(k.fold(0.0, (a, x) => a + x.max * x.coef), 20, reason: g);
      }
      final e = SessionEngine();
      final id = await repo.createSession(classId: c, topicId: 7, animatorId: s[0].id, level: 1, engine: e.toJson(), script: {});
      await repo.finishSession(id, e);
      final k = await repo.criteria('animator');
      await repo.saveEvaluation(sessionId: id, studentId: s[0].id, grid: 'animator', scores: [
        for (final x in k) {'label': x.label, 'points': x.max, 'max': x.max, 'coef': x.coef}
      ]);
      final r = (await repo.evaluations(studentId: s[0].id)).single;
      expect((r['total'], r['out_of'], r['quality']), (20.0, 20.0, 4));
      expect((await repo.turnHistory(c))[s[0].id]!.count, 1);
    });

    test('PIN : jamais en clair, code de secours, effaçable', () async {
      final p = PinService(repo);
      final code = await p.setPin('4821');
      expect((await p.check('4821'), await p.check('0000'), await p.checkRecovery(code.toLowerCase())), (true, false, true));
      expect((await repo.teacher()).values.join(), isNot(contains('4821')));
      expect(await repo.exportBackup(), isNot(contains('pin_hash')));
    });

    test('sauvegarde complète puis restauration sur un autre appareil', () async {
      final (c, s) = await seed();
      await repo.saveCustomTopic(title: 'خاصّ', cat: 'X', difficulty: 1, data: {'q': 'لماذا؟', 'words': ['كلمة=معنى']});
      final id = await repo.createSession(classId: c, topicId: 7, animatorId: s[0].id, level: 1, engine: SessionEngine().toJson(), script: {'q': 'سؤالي'});
      await repo.addIntervention(id, s[1].id, 'idea', 300);
      await repo.finishSession(id, SessionEngine());
      await repo.awardBadge(s[1].id, badgeDefs.first.id, sessionId: id);
      await repo.savePlan(classId: c, topicId: 9, animatorId: s[2].id, day: '2027-01-12', level: 2, script: {});
      await repo.saveCriteria('animator', [('معيار', 20, 1)]);
      final text = await repo.exportBackup();
      final other = await openRepo();
      await other.addClass('قديم', '');
      await other.restoreBackup(text);
      final again = await other.exportBackup();
      expect(jsonDecode(again)['data'], jsonDecode(text)['data']);
      expect(await other.topics(), hasLength(156));
      await other.db.close();
    });

    test('fichier altéré, étranger ou plus récent : refusé sans rien modifier', () async {
      await seed();
      final before = jsonDecode(await repo.exportBackup())['data'];
      final good = jsonDecode(await repo.exportBackup()) as Map<String, dynamic>;
      Future<String> code(String t) async {
        try {
          await repo.restoreBackup(t);
          return 'ok';
        } on RestoreException catch (e) {
          return e.code;
        }
      }

      expect(await code('pas du json'), 'format');
      expect(await code('{"app":"autre"}'), 'format');
      expect(await code(jsonEncode({...good, 'data': '${good['data']} '})), 'checksum');
      expect(await code(jsonEncode({...good, 'db': 99})), 'version');
      expect(jsonDecode(await repo.exportBackup())['data'], before);
    });

    test('mise à jour des fiches : les séances déjà faites restent', () async {
      final (c, s) = await seed();
      final id = await repo.createSession(classId: c, topicId: 7, animatorId: s[0].id, level: 1, engine: SessionEngine().toJson(), script: {});
      await repo.finishSession(id, SessionEngine());
      await repo.syncLibrary(library, 'version suivante');
      expect(await repo.sessionLog(), hasLength(1));
      expect(await repo.topics(), hasLength(155));
    });

    test('SQL limité à ce que connaît Android 7 (SQLite 3.9)', () {
      final code = ['lib/data/repository.dart', 'lib/database/app_database.dart'].map((f) => File(f).readAsStringSync()).join();
      final sql = code.split('\n').where((l) => !l.trim().startsWith('//')).join('\n');
      for (final w in [r'ON CONFLICT', r'\bOVER\s*\(', r'\bRETURNING\b', r'NULLS (LAST|FIRST)', r'\bFILTER\s*\(', r'\bIIF\(', r'json_', r'RENAME COLUMN', r'DROP COLUMN']) {
        expect(RegExp(w).hasMatch(sql), isFalse, reason: w);
      }
    });

    test('tout effacer', () async {
      await seed();
      await PinService(repo).setPin('1234');
      await repo.saveCustomTopic(title: 'x', cat: 'X', difficulty: 1, data: {});
      await repo.eraseEverything();
      expect(await repo.classes(), isEmpty);
      expect(Sqf.count(await repo.db.rawQuery('SELECT COUNT(*) c FROM students')), 0);
      expect(await repo.topics(), hasLength(155));
      expect((await repo.teacher())['pin_hash'], isNull);
      expect(await repo.criteria('animator'), isNotEmpty);
    });
  });
}

class Sqf {
  static int count(List<Map<String, Object?>> r) => r.first['c'] as int;
}
