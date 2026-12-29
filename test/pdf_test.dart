import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:petit_animateur/core/pdf_doc.dart';
import 'package:petit_animateur/data/repository.dart';
import 'package:petit_animateur/features/classes/demo_class.dart';
import 'package:petit_animateur/features/lesson/prepare_page.dart';
import 'package:petit_animateur/features/reports/documents.dart';
import 'package:petit_animateur/features/timer/session_engine.dart';
import 'helpers.dart';

/// Tous les documents imprimables, produits avec le vrai moteur de rendu.
/// PDFS=dossier les enregistre pour relecture.
void main() {
  setUpAll(() async {
    await loadFonts();
    PdfDoc.useCompression(zlib.encode);
  });

  void check(String name, String file, Future<Uint8List> Function() build) => testWidgets(name, (t) async {
        final b = (await t.runAsync(build))!;
        expect(ascii.decode(b.sublist(0, 5)), '%PDF-');
        expect(latin1.decode(b.sublist(b.length - 32)), contains('%%EOF'));
        expect(b.length, greaterThan(8000));
        final out = Platform.environment['PDFS'];
        if (out != null) {
          File('$out/$file.pdf')
            ..createSync(recursive: true)
            ..writeAsBytesSync(b);
        }
      });

  test('Les pixels gardent leurs couleurs et leur place', () {
    expect(rgbaToRgb(Uint8List.fromList([1, 2, 3, 255, 4, 5, 6, 255])), [1, 2, 3, 4, 5, 6]);
  });

  final topic = library[0];
  const names = ['سلمى التجريبية', 'آدم التجريبي'];
  check('Fiche', 'بطاقة_موضوع', () => Documents.topicSheet(topic));
  check('Dossier de séance', 'ملف_حصة_كامل', () async {
    final r = await openRepo();
    return Documents.lessonPack(
        topic: topic,
        day: '2027-01-12',
        className: 'قسم تجريبي (أسماء خيالية)',
        animator: demoNames.first,
        level: 1,
        script: defaultScript(topic),
        animatorGrid: await r.criteria('animator'),
        participantGrid: await r.criteria('participant'),
        students: demoNames);
  });
  check('Cartes', 'بطاقات_المشاركة', Documents.participationCards);
  for (final (g, n) in [('animator', 'المنشط'), ('participant', 'المشاركين')]) {
    check('Grille $g', 'شبكة_تقييم_$n', () async {
      final r = await openRepo();
      return Documents.evaluationGrid(n, await r.criteria(g), demoNames);
    });
  }
  for (final k in ['animator', 'participation', 'progress']) {
    check('Certificat $k', 'شهادة_$k', () => Documents.certificate(
        kind: k, names: names, day: '2027-01-11', topic: topic.title, school: 'مدرسة نموذجية', teacher: 'اسم المعلّمة', className: 'السادسة أ'));
  }
  check('Rapport de classe', 'تقرير_قسم_تجريبي', () async {
    final r = await openRepo();
    await _history(r);
    return Documents.classReport(
        className: 'قسم تجريبي (أسماء خيالية)', day: '2027-01-11', summary: await r.classSummary(1), sessions: await r.sessionLog(classId: 1));
  });
}

Future<void> _history(Repository r) async {
  final c = await createDemoClass(r);
  final s = await r.students(c);
  for (var i = 0; i < 3; i++) {
    final e = SessionEngine();
    final id = await r.createSession(classId: c, topicId: i + 1, animatorId: s[i].id, level: 1, engine: e.toJson(), script: {});
    await r.addIntervention(id, s[i + 5].id, 'idea', 300);
    await r.finishSession(id, e);
    final k = await r.criteria('animator');
    await r.saveEvaluation(sessionId: id, studentId: s[i].id, grid: 'animator', scores: [
      for (final x in k) {'label': x.label, 'points': x.max - i * .5, 'max': x.max, 'coef': x.coef}
    ]);
  }
}
