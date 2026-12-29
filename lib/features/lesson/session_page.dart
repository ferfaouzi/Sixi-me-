import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/arabic.dart';
import '../../core/lang.dart';
import '../../core/providers.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../animator/animator_page.dart';
import '../display/board_page.dart';
import '../evaluation/evaluation_page.dart';
import '../participants/participants_page.dart';
import '../reports/documents.dart';
import '../timer/session_engine.dart';
import '../timer/timer_widgets.dart';
import 'prepare_page.dart';
import 'session_controller.dart';
import 'turns.dart';

/// Pupitre de l'enseignante pendant la séance.
class SessionPage extends ConsumerWidget {
  const SessionPage({super.key});

  Future<void> _finish(BuildContext context, WidgetRef ref) async {
    final s = ref.read(sessionProvider);
    if (s == null) return;
    if (s.engine.state != RunState.finished &&
        !await confirm(context, t('إنهاء الحصّة؟', 'Terminer la séance ?'),
            t('تُسجّل الحصّة ثم تُفتح شاشة التقييم.', "La séance est enregistrée puis l'évaluation s'ouvre."))) {
      return;
    }
    final id = await ref.read(sessionProvider.notifier).finish();
    if (!context.mounted) return;
    if (id != null && s.classId != null) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => EvaluationPage(sessionId: id)));
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sessionProvider);
    if (s == null) {
      return Scaffold(
          appBar: AppBar(), body: Empty(t('لا توجد حصّة جارية.', 'Aucune séance en cours.'), image: 'hourglass-done'));
    }
    final ctl = ref.read(sessionProvider.notifier), wide = isWide(context, ref);
    final left = [_timer(context, ref, s), _views(context, s), _script(context, s)];
    final right = [if (s.helpAsked) _help(context, ctl), ..._hints(context, ref, s), _speakers(context, ref, s)];
    return Scaffold(
      appBar: AppBar(title: Text(s.topic.title), actions: [
        TextButton.icon(
            onPressed: () => _finish(context, ref),
            icon: const Icon(Icons.flag_outlined),
            label: Text(MediaQuery.sizeOf(context).width < 600
                ? t('إنهاء', 'Finir')
                : t('إنهاء وتقييم', 'Terminer et évaluer'))),
        PopupMenuButton<String>(
          onSelected: (v) async {
            if (await confirm(context, t('إلغاء الحصّة؟', 'Annuler la séance ?'),
                t('لن تُحتسب ضمن أدوار التنشيط.', "Elle ne comptera pas dans les tours d'animation."), danger: true)) {
              await ctl.abort();
              if (context.mounted) Navigator.pop(context);
            }
          },
          itemBuilder: (_) => [PopupMenuItem(value: 'x', child: Text(t('إلغاء الحصّة', 'Annuler la séance')))],
        ),
      ]),
      body: SoftAlert(
        e: s.engine,
        child: wide
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Body(children: left)),
                Expanded(child: Body(children: right)),
              ])
            : Body(children: [left[0], ...right, left[1], left[2]]),
      ),
    );
  }

  Widget _timer(BuildContext context, WidgetRef ref, LiveSession s) => Panel(
        child: Column(children: [
          Ar(child: stepTitle(context, s.step)),
          StepsBar(s.engine, onTap: ref.read(sessionProvider.notifier).goTo),
          StepClock(s.engine),
          const SizedBox(height: 8),
          Text(timerStatus(s.engine), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          const TimerControls(),
        ]),
      );

  Widget _views(BuildContext context, LiveSession s) => Panel(
        title: t('شاشات العرض', 'Affichages'),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.tonalIcon(
              onPressed: () => go(context, const AnimatorPage(guarded: true)),
              icon: const Icon(Icons.mic_none_rounded),
              label: Text(t('شاشة المنشّط', 'Animateur'))),
          FilledButton.tonalIcon(
              onPressed: () => go(context, const ParticipantsPage(guarded: true)),
              icon: const Icon(Icons.groups_outlined),
              label: Text(t('شاشة المشاركين', 'Participants'))),
          for (final m in BoardMode.values)
            FilledButton.tonalIcon(
                onPressed: () => go(context, BoardPage(m, guarded: true)), icon: Icon(m.icon), label: Text(t(m.ar, m.fr))),
        ]),
      );

  Widget _script(BuildContext context, LiveSession s) {
    final lines = lessonScript(s.topic, s.script)[s.engine.index].$2;
    return Panel(
      title: t('سيناريو هذه المرحلة', 'Scénario de cette étape'),
      child: Ar(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        bulletedLines(lines),
        const Divider(height: 24),
        Text('توجيه: ${s.topic.s('tip')}'),
      ])),
    );
  }

  Widget _help(BuildContext context, SessionCtl ctl) => Panel(
        color: Theme.of(context).colorScheme.tertiaryContainer,
        child: Row(children: [
          const Art('person-raising-hand', size: 44),
          const SizedBox(width: 12),
          Expanded(
              child: Text(t('المنشّط يطلب المساعدة', "L'animateur demande de l'aide"),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
          FilledButton(onPressed: () => ctl.askHelp(false), child: Text(t('تمّت', 'Fait'))),
        ]),
      );

  /// Conseils discrets : élève qui monopolise la parole, élèves silencieux, étape finie trop tôt.
  List<Widget> _hints(BuildContext context, WidgetRef ref, LiveSession s) {
    final out = <Widget>[];
    Widget hint(String image, String text, {Widget? action}) => Card(
          child: ListTile(leading: Art(image, size: 36), title: Text(text, style: const TextStyle(fontSize: 15)), trailing: action),
        );
    final dom = dominantSpeaker(s.counts);
    if (dom != null) {
      final n = s.students.where((x) => x.id == dom).firstOrNull?.name ?? '';
      out.add(hint('hourglass-not-done',
          t('$n تدخّل كثيرًا. «شكرًا، لنستمع الآن إلى زميل آخر.»', '$n prend souvent la parole. Proposez : « شكرًا، لنستمع إلى زميل آخر. »')));
    }
    if (s.engine.index >= 3 && s.silent.isNotEmpty && s.participants.isNotEmpty) {
      final pick = s.silent[Random(s.talks.length).nextInt(s.silent.length)];
      out.add(hint(
          'ear',
          t('${s.silent.length} لم يتكلّموا بعد. اقتراح: سؤال سهل لـ${pick.name}، وله أن يجيب بكلمة أو ببطاقة.',
              "${s.silent.length} élèves n'ont pas parlé. Suggestion : une question facile à ${pick.name}, réponse courte ou par carte.")));
    }
    final extra = s.topic.l('think');
    // Conclusion atteinte (ou terminée) avec plus d'une minute d'avance.
    final e = s.engine, left = e.state == RunState.finished ? 0 : max(0, e.stepRemaining);
    if (e.index == e.stepCount - 1 && e.totalSpent + left < lessonTotalSeconds - 60 && extra.isNotEmpty) {
      out.add(hint('stopwatch', '${t('انتهينا قبل الوقت. سؤال إضافي', 'Terminé en avance. Question bonus')}: ${extra.first}',
          action: TextButton(
              onPressed: () => ref.read(sessionProvider.notifier).goTo(3), child: Text(t('عودة للحوار', 'Revenir au débat')))));
    }
    return out;
  }

  Widget _speakers(BuildContext context, WidgetRef ref, LiveSession s) {
    if (s.classId == null) {
      return Panel(child: Text(t('حصّة دون قسم: لا تُسجّل التدخّلات.', 'Séance sans classe : interventions non enregistrées.')));
    }
    final counts = s.counts;
    return Panel(
      title: '${t('المشاركون', 'Participants')} (${s.participants.length})',
      trailing: IconButton(
          tooltip: t('تراجع عن آخر تدخّل', 'Annuler la dernière intervention'),
          onPressed: s.talks.isEmpty ? null : ref.read(sessionProvider.notifier).undoTalk,
          icon: const Icon(Icons.undo_rounded)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${t('المنشّط', 'Animateur')}: ${s.animator?.name ?? '—'}', style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        LevelPicker(value: s.level, onChanged: ref.read(sessionProvider.notifier).setLevel),
        const SizedBox(height: 10),
        Text(t('اضغطي على اسم المتدخّل ثم على نوع بطاقته.', "Touchez l'élève qui parle, puis sa carte.")),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final p in s.participants)
            ActionChip(
              label: Text(p.name),
              avatar: CircleAvatar(
                  backgroundColor: (counts[p.id] ?? 0) == 0
                      ? Theme.of(context).colorScheme.surfaceContainerHighest
                      : Theme.of(context).colorScheme.primaryContainer,
                  child: Text('${counts[p.id] ?? 0}', style: const TextStyle(fontSize: 12))),
              onPressed: () => pickCard(context, ref, p),
            )
        ]),
        if (s.talks.isNotEmpty) ...[
          const Divider(height: 24),
          for (final k in s.talks.reversed.take(4))
            Text('${mmss(k.at)}  ${s.students.where((x) => x.id == k.studentId).firstOrNull?.name ?? ''} – ${cardOf(k.card).prompt}'),
        ],
      ]),
    );
  }
}

/// Choix de la carte utilisée par l'élève, puis enregistrement de l'intervention.
Future<void> pickCard(BuildContext context, WidgetRef ref, Student p) async {
  final c = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (x) => SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Ar(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(p.name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                    for (final c in partCards)
                      FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: Color(c.color), foregroundColor: Colors.white),
                          onPressed: () => Navigator.pop(x, c.id),
                          icon: Art(c.image, size: 24),
                          label: Text(c.prompt))
                  ]),
                ]),
              ),
            ),
          ));
  if (c != null) await ref.read(sessionProvider.notifier).addTalk(p.id, c);
}

Widget bulletedLines(List<String> items) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final s in items)
        Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('•  ', style: TextStyle(fontSize: 18)),
              Expanded(child: Text(s, style: const TextStyle(fontSize: 16, height: 1.5)))
            ]))
    ]);

/// Séances terminées ou interrompues.
class SessionsLogPage extends ConsumerWidget {
  const SessionsLogPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(tickProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t('سجلّ الحصص', 'Journal des séances'))),
      body: FutureBuilder(
        future: ref.read(repoProvider).sessionLog(),
        builder: (c, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          if (snap.data!.isEmpty) return Empty(t('لا توجد حصص منجزة بعد.', 'Aucune séance réalisée.'), image: 'ledger');
          return Body(children: [
            for (final s in snap.data!)
              Card(
                child: ListTile(
                  leading: Icon(s['status'] == 'done' ? Icons.check_circle_outline : Icons.cancel_outlined),
                  title: Text(s['title'] as String),
                  subtitle: Text([
                    (s['started_at'] as String).substring(0, 16).replaceFirst('T', ' '),
                    s['class_name'],
                    s['animator'],
                    if (s['spent'] != null) mmss(s['spent'] as int),
                    if (s['status'] == 'done') t('${s['speakers']} متدخّلون', '${s['speakers']} intervenants') else t('ملغاة', 'annulée'),
                  ].whereType<String>().join(' • ')),
                  onTap: s['status'] == 'done' && s['class_id'] != null
                      ? () => go(context, EvaluationPage(sessionId: s['id'] as int))
                      : null,
                  trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: t('حذف', 'Supprimer'),
                      onPressed: () async {
                        if (await confirm(context, t('حذف الحصّة؟', 'Supprimer la séance ?'),
                            t('تُحذف تدخّلاتها وتقييماتها.', 'Interventions et évaluations seront supprimées.'), danger: true)) {
                          await ref.read(repoProvider).deleteSession(s['id'] as int);
                        }
                      }),
                ),
              )
          ]);
        },
      ),
    );
  }
}
