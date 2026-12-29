import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/lang.dart';
import '../../core/platform.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../animator/animator_page.dart';
import '../certificates/print_center.dart';
import '../classes/classes_page.dart';
import '../display/board_page.dart';
import '../lesson/prepare_page.dart';
import '../lesson/session_controller.dart';
import '../lesson/session_page.dart';
import '../participants/participants_page.dart';
import '../settings/pin.dart';
import '../settings/settings_page.dart';
import '../topics/topics_page.dart';
import '../training/training_page.dart';
import '../vocabulary/vocabulary_page.dart';

Future<void> openTeacher(BuildContext context, WidgetRef ref) async {
  final set = ref.read(settingsProvider).pinSet;
  final ok = set ? await askPin(context, ref) : await createPin(context, ref);
  if (ok && context.mounted) await go(context, const TeacherHome());
}

/// Accueil : espace élève libre, espace enseignant sous PIN.
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  Future<void> _animator(BuildContext context, WidgetRef ref) async {
    if (ref.read(sessionProvider) != null) return go(context, const AnimatorPage());
    await showDialog<void>(
        context: context,
        builder: (x) => Ar(
              child: AlertDialog(
                title: const Text('لا توجد حصّة الآن'),
                content: const Text('تبدأ المعلّمة الحصّة من فضائها. يمكنك في انتظار ذلك أن تتدرّب.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(x), child: const Text('حسنًا')),
                  FilledButton(
                      onPressed: () {
                        Navigator.pop(x);
                        go(context, const TrainingPicker());
                      },
                      child: const Text('أتدرّب')),
                ],
              ),
            ));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = ref.watch(sessionProvider);
    return Scaffold(
      body: Body(children: [
        const _Header(),
        if (live != null)
          Card(
            color: Theme.of(context).colorScheme.primaryContainer,
            child: ListTile(
              leading: const Art('hourglass-not-done', size: 40),
              title: Text('${t('حصّة جارية', 'Séance en cours')}: ${live.topic.title}', style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(live.step.ar),
              trailing: FilledButton(
                  onPressed: () async {
                    if (await askPin(context, ref) && context.mounted) await go(context, const SessionPage());
                  },
                  child: Text(t('متابعة', 'Reprendre'))),
            ),
          ),
        Ar(
          child: TileGrid(children: [
            Tile(
                autofocus: true,
                title: 'أنا المنشّط',
                subtitle: 'أقدّم الموضوع وأدير الحوار',
                image: 'studio-microphone',
                color: C.emerald,
                onTap: () => _animator(context, ref)),
            Tile(
                title: 'أنا أشارك',
                subtitle: 'أعبّر، أعلّل، أسأل، أستنتج',
                image: 'person-raising-hand',
                color: C.turquoise,
                onTap: () => go(context, const ParticipantsPage())),
            Tile(
                title: 'أتدرّب',
                subtitle: 'أستعدّ قبل حصّتي بهدوء',
                image: 'bullseye',
                color: C.orange,
                onTap: () => go(context, const TrainingPicker())),
            Tile(
                title: 'المواضيع',
                subtitle: 'أكتشف مواضيع الحوار',
                image: 'books',
                color: const Color(0xFF3E6FB0),
                onTap: () => go(context, const TopicsPage())),
            Tile(
                title: 'كلمات وتعابير',
                subtitle: 'ماذا أقول؟ وكيف أقوله؟',
                image: 'speech-balloon',
                color: const Color(0xFF7A5BA8),
                onTap: () => go(context, const VocabularyPage())),
            Tile(
                title: t('فضاء المعلّم(ة)', 'Espace enseignant'),
                subtitle: t('التحضير والأقسام والتقييم', 'Préparation, classes, évaluation'),
                image: 'locked-with-key',
                color: const Color(0xFF55707A),
                onTap: () => openTeacher(context, ref)),
          ]),
        ),
      ]),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (c, box) {
        final wide = box.maxWidth > 620;
        final text = Column(crossAxisAlignment: wide ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
          Text('أنا المنشّط الصغير',
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: 'Lalezar', fontSize: wide ? 46 : 36, height: 1.25, color: Theme.of(context).colorScheme.primary)),
          Text('نتكلّم بثقة، نتحاور باحترام، ونستنتج معًا',
              textAlign: wide ? TextAlign.start : TextAlign.center,
              style: TextStyle(fontSize: wide ? 19 : 16, fontWeight: FontWeight.w500)),
        ]);
        final logo = Image.asset('assets/images/logo.png', width: wide ? 130 : 104, cacheWidth: 390, semanticLabel: 'شعار أنا المنشّط الصغير');
        return Ar(
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: wide
                    ? Row(children: [logo, const SizedBox(width: 22), Expanded(child: text)])
                    : Column(children: [logo, const SizedBox(height: 6), text])));
      });
}

class TeacherHome extends ConsumerWidget {
  const TeacherHome({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = ref.watch(sessionProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t('فضاء المعلّم(ة)', 'Espace enseignant')), actions: [
        TextButton.icon(
            onPressed: () => Navigator.popUntil(context, (r) => r.isFirst),
            icon: const Icon(Icons.lock_outline),
            label: Text(t('قفل', 'Verrouiller'))),
      ]),
      body: Body(children: [
        FilledButton(
          autofocus: true,
          style: FilledButton.styleFrom(padding: const EdgeInsets.all(20)),
          onPressed: () => go(context, const PreparePage()),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Art('magic-wand', size: 44),
            const SizedBox(width: 14),
            Flexible(
                child: Text(t('حضّرلي حصة الغد', 'Prépare-moi la séance de demain'),
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800))),
          ]),
        ),
        TileGrid(children: [
          Tile(
              title: live == null ? t('ابدئي حصّة الآن', 'Démarrer une séance') : t('الحصّة الجارية', 'Séance en cours'),
              subtitle: t('15 دقيقة، ستّ مراحل', '15 minutes, six étapes'),
              image: 'stopwatch',
              color: C.emerald,
              onTap: () => go(context, live == null ? const PreparePage(tomorrow: false) : const SessionPage())),
          Tile(
              title: t('الحصص المبرمجة', 'Séances planifiées'),
              image: 'spiral-calendar',
              color: C.turquoise,
              onTap: () => go(context, const PlansPage())),
          Tile(
              title: t('الأقسام والتلاميذ', 'Classes et élèves'),
              subtitle: t('الحضور، الدور، القرعة، المتابعة', 'Présences, tours, tirage, suivi'),
              image: 'busts-in-silhouette',
              color: const Color(0xFF3E6FB0),
              onTap: () => go(context, const ClassesPage())),
          Tile(
              title: t('المواضيع', 'Sujets'),
              subtitle: t('155 موضوعًا، ومواضيعك الخاصّة', '155 sujets, et les vôtres'),
              image: 'books',
              color: const Color(0xFF8A6A2F),
              onTap: () => go(context, const TopicsPage(teacher: true))),
          Tile(
              title: t('سجلّ الحصص والتقييم', 'Journal et évaluations'),
              image: 'ledger',
              color: const Color(0xFFC8553D),
              onTap: () => go(context, const SessionsLogPage())),
          Tile(
              title: t('الطباعة والشهادات', 'Impression et certificats'),
              image: 'printer',
              color: C.orange,
              onTap: () => go(context, const PrintCenter())),
          Tile(
              title: t('المفردات والتعابير', 'Vocabulaire'),
              image: 'speech-balloon',
              color: const Color(0xFF7A5BA8),
              onTap: () => go(context, const VocabularyPage(teacher: true))),
          Tile(
              title: t('أوضاع العرض', "Modes d'affichage"),
              image: 'desktop-computer',
              color: const Color(0xFF4D8B31),
              onTap: () => go(context, const ModesPage())),
          Tile(
              title: t('الإعدادات', 'Réglages'),
              image: 'gear',
              color: const Color(0xFF55707A),
              onTap: () => go(context, const SettingsPage())),
        ]),
      ]),
    );
  }
}

/// Les dix modes, réunis à un seul endroit.
class ModesPage extends ConsumerWidget {
  const ModesPage({super.key});

  /// Les affichages collectifs ont besoin d'une séance : sans séance, on en montre une de démonstration.
  Future<void> _show(BuildContext context, WidgetRef ref, Widget page) async {
    final demo = ref.read(sessionProvider) == null;
    if (demo) {
      final all = await ref.read(topicsProvider.future);
      if (all.isEmpty || !context.mounted) return;
      await ref.read(sessionProvider.notifier).begin(topic: all[Random().nextInt(all.length)], practice: true);
      if (context.mounted) toast(context, t('عرض تجريبي، لا يُسجّل شيء.', "Démonstration, rien n'est enregistré."));
    }
    if (context.mounted) await go(context, page);
    if (demo) await ref.read(sessionProvider.notifier).abort();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void layout(String v) {
      ref.read(settingsProvider.notifier).set('layout', v);
      toast(context, v == 'phone' ? t('فُعّل شكل الهاتف', 'Disposition smartphone activée') : t('فُعّل شكل اللوحة', 'Disposition tablette activée'));
    }

    Widget m(String ar, String fr, String image, VoidCallback f, [String subAr = '', String subFr = '']) =>
        Tile(title: t(ar, fr), subtitle: t(subAr, subFr), image: image, color: C.turquoise, onTap: f);
    return Scaffold(
      appBar: AppBar(title: Text(t('أوضاع العرض', "Modes d'affichage"))),
      body: Body(children: [
        TileGrid(children: [
          m('المعلّمة', 'Enseignante', 'teacher', () => Navigator.pop(context), 'هذا الفضاء', 'Cet espace'),
          m('المنشّط', 'Animateur', 'studio-microphone', () => _show(context, ref, const AnimatorPage(guarded: true))),
          m('المشاركون', 'Participants', 'person-raising-hand', () => _show(context, ref, const ParticipantsPage(guarded: true))),
          m('السبورة الرقمية', 'Tableau numérique', 'desktop-computer', () => _show(context, ref, const BoardPage(BoardMode.board, guarded: true)),
              'أزرار لمس ظاهرة دائمًا', 'Commandes tactiles visibles'),
          m('التلفاز', 'Télévision', 'television', () => _show(context, ref, const BoardPage(BoardMode.tv, guarded: true)),
              'خطّ كبير، وتحكّم بالريموت أو الفأرة', 'Gros caractères, télécommande ou souris'),
          m('جهاز العرض', 'Vidéoprojecteur', 'film-projector', () => _show(context, ref, const BoardPage(BoardMode.projector, guarded: true)),
              'خلفية بيضاء وتباين عالٍ', 'Fond blanc, fort contraste'),
          m('لوحة رقمية', 'Tablette', 'mobile-phone', () => layout('tablet'), 'عمودان', 'Deux colonnes'),
          m('هاتف', 'Smartphone', 'mobile-phone', () => layout('phone'), 'عمود واحد', 'Une colonne'),
          m('التدريب', 'Entraînement', 'bullseye', () => go(context, const TrainingPicker())),
          m('الطباعة PDF', 'Impression PDF', 'printer', () => go(context, const PrintCenter())),
        ]),
        TextButton(
            onPressed: () => ref.read(settingsProvider.notifier).set('layout', 'auto'),
            child: Text(t('إعادة الشكل الآلي', 'Disposition automatique'))),
      ]),
    );
  }
}

/// Sur Android TV, l'accueil reste identique ; seule la disposition large est imposée.
Future<void> adaptToTv(WidgetRef ref) async {
  if (await Native.isTv() && ref.read(settingsProvider).layout == 'auto') {
    await ref.read(settingsProvider.notifier).set('layout', 'tablet');
  }
}
