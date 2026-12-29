import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/arabic.dart';
import '../../core/lang.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../lesson/session_controller.dart';
import 'session_engine.dart';

Color timerColor(BuildContext c, SessionEngine e) {
  if (e.state != RunState.ready && e.stepRemaining <= 0) return const Color(0xFFC8553D);
  if (e.state != RunState.ready && e.stepRemaining <= (e.planned[e.index] >= 120 ? 30 : 15)) return C.orange;
  return Theme.of(c).colorScheme.primary;
}

/// Temps restant de l'étape, avec anneau de progression. L'alerte est un simple changement de couleur.
class StepClock extends StatelessWidget {
  final SessionEngine e;
  final double size;
  const StepClock(this.e, {super.key, this.size = 150});
  @override
  Widget build(BuildContext context) {
    final color = timerColor(context, e);
    final text = e.state == RunState.finished ? '00:00' : mmss(e.stepRemaining);
    return Semantics(
      label: 'الوقت المتبقّي $text',
      child: SizedBox.square(
        dimension: size,
        child: Stack(alignment: Alignment.center, children: [
          SizedBox.square(
              dimension: size,
              child: CircularProgressIndicator(
                  value: 1 - e.stepProgress,
                  strokeWidth: size * .07,
                  color: color,
                  backgroundColor: color.withValues(alpha: .16),
                  strokeCap: StrokeCap.round)),
          Directionality(
              textDirection: TextDirection.ltr,
              child: Text(text,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                      fontSize: size * .25,
                      fontWeight: FontWeight.w800,
                      color: color,
                      fontFeatures: const [FontFeature.tabularFigures()]))),
        ]),
      ),
    );
  }
}

/// Barre des six étapes, proportionnelle à leur durée.
class StepsBar extends StatelessWidget {
  final SessionEngine e;
  final void Function(int)? onTap;
  final double height;
  const StepsBar(this.e, {super.key, this.onTap, this.height = 14});
  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Row(children: [
      for (var i = 0; i < e.stepCount; i++)
        Expanded(
          flex: e.planned[i].clamp(30, 900),
          child: Tooltip(
            message: '${lessonSteps[i].ar} – ${e.planned[i] ~/ 60} د',
            child: InkWell(
              onTap: onTap == null ? null : () => onTap!(i),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    minHeight: height,
                    value: i < e.index || e.state == RunState.finished
                        ? 1
                        : i == e.index
                            ? e.stepProgress
                            : 0,
                    color: i == e.index ? timerColor(context, e) : color,
                    backgroundColor: color.withValues(alpha: .18),
                  ),
                ),
              ),
            ),
          ),
        ),
    ]);
  }
}

/// Commandes complètes du chronomètre.
class TimerControls extends ConsumerWidget {
  final bool full;
  const TimerControls({super.key, this.full = true});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sessionProvider);
    if (s == null) return const SizedBox();
    // Commandes réduites = écrans des élèves, toujours en arabe.
    String l(String ar, String fr) => full ? t(ar, fr) : ar;
    final e = s.engine, ctl = ref.read(sessionProvider.notifier);
    final running = e.state == RunState.running, done = e.state == RunState.finished;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        IconButton.filledTonal(
            tooltip: l('المرحلة السابقة', 'Étape précédente'),
            onPressed: ctl.previous,
            icon: const Icon(Icons.skip_previous_rounded)),
        FilledButton.icon(
            onPressed: done ? null : ctl.toggle,
            icon: Icon(running ? Icons.pause_rounded : Icons.play_arrow_rounded),
            label: Text(running
                ? l('إيقاف مؤقّت', 'Pause')
                : e.state == RunState.ready
                    ? l('ابدأ', 'Démarrer')
                    : l('واصل', 'Reprendre'))),
        IconButton.filledTonal(
            tooltip: l('المرحلة التالية', 'Étape suivante'),
            onPressed: done ? null : ctl.next,
            icon: const Icon(Icons.skip_next_rounded)),
        if (full) ...[
          OutlinedButton(onPressed: done ? null : () => ctl.adjust(-30), child: Text(l('−30 ث', '−30 s'))),
          OutlinedButton(onPressed: done ? null : () => ctl.adjust(30), child: Text(l('+30 ث', '+30 s'))),
          FilterChip(
              label: Text(l('انتقال آلي', 'Passage automatique')), selected: e.autoAdvance, onSelected: ctl.setAuto),
        ],
      ],
    );
  }
}

/// Phrase d'état : temps total, retard éventuel.
String timerStatus(SessionEngine e, {bool arabic = false}) {
  String l(String ar, String fr) => arabic ? ar : t(ar, fr);
  if (e.state == RunState.finished) return l('انتهت الحصّة', 'Séance terminée');
  final total = '${l('المتبقّي من الحصّة', 'Reste de la séance')}: ${mmss(e.totalRemaining)}';
  if (e.state == RunState.paused) return '${l('متوقّف مؤقّتًا', 'En pause')} • $total';
  if (e.state != RunState.ready && e.stepRemaining <= 0) {
    return '${l('انتهى وقت المرحلة، انتقلي متى شئت', "Temps de l'étape écoulé, passez quand vous voulez")} • $total';
  }
  return total;
}

/// Fond légèrement coloré quand le temps de l'étape approche de sa fin.
class SoftAlert extends StatelessWidget {
  final SessionEngine e;
  final Widget child;
  const SoftAlert({super.key, required this.e, required this.child});
  @override
  Widget build(BuildContext context) {
    final c = timerColor(context, e), base = Theme.of(context).colorScheme.surface;
    final alert = c != Theme.of(context).colorScheme.primary;
    return AnimatedContainer(
        duration: const Duration(milliseconds: 700),
        color: alert ? Color.alphaBlend(c.withValues(alpha: .1), base) : base,
        child: child);
  }
}

Widget stepTitle(BuildContext context, StepDef s, {double size = 22}) => Row(children: [
      Art(s.image, size: size * 1.6),
      const SizedBox(width: 10),
      Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(s.ar, style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, height: 1.2)),
        Text(s.hintAr, style: TextStyle(fontSize: size * .68)),
      ])),
    ]);
