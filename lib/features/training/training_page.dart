import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/lang.dart';
import '../../core/providers.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../animator/animator_page.dart';
import '../lesson/session_controller.dart';
import '../timer/session_engine.dart';
import '../topics/topics_page.dart';
import '../voice/voice_service.dart';

/// Entraînement avant la séance, étape par étape. Aucune récitation imposée, aucune note.
class TrainingPage extends ConsumerStatefulWidget {
  final Topic topic;
  const TrainingPage(this.topic, {super.key});
  @override
  ConsumerState<TrainingPage> createState() => _TrainingPageState();
}

class _TrainingPageState extends ConsumerState<TrainingPage> {
  int _step = 0;
  int _talk = 0;
  Topic get x => widget.topic;

  /// Interventions simulées, tirées des avis et arguments de la fiche.
  late final List<(String, String)> _sim = [
    ('تلميذة متحمّسة', x.s('op1')),
    ('تلميذ مخالف', x.s('op2')),
    for (final a in x.args.take(2)) ('زميل', a.$1),
    ('تلميذ خجول', 'أنا… لا أعرف ماذا أقول.'),
    ('تلميذ يقاطع', 'أنا أنا! أريد أن أتكلّم مرّة أخرى!'),
  ].where((e) => e.$2.isNotEmpty).toList()
    ..shuffle(Random(x.id));

  static const _titles = [
    'أكتشف الموضوع',
    'أستمع إلى الكلمات الصعبة',
    'أفهم الأسئلة',
    'أتدرّب على الترحيب',
    'أردّ على تدخّلات زملائي',
    'أتدرّب على الخاتمة',
    'محاكاة حصّة كاملة',
  ];

  Future<void> _simulate(int minutes) async {
    final live = ref.read(sessionProvider);
    if (live?.id != null) return toast(context, 'توجد حصّة حقيقية جارية. أنهها أوّلًا.');
    await ref.read(sessionProvider.notifier).begin(
        topic: x,
        practice: true,
        planned: [for (final s in lessonSteps) s.seconds * minutes ~/ 15]);
    if (!mounted) return;
    await go(context, const AnimatorPage());
    // La simulation ne laisse aucune trace.
    if (ref.read(sessionProvider)?.id == null) await ref.read(sessionProvider.notifier).abort();
    if (mounted) toast(context, 'أحسنت! كلّ تدريب يجعلك أكثر ثقة.');
  }

  @override
  Widget build(BuildContext context) => Ar(
        child: Scaffold(
          appBar: AppBar(title: Text('أتدرّب: ${x.title}')),
          body: Body(max: 820, children: [
            Row(children: [
              for (var i = 0; i < _titles.length; i++)
                Expanded(
                    child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: LinearProgressIndicator(
                            value: i < _step ? 1 : i == _step ? .5 : 0, minHeight: 8, borderRadius: BorderRadius.circular(6)))),
            ]),
            Text('${_step + 1}. ${_titles[_step]}', style: const TextStyle(fontFamily: 'Lalezar', fontSize: 28)),
            ..._content(),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              OutlinedButton(onPressed: _step == 0 ? null : () => setState(() => _step--), child: const Text('السابق')),
              if (_step < _titles.length - 1)
                FilledButton(onPressed: () => setState(() => _step++), child: const Text('التالي')),
            ]),
          ]),
        ),
      );

  Widget _p(String title, String text) => Panel(
      title: title, trailing: SpeakButton(text, slowToo: true), child: Text(text, style: const TextStyle(fontSize: 19, height: 1.6)));

  List<Widget> _content() => switch (_step) {
        0 => [Scene(x, height: 140), _p('وضعية الانطلاق', x.s('sit')), _p('نص قصير', x.s('text'))],
        1 => [
            Panel(
                child: Column(children: [
              for (final w in x.words)
                ListTile(
                    title: Text(w.$1, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                    subtitle: Text(w.$2, style: const TextStyle(fontSize: 17)),
                    trailing: SpeakButton(w.$1, slowToo: true))
            ])),
            const Text('استمع، ثم استعمل كلّ كلمة في جملة من عندك.', style: TextStyle(fontSize: 17)),
          ],
        2 => [
            _p('السؤال الرئيسي', x.s('q')),
            Panel(title: 'أسئلة أخرى', child: bulletList([...x.l('sub'), ...x.l('fol')], size: 18)),
            const Text('هل يمكنك قول السؤال نفسه بكلماتك أنت؟', style: TextStyle(fontSize: 17)),
          ],
        3 => [
            _p('مثال للاستئناس', x.s('open')),
            const Text('لا تحفظ النصّ. رحّب بزملائك بطريقتك الخاصّة.', style: TextStyle(fontSize: 17)),
            SpeakTrainer(key: const ValueKey('open'), keywords: [x.title, ...x.keywords]),
          ],
        4 => [
            Panel(
              title: '${_sim[_talk % _sim.length].$1} يقول:',
              trailing: SpeakButton(_sim[_talk % _sim.length].$2),
              child: Text('«${_sim[_talk % _sim.length].$2}»', style: const TextStyle(fontSize: 21, height: 1.5)),
            ),
            const Text('ماذا تقول له بصفتك منشّطًا؟ اشكره، ثم اسأله أو أعط الكلمة لغيره.', style: TextStyle(fontSize: 17)),
            SpeakTrainer(key: ValueKey('sim$_talk'), keywords: x.keywords),
            OutlinedButton.icon(
                onPressed: () => setState(() => _talk++),
                icon: const Icon(Icons.record_voice_over_outlined),
                label: const Text('تدخّل آخر')),
          ],
        5 => [
            _p('استنتاج مقترح', x.s('con')),
            const Text('لخّص بكلماتك: ماذا قلنا؟ ماذا استنتجنا؟ ثم اشكر زملاءك.', style: TextStyle(fontSize: 17)),
            SpeakTrainer(key: const ValueKey('end'), keywords: x.keywords),
          ],
        _ => [
            const Text('اختر مدّة المحاكاة. ستمرّ المراحل الستّ آليًا.', style: TextStyle(fontSize: 18)),
            TileGrid(children: [
              for (final (m, l) in [(5, 'قصيرة'), (10, 'متوسّطة'), (15, 'كاملة')])
                Tile(title: '$m دقائق'.replaceFirst('15 دقائق', '15 دقيقة'), subtitle: 'محاكاة $l', image: 'stopwatch', color: const Color(0xFF1698A5), onTap: () => _simulate(m)),
            ]),
          ],
      };
}

/// Micro facultatif : transcription et encouragement. Rien n'est enregistré.
class SpeakTrainer extends ConsumerStatefulWidget {
  final List<String> keywords;
  const SpeakTrainer({super.key, this.keywords = const []});
  @override
  ConsumerState<SpeakTrainer> createState() => _SpeakTrainerState();
}

class _SpeakTrainerState extends ConsumerState<SpeakTrainer> {
  bool _on = false;
  String _heard = '', _reply = '', _info = '';
  late final VoiceEngine _voice = ref.read(voiceProvider);

  Future<void> _listen() async {
    if (_on) {
      await _voice.stopListening();
      if (mounted) setState(() => _on = false);
      return;
    }
    await _voice.stopSpeaking();
    final MicStatus st;
    try {
      st = await _voice.prepareMic();
    } catch (_) {
      if (mounted) setState(() => _info = micMessage(MicStatus.noEngine));
      return;
    }
    if (!mounted) return;
    if (st != MicStatus.ok) return setState(() => _info = micMessage(st));
    final local = ref.read(settingsProvider).sttOnDevice;
    setState(() {
      _on = true;
      _heard = _reply = _info = '';
    });
    void fail(String code) {
      if (mounted) {
        setState(() {
          _on = false;
          _info = sttErrorMessage(code, local);
        });
      }
    }

    try {
      await _voice.listen(
          onDevice: local,
          onText: (s, done) {
            if (!mounted) return;
            setState(() {
              _heard = s;
              if (done) {
                _on = false;
                _reply = encourage(s, keywords: widget.keywords);
              }
            });
          },
          onError: fail);
    } catch (e) {
      fail('$e');
    }
  }

  @override
  void dispose() {
    _voice.stopListening().ignore();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 10, children: [
            FilledButton.icon(
                onPressed: _listen,
                icon: Icon(_on ? Icons.stop_rounded : Icons.mic_rounded),
                label: Text(_on ? 'أنهيت الكلام' : 'تكلّم')),
            OutlinedButton.icon(
                onPressed: () => setState(() => _reply = 'رائع! هل نظرت إلى زملائك وتكلّمت بصوت مسموع؟ أعد المحاولة إن أردت.'),
                icon: const Icon(Icons.check_rounded),
                label: const Text('تكلّمت')),
          ]),
          if (_on) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
          if (_heard.isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 12), child: Text('سمعت: «$_heard»', style: const TextStyle(fontSize: 18))),
          if (_reply.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Row(children: [
                  const Art('glowing-star', size: 36),
                  const SizedBox(width: 10),
                  Expanded(child: Text(_reply, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
                ])),
          if (_info.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_info, style: const TextStyle(fontSize: 15))),
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
                ref.watch(settingsProvider).sttOnDevice
                    ? 'لا يُسجّل صوتك. قد تخطئ الآلة في فهم الكلمات، وهذا ليس تقييمًا.'
                    : 'التعرّف على الكلام عبر الإنترنت مفعّل من طرف المعلّمة. لا يُحفظ صوتك في التطبيق.',
                style: const TextStyle(fontSize: 13)),
          ),
        ]),
      );
}

/// Choix du sujet d'entraînement.
class TrainingPicker extends StatelessWidget {
  const TrainingPicker({super.key});
  @override
  Widget build(BuildContext context) => TopicsPage(
      title: t('أختار موضوع التدريب', "Sujet d'entraînement"), onPick: (c, x) => go(c, TrainingPage(x)));
}
