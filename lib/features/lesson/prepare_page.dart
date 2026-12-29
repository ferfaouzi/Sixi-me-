import 'dart:convert';
import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/arabic.dart';
import '../../core/lang.dart';
import '../../core/providers.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../classes/classes_page.dart';
import '../reports/documents.dart';
import '../reports/output.dart';
import '../topics/topics_page.dart';
import 'session_controller.dart';
import 'session_page.dart';
import 'turns.dart';

/// Propose un sujet pas encore traité par la classe, de difficulté adaptée au niveau d'animation.
Topic? suggestTopic(List<Topic> all, Set<int> done, int level, Random rnd) {
  final fresh = all.where((t) => !done.contains(t.id)).toList();
  final pool = fresh.isEmpty ? all : fresh;
  if (pool.isEmpty) return null;
  final fit = pool.where((t) => t.difficulty == level).toList();
  final from = fit.isEmpty ? pool : fit;
  return from[rnd.nextInt(from.length)];
}

/// Champs du scénario que l'enseignante peut réécrire pour cette séance.
const scriptKeys = ['open', 'sit', 'text', 'q', 'sub', 'fol', 'sol', 'con', 'end'];
Map<String, dynamic> defaultScript(Topic t) => {for (final k in scriptKeys) k: t.s(k), 'note': ''};

/// « حضّرلي حصة الغد » : une pression prépare tout, l'enseignante ajuste, imprime ou démarre.
class PreparePage extends ConsumerStatefulWidget {
  final Topic? topic;
  final Map<String, Object?>? plan;

  /// true : séance de demain ; false : séance immédiate.
  final bool tomorrow;
  const PreparePage({super.key, this.topic, this.plan, this.tomorrow = true});
  @override
  ConsumerState<PreparePage> createState() => _PreparePageState();
}

class _PreparePageState extends ConsumerState<PreparePage> {
  final _rnd = Random();
  Topic? _topic;
  SchoolClass? _class;
  List<SchoolClass> _classes = [];
  List<Student> _students = [];
  Student? _animator;
  int _level = 1;
  late DateTime _day;
  int? _planId;
  bool _ready = false, _dirty = true;
  final _ctl = {for (final k in [...scriptKeys, 'note']) k: TextEditingController()};

  @override
  void initState() {
    super.initState();
    final now = ref.read(clockProvider)();
    _day = widget.tomorrow ? DateTime(now.year, now.month, now.day + 1) : DateTime(now.year, now.month, now.day);
    _init();
  }

  Future<void> _init() async {
    final repo = ref.read(repoProvider);
    _classes = await repo.classes();
    final p = widget.plan;
    if (p != null) {
      _planId = p['id'] as int;
      _dirty = false;
      _day = DateTime.parse(p['day'] as String);
      _topic = await repo.topic(p['topic_id'] as int);
      _class = _classes.where((c) => c.id == p['class_id']).firstOrNull;
      _students = _class == null ? [] : await repo.students(_class!.id);
      _animator = _students.where((s) => s.id == p['animator_id']).firstOrNull;
      _level = p['level'] as int;
      _fill(jsonDecode(p['script'] as String) as Map<String, dynamic>);
    } else {
      final pref = ref.read(settingsProvider).classId;
      _class = _classes.where((c) => c.id == pref).firstOrNull ?? _classes.firstOrNull;
      _topic = widget.topic;
      await _loadClass();
      if (_topic == null) {
        await _suggest();
      } else {
        _fill(defaultScript(_topic!));
      }
    }
    if (mounted) setState(() => _ready = true);
  }

  /// Élèves de la classe et prochain animateur selon l'ordre équitable.
  Future<void> _loadClass() async {
    final repo = ref.read(repoProvider);
    _students = _class == null ? [] : await repo.students(_class!.id);
    if (_class == null) {
      _animator = null;
      return;
    }
    final absent = await repo.absentOn(_class!.id, dateStr(_day));
    _setAnimator(fairOrder(_students, await repo.turnHistory(_class!.id), absent).firstOrNull);
  }

  void _setAnimator(Student? s) {
    _animator = s;
    if (s != null) _level = s.animatorLevel;
  }

  Future<void> _suggest() async {
    final repo = ref.read(repoProvider);
    final done = {for (final s in await repo.sessionLog(classId: _class?.id)) s['topic_id'] as int, ?_topic?.id};
    _topic = suggestTopic(await repo.topics(), done, _level, _rnd);
    if (_topic != null) _fill(defaultScript(_topic!));
  }

  void _fill(Map<String, dynamic> m) => _ctl.forEach((k, c) => c.text = (m[k] ?? _topic?.s(k) ?? '') as String);
  Map<String, dynamic> get _script => {for (final e in _ctl.entries) e.key: e.value.text.trim()};
  void _touch(VoidCallback f) => setState(() {
        f();
        _dirty = true;
      });

  Future<void> _save() async {
    _planId = await ref.read(repoProvider).savePlan(
        id: _planId,
        classId: _class?.id,
        topicId: _topic!.id,
        animatorId: _animator?.id,
        day: dateStr(_day),
        level: _level,
        script: _script);
    if (mounted) {
      setState(() => _dirty = false);
      toast(context, t('حُفظ التحضير', 'Préparation enregistrée'));
    }
  }

  Future<void> _print() => outputPdf(context, ref, 'seance_${_topic!.id}_${dateStr(_day)}.pdf', () async {
        final repo = ref.read(repoProvider);
        return Documents.lessonPack(
            topic: _topic!,
            day: dateStr(_day),
            className: _class?.name,
            animator: _animator?.name,
            level: _level,
            script: _script,
            animatorGrid: await repo.criteria('animator'),
            participantGrid: await repo.criteria('participant'),
            students: [for (final s in _students) if (s.id != _animator?.id) s.name],
            photo: await loadPhoto(_topic!.photo));
      });

  Future<void> _start() async {
    if (ref.read(sessionProvider) != null &&
        !await confirm(context, t('توجد حصّة جارية', 'Une séance est en cours'),
            t('هل نوقفها ونبدأ هذه الحصّة؟', 'L’arrêter et démarrer celle-ci ?'))) {
      return;
    }
    if (_dirty && _planId != null) await _save();
    await ref.read(sessionProvider.notifier).begin(
        topic: _topic!, classId: _class?.id, animator: _animator, planId: _planId, level: _level, script: _script);
    if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const SessionPage()));
  }

  @override
  Widget build(BuildContext context) {
    final topic = _topic;
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.tomorrow ? t('حضّرلي حصة الغد', 'Prépare la séance de demain') : t('حصّة جديدة', 'Nouvelle séance'))),
      body: !_ready
          ? const Center(child: CircularProgressIndicator())
          : Body(max: 900, children: [
              if (_classes.isEmpty)
                Panel(
                    title: t('لا يوجد قسم بعد', 'Aucune classe'),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(t('يمكن بدء الحصّة دون قسم، لكن لن تُسجّل الأدوار والتقييمات.',
                          'La séance peut démarrer sans classe, mais ni les tours ni les évaluations ne seront enregistrés.')),
                      TextButton(
                          onPressed: () async {
                            await go(context, const ClassesPage());
                            await _init();
                          },
                          child: Text(t('إنشاء قسم', 'Créer une classe'))),
                    ])),
              Panel(
                title: t('الموضوع', 'Sujet'),
                trailing: Wrap(children: [
                  TextButton.icon(
                      onPressed: () async {
                        await _suggest();
                        _touch(() {});
                      },
                      icon: const Icon(Icons.auto_awesome_outlined),
                      label: Text(t('اقترح غيره', 'Autre proposition'))),
                  TextButton.icon(
                      onPressed: () => go(
                          context,
                          TopicsPage(
                              title: t('اختاري موضوعًا', 'Choisir un sujet'),
                              onPick: (c, x) {
                                Navigator.pop(c);
                                _touch(() {
                                  _topic = x;
                                  _fill(defaultScript(x));
                                });
                              })),
                      icon: const Icon(Icons.list_rounded),
                      label: Text(t('اختيار', 'Choisir'))),
                ]),
                child: topic == null
                    ? Text(t('لم يُختر موضوع', 'Aucun sujet'))
                    : Ar(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Scene(topic, height: 110),
                        const SizedBox(height: 10),
                        Text(topic.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                        Text('${categoryOf(topic.cat).ar} • ${difficultyAr[topic.difficulty]}'),
                      ])),
              ),
              Panel(
                title: t('القسم والمنشّط', 'Classe et animateur'),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (_classes.isNotEmpty)
                    DropdownButtonFormField<int>(
                        isExpanded: true,
                        initialValue: _class?.id,
                        decoration: InputDecoration(labelText: t('القسم', 'Classe')),
                        items: [for (final c in _classes) DropdownMenuItem(value: c.id, child: Text(c.name))],
                        onChanged: (v) async {
                          _class = _classes.firstWhere((c) => c.id == v);
                          await _loadClass();
                          _touch(() {});
                        }),
                  if (_students.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                        isExpanded: true,
                        key: ValueKey('anim${_animator?.id}'),
                        initialValue: _animator?.id,
                        decoration: InputDecoration(
                            labelText: t('المنشّط', 'Animateur'),
                            helperText: t('مقترح حسب الدور العادل، ويمكن تغييره', 'Proposé selon un tour équitable, modifiable')),
                        items: [for (final s in _students) DropdownMenuItem(value: s.id, child: Text(s.name))],
                        onChanged: (v) => _touch(() => _setAnimator(_students.firstWhere((s) => s.id == v)))),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                          onPressed: () async {
                            final repo = ref.read(repoProvider);
                            final s = fairDraw(_students, await repo.turnHistory(_class!.id),
                                await repo.absentOn(_class!.id, dateStr(_day)), _rnd);
                            _touch(() => _setAnimator(s));
                          },
                          icon: const Icon(Icons.casino_outlined),
                          label: Text(t('قرعة', 'Tirage au sort'))),
                    ),
                  ],
                  Text(t('مستوى المساعدة', "Niveau d'aide")),
                  const SizedBox(height: 6),
                  LevelPicker(value: _level, onChanged: (v) => _touch(() => _level = v)),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                      onPressed: () async {
                        final d = await showDatePicker(
                            context: context,
                            initialDate: _day,
                            firstDate: _day.subtract(const Duration(days: 30)),
                            lastDate: _day.add(const Duration(days: 365)));
                        if (d != null) _touch(() => _day = d);
                      },
                      icon: const Icon(Icons.calendar_month_outlined),
                      label: Text('${t('تاريخ الحصّة', 'Date')}: ${dateStr(_day)}')),
                ]),
              ),
              if (topic != null)
                Card(
                  child: ExpansionTile(
                    initiallyExpanded: widget.tomorrow,
                    title: Text(t('السيناريو الكامل (قابل للتعديل)', 'Scénario complet (modifiable)'),
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    childrenPadding: const EdgeInsets.all(14),
                    children: [
                      for (final k in [...scriptKeys, 'note'])
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Ar(
                              child: TextField(
                                  controller: _ctl[k],
                                  minLines: 1,
                                  maxLines: 8,
                                  onChanged: (_) => _dirty = true,
                                  decoration: InputDecoration(
                                      labelText: k == 'note'
                                          ? t('ملاحظاتي', 'Mes notes')
                                          : topicFields.firstWhere((f) => f.key == k).ar))),
                        ),
                    ],
                  ),
                ),
              if (topic != null)
                Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
                  FilledButton.icon(
                      onPressed: _start,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(t('ابدئي الحصّة الآن', 'Démarrer maintenant'))),
                  OutlinedButton.icon(
                      onPressed: _save,
                      icon: const Icon(Icons.save_outlined),
                      label: Text(t('حفظ التحضير', 'Enregistrer'))),
                  OutlinedButton.icon(
                      onPressed: _print,
                      icon: const Icon(Icons.print_outlined),
                      label: Text(t('طباعة كلّ شيء', 'Tout imprimer'))),
                ]),
            ]),
    );
  }
}

class LevelPicker extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;
  const LevelPicker({super.key, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final l in [1, 2, 3])
          ChoiceChip(
              label: Text('$l – ${t(animatorLevelAr[l]!, animatorLevelFr[l]!)}'),
              selected: value == l,
              onSelected: (_) => onChanged(l))
      ]);
}

/// Séances préparées.
class PlansPage extends ConsumerWidget {
  const PlansPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(tickProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t('الحصص المبرمجة', 'Séances planifiées'))),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: () => go(context, const PreparePage()), icon: const Icon(Icons.add), label: Text(t('تحضير حصّة', 'Préparer'))),
      body: FutureBuilder(
        future: ref.read(repoProvider).plans(),
        builder: (c, s) {
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          if (s.data!.isEmpty) return Empty(t('لا توجد حصص مبرمجة.', 'Aucune séance planifiée.'), image: 'spiral-calendar');
          return Body(children: [
            for (final p in s.data!)
              Card(
                child: ListTile(
                  leading: Icon(p['done'] == 1 ? Icons.check_circle : Icons.event_note_outlined),
                  title: Text(p['title'] as String),
                  subtitle: Text([p['day'], p['class_name'], p['animator']].whereType<String>().join(' • ')),
                  onTap: () => go(context, PreparePage(plan: p)),
                  trailing: IconButton(
                      tooltip: t('حذف', 'Supprimer'),
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => ref.read(repoProvider).deletePlan(p['id'] as int)),
                ),
              )
          ]);
        },
      ),
    );
  }
}
