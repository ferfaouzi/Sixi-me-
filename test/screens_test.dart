import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petit_animateur/core/providers.dart';
import 'package:petit_animateur/data/repository.dart';
import 'package:petit_animateur/features/animator/animator_page.dart';
import 'package:petit_animateur/features/certificates/print_center.dart';
import 'package:petit_animateur/features/classes/classes_page.dart';
import 'package:petit_animateur/features/classes/demo_class.dart';
import 'package:petit_animateur/features/dashboard/home_page.dart';
import 'package:petit_animateur/features/display/board_page.dart';
import 'package:petit_animateur/features/evaluation/evaluation_page.dart';
import 'package:petit_animateur/features/lesson/prepare_page.dart';
import 'package:petit_animateur/features/lesson/session_controller.dart';
import 'package:petit_animateur/features/lesson/session_page.dart';
import 'package:petit_animateur/features/participants/participants_page.dart';
import 'package:petit_animateur/features/settings/settings_page.dart';
import 'package:petit_animateur/features/timer/session_engine.dart';
import 'package:petit_animateur/features/topics/topics_page.dart';
import 'package:petit_animateur/features/training/training_page.dart';
import 'package:petit_animateur/features/vocabulary/vocabulary_page.dart';
import 'helpers.dart';

/// Chaque écran, sur chaque format : aucun débordement ni erreur (Flutter fait échouer le test sinon).
void main() {
  setUpAll(loadFonts);

  final screens = <String, (Widget Function(), int?)>{
    'accueil': (() => const HomePage(), null),
    'enseignant': (() => const TeacherHome(), null),
    'modes': (() => const ModesPage(), null),
    'preparer': (() => const PreparePage(), null),
    'plans': (() => const PlansPage(), null),
    'sujets': (() => const TopicsPage(teacher: true), null),
    'fiche': (() => TopicPage(library[6].id), null),
    'editeur': (() => const TopicEditor(), null),
    'classes': (() => const ClassesPage(), null),
    'classe': (() => const ClassPage(1), null),
    'eleve': (() => const StudentPage(1, 1), null),
    'journal': (() => const SessionsLogPage(), null),
    'evaluation': (() => const EvaluationPage(sessionId: 1), null),
    'grille': (() => const CriteriaPage(), null),
    'impression': (() => const PrintCenter(), null),
    'lexique': (() => const VocabularyPage(teacher: true), null),
    'entrainement': (() => TrainingPage(library[6]), null),
    'reglages': (() => const SettingsPage(), null),
    'seance': (() => const SessionPage(), 3),
    'animateur': (() => const AnimatorPage(), 3),
    'participants': (() => const ParticipantsPage(), 3),
    'tableau': (() => const BoardPage(BoardMode.board), 3),
    'tv': (() => const BoardPage(BoardMode.tv), 0),
    'projecteur': (() => const BoardPage(BoardMode.projector), 5),
  };

  final formats = <String, (Size, AppSettings)>{
    'telephone': (const Size(360, 740), const AppSettings(pinSet: true)),
    'petit_gros_texte': (const Size(320, 568), const AppSettings(pinSet: true, textScale: 1.5)),
    'paysage_sombre': (const Size(800, 360), const AppSettings(pinSet: true, dark: true)),
    'tablette_fr': (const Size(1280, 800), const AppSettings(pinSet: true, french: true)),
    'tv': (const Size(1920, 1080), const AppSettings(pinSet: true, layout: 'tablet')),
  };

  Future<void> seed(Repository r) async {
    final c = await createDemoClass(r);
    final s = await r.students(c);
    final e = SessionEngine();
    final id = await r.createSession(classId: c, topicId: 7, animatorId: s[0].id, level: 1, engine: e.toJson(), script: {});
    await r.addIntervention(id, s[1].id, 'idea', 200);
    await r.finishSession(id, e);
    await r.savePlan(classId: c, topicId: 9, animatorId: s[2].id, day: '2027-01-12', level: 2, script: {});
  }

  formats.forEach((fname, f) {
    screens.forEach((sname, s) {
      testWidgets('$sname sur $fname', (tester) async {
        await pumpApp(tester, size: f.$1, settings: f.$2, home: s.$2 == null ? s.$1() : const SizedBox(), seed: seed);
        if (s.$2 != null) {
          final ctl = containerOf(tester).read(sessionProvider.notifier);
          final repo = containerOf(tester).read(repoProvider);
          final all = (await tester.runAsync(() => repo.students(1)))!;
          await tester.runAsync(() => ctl.begin(topic: library[6], classId: 1, animator: all[3], level: 1));
          ctl.goTo(s.$2!);
          tester.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => s.$1()));
          await settle(tester);
        }
        await shot(tester, '$fname/$sname');
        // Parcourt toute la page : les débordements hors écran comptent aussi.
        final sc = find.byType(Scrollable);
        if (sc.evaluate().isNotEmpty) {
          for (var i = 0; i < 6; i++) {
            await tester.drag(sc.first, Offset(0, -f.$1.height * .7), warnIfMissed: false);
            await tester.pump(const Duration(milliseconds: 400));
          }
          await settle(tester, 2);
          await shot(tester, '$fname/${sname}_bas');
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    });
  });
}
