import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petit_animateur/core/providers.dart';
import 'package:petit_animateur/features/evaluation/evaluation_page.dart';
import 'package:petit_animateur/features/lesson/session_controller.dart';
import 'package:petit_animateur/features/reports/documents.dart';
import 'package:petit_animateur/features/timer/session_engine.dart';
import 'package:petit_animateur/features/voice/voice_service.dart';
import 'package:petit_animateur/app.dart';
import 'package:petit_animateur/main.dart' as app;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Parcours réel sur un appareil ou un émulateur : vraie base SQLite, vrais greffons Android, vraie horloge.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Du premier lancement à l’évaluation', (t) async {
    Future<void> wait([int ms = 1200]) async {
      for (var i = 0; i < ms ~/ 100; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> tap(Finder f) async {
      for (var i = 0; i < 80 && f.evaluate().isEmpty; i++) {
        await wait(200);
      }
      await t.ensureVisible(f.first);
      await wait(400);
      await t.tap(f.first);
      await wait();
    }

    await app.main();
    await tap(find.text('فضاء المعلّم(ة)'));
    await t.enterText(find.byType(TextField).at(0), '2468');
    await t.enterText(find.byType(TextField).at(1), '2468');
    await tap(find.text('دخول'));
    await tap(find.text('كتبته'));

    final c = ProviderScope.containerOf(t.element(find.byType(PetitAnimateurApp)));
    final repo = c.read(repoProvider);
    expect(await repo.topics(), hasLength(155));

    await tap(find.text('الأقسام والتلاميذ'));
    await tap(find.textContaining('قسم خيالي')); // classe de démonstration
    await wait(2000);
    expect(await repo.students(1), hasLength(35));
    await tap(find.byType(BackButton)); // fiche de la classe
    await tap(find.byType(BackButton)); // liste des classes

    await tap(find.text('ابدئي حصّة الآن'));
    final start = find.text('ابدئي الحصّة الآن');
    for (var i = 0; i < 20 && start.evaluate().isEmpty; i++) {
      await t.drag(find.byType(Scrollable).first, const Offset(0, -400));
      await wait(300);
    }
    await tap(start);
    await tap(find.text('ابدأ'));
    final before = DateTime.now(), spent = c.read(sessionProvider)!.engine.stepSpent;
    await wait(10000);
    final real = DateTime.now().difference(before).inSeconds;
    expect(c.read(sessionProvider)!.engine.stepSpent - spent, closeTo(real, 1), reason: 'horloge réelle');
    final ctl = c.read(sessionProvider.notifier);
    while (c.read(sessionProvider)!.engine.state != RunState.finished) {
      ctl.next();
      await wait(300);
    }
    await tap(find.textContaining('إنهاء'));
    expect(find.byType(EvaluationPage), findsOneWidget);

    // Greffons Android : PDF, synthèse et état du micro ne doivent jamais planter.
    final pdf = await Documents.topicSheet((await repo.topic(1))!);
    expect(pdf.length, inInclusiveRange(50000, 4000000));
    debugPrint('PDF fiche : ${pdf.length} octets');
    debugPrint('Voix arabe disponible : ${await c.read(voiceProvider).arabicVoice()}');
    final backup = await repo.exportBackup();
    await repo.restoreBackup(backup);
    expect((await repo.sessionLog()).single['status'], 'done');
  }, timeout: const Timeout(Duration(minutes: 8)));
}
