import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/providers.dart';
import '../../core/ui.dart';
import '../lesson/session_controller.dart';
import '../lesson/session_page.dart';
import '../reports/documents.dart';
import '../settings/pin.dart';
import '../timer/timer_widgets.dart';

/// Empêche un élève de revenir au pupitre de l'enseignante sans le PIN.
class Guard extends ConsumerWidget {
  final bool on;
  final Widget child;
  const Guard({super.key, required this.on, required this.child});
  @override
  Widget build(BuildContext context, WidgetRef ref) => PopScope(
        canPop: !on || !ref.watch(settingsProvider).pinSet,
        onPopInvokedWithResult: (did, _) async {
          if (!did && await askPin(context, ref) && context.mounted) Navigator.of(context).pop();
        },
        child: child,
      );
}

/// Écran de l'élève au tableau. Ce qui est affiché dépend du niveau 1, 2 ou 3.
class AnimatorPage extends ConsumerStatefulWidget {
  final bool guarded;
  const AnimatorPage({super.key, this.guarded = false});
  @override
  ConsumerState<AnimatorPage> createState() => _AnimatorPageState();
}

class _AnimatorPageState extends ConsumerState<AnimatorPage> {
  int _opened = 1;
  int _phrase = 0;

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sessionProvider);
    if (s == null) {
      return Ar(child: Scaffold(appBar: AppBar(), body: const Empty('انتهت الحصّة. شكرًا أيّها المنشّط!', image: 'clapping-hands')));
    }
    final ctl = ref.read(sessionProvider.notifier), e = s.engine, level = s.level;
    final wide = isWide(context, ref);
    final main = <Widget>[
      if (level < 3 || e.index == 0) Scene(s.topic, height: wide ? 170 : 120),
      Panel(title: 'هدف الحصّة', child: Text(s.topic.s('comm'), style: const TextStyle(fontSize: 17, height: 1.5))),
      if (level < 3) ..._stepHelp(context, s),
    ];
    final side = <Widget>[
      Panel(
          child: Column(children: [
        stepTitle(context, s.step, size: 20),
        StepsBar(e),
        StepClock(e, size: wide ? 170 : 130),
        const SizedBox(height: 6),
        Text(timerStatus(e, arabic: true), textAlign: TextAlign.center),
        const SizedBox(height: 10),
        const TimerControls(full: false),
      ])),
      Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
        FilledButton.tonalIcon(
            onPressed: () {
              ctl.askHelp(!s.helpAsked);
              if (!s.helpAsked) toast(context, 'طلبت المساعدة. ارفع يدك أيضًا لتراك المعلّمة.');
            },
            icon: Icon(s.helpAsked ? Icons.check : Icons.pan_tool_outlined),
            label: Text(s.helpAsked ? 'ستساعدك المعلّمة' : 'أطلب المساعدة')),
        if (e.index < 5)
          OutlinedButton.icon(
              onPressed: () async {
                if (await confirm(context, 'ننتقل إلى الخاتمة؟', 'سنلخّص الآن أهمّ الأفكار.', ok: 'نعم')) ctl.goTo(5);
              },
              icon: const Icon(Icons.flag_outlined),
              label: const Text('إلى الخاتمة')),
      ]),
      if (level == 1) _phrases(context),
      if (s.participants.isNotEmpty) _people(context, s),
    ];
    return Guard(
      on: widget.guarded,
      child: Ar(
        child: Scaffold(
          appBar: AppBar(title: Text(s.topic.title, style: const TextStyle(fontSize: 24))),
          body: SoftAlert(
            e: e,
            child: wide
                ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(flex: 3, child: Body(children: main)),
                    Expanded(flex: 2, child: Body(children: side)),
                  ])
                : Body(children: [side[0], ...main, ...side.skip(1)]),
          ),
        ),
      ),
    );
  }

  static const _big = TextStyle(fontSize: 20, height: 1.6);

  List<Widget> _stepHelp(BuildContext context, LiveSession s) {
    final script = lessonScript(s.topic, s.script);
    final i = s.engine.index, full = s.level == 1;
    final q = Panel(
        title: 'السؤال الرئيسي',
        trailing: SpeakButton(s.text('q')),
        child: Text(s.text('q'), style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800, height: 1.5)));
    final words = Panel(
        title: 'كلمات تساعدني',
        child: Wrap(spacing: 8, runSpacing: 8, children: [for (final w in s.topic.keywords) Chip(label: Text(w, style: const TextStyle(fontSize: 17)))]));
    Widget say(String title, String text) =>
        Panel(title: title, trailing: SpeakButton(text), child: Text(text, style: _big));
    return switch (i) {
      0 => [if (full) say('جملة الترحيب', s.text('open')), q, if (!full) words],
      1 => [if (full) ...[say('وضعية الانطلاق', s.text('sit')), say('أقدّم الموضوع', s.text('text'))], words, q],
      2 => [q, if (full) words],
      3 => [q, _questions(context, script[3].$2, full ? 99 : 3), if (!full) words],
      4 => [
          q,
          if (full) say('أقارن بين رأيين', '${s.topic.s('op1')}\n${s.topic.s('op2')}'),
          _questions(context, s.topic.l('think'), 99),
        ],
      _ => [
          if (full) ...[say('استنتاج مقترح، ويمكنك قول غيره', s.text('con')), say('الخاتمة', s.text('end'))] else words,
          const Panel(title: 'تقييم سريع', child: Text('ماذا تعلّمنا اليوم؟ من غيّر رأيه؟ لماذا؟', style: _big)),
        ],
    };
  }

  /// Questions révélées une à une : l'élève écoute avant de passer à la suivante.
  Widget _questions(BuildContext context, List<String> all, int max) {
    final list = all.take(max).toList(), n = _opened.clamp(1, list.isEmpty ? 1 : list.length);
    return Panel(
      title: 'أسئلة إضافية ($n/${list.length})',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, x) in list.take(n).indexed)
          AnimatedOpacity(
              duration: const Duration(milliseconds: 300),
              opacity: i == n - 1 ? 1 : .55,
              child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('${i + 1}. $x',
                      style: _big.copyWith(fontWeight: i == n - 1 ? FontWeight.w800 : FontWeight.w400)))),
        if (n < list.length)
          Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.tonalIcon(
                  onPressed: () => setState(() => _opened = n + 1),
                  icon: const Icon(Icons.expand_more_rounded),
                  label: const Text('سؤال آخر'))),
      ]),
    );
  }

  Widget _phrases(BuildContext context) => Panel(
        title: 'عبارة تساعدني',
        child: Column(children: [
          AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: Text(Documents.manageLines[_phrase],
                  key: ValueKey(_phrase),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700))),
          TextButton.icon(
              onPressed: () => setState(() => _phrase = (_phrase + 1) % Documents.manageLines.length),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('عبارة أخرى')),
        ]),
      );

  Widget _people(BuildContext context, LiveSession s) {
    final c = s.counts;
    final list = [...s.participants]..sort((a, b) => (c[a.id] ?? 0).compareTo(c[b.id] ?? 0));
    return Panel(
      title: 'المشاركون',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('ابدأ بمن لم يتكلّم بعد. اضغط على الاسم بعد تدخّله.'),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final p in list)
            ActionChip(
                avatar: (c[p.id] ?? 0) > 0 ? const Icon(Icons.check, size: 18) : null,
                label: Text(p.name, style: const TextStyle(fontSize: 16)),
                onPressed: () => pickCard(context, ref, p))
        ]),
      ]),
    );
  }
}
