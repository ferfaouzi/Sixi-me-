import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/lang.dart';
import '../../core/providers.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../reports/documents.dart';

/// Évaluation d'après séance : elle n'interrompt jamais le déroulement.
class EvaluationPage extends ConsumerStatefulWidget {
  final int sessionId;
  const EvaluationPage({super.key, required this.sessionId});
  @override
  ConsumerState<EvaluationPage> createState() => _EvaluationPageState();
}

class _EvaluationPageState extends ConsumerState<EvaluationPage> {
  Map<String, Object?>? _session;
  Topic? _topic;
  List<Student> _students = [];
  Map<int, int> _talks = {};
  Map<(int, String), Map<String, Object?>> _done = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(repoProvider);
    final s = (await repo.sessionLog()).firstWhere((e) => e['id'] == widget.sessionId);
    final talks = <int, int>{};
    for (final i in await repo.interventions(widget.sessionId)) {
      talks.update(i['student_id'] as int, (v) => v + 1, ifAbsent: () => 1);
    }
    final absent = await repo.absentOn(s['class_id'] as int, (s['started_at'] as String).substring(0, 10));
    final students = (await repo.students(s['class_id'] as int)).where((x) => !absent.contains(x.id)).toList();
    final evals = await repo.evaluations(sessionId: widget.sessionId);
    final topic = await repo.topic(s['topic_id'] as int);
    if (!mounted) return;
    setState(() {
      _session = s;
      _topic = topic;
      _talks = talks;
      _done = {for (final e in evals) (e['student_id'] as int, e['grid'] as String): e};
      // Animateur d'abord, puis ceux qui ont le plus participé.
      _students = students
        ..sort((a, b) {
          if (a.id == s['animator_id']) return -1;
          if (b.id == s['animator_id']) return 1;
          return (talks[b.id] ?? 0).compareTo(talks[a.id] ?? 0);
        });
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = _session;
    if (s == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    return Scaffold(
      appBar: AppBar(title: Text(t('تقييم الحصّة', 'Évaluation'))),
      body: Body(max: 900, children: [
        Panel(
          title: s['title'] as String,
          trailing: TextButton.icon(
              onPressed: () async {
                final v = await askText(context, t('ملاحظة حول الحصّة', 'Note sur la séance'),
                    initial: s['note'] as String, lines: 3, allowEmpty: true);
                if (v != null) {
                  await ref.read(repoProvider).updateSession(widget.sessionId, {'note': v});
                  await _load();
                }
              },
              icon: const Icon(Icons.edit_note),
              label: Text(t('ملاحظة', 'Note'))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if ((s['note'] as String).isNotEmpty) Text(s['note'] as String),
            if (_topic != null) Text('${t('مؤشّر خاصّ بالموضوع', 'Indicateur du sujet')}: ${_topic!.s('crit')}'),
            Text(t('التقييم اختياري: يكفي تلميذان أو ثلاثة في كلّ حصّة.', 'Facultatif : deux ou trois élèves par séance suffisent.')),
          ]),
        ),
        for (final x in _students)
          Card(
            child: ListTile(
              leading: CircleAvatar(child: Icon(x.id == s['animator_id'] ? Icons.mic : Icons.person_outline)),
              title: Text(x.name),
              subtitle: Text(_subtitle(x, s)),
              trailing: IconButton(
                  tooltip: t('منح وسام', 'Attribuer un badge'),
                  icon: const Icon(Icons.star_outline_rounded),
                  onPressed: () => awardDialog(context, ref, x, sessionId: widget.sessionId)),
              onTap: () async {
                final grid = x.id == s['animator_id'] ? 'animator' : 'participant';
                await go(context, GradePage(sessionId: widget.sessionId, student: x, grid: grid, existing: _done[(x.id, grid)]));
                await _load();
              },
            ),
          ),
      ]),
    );
  }

  String _subtitle(Student x, Map<String, Object?> s) {
    final grid = x.id == s['animator_id'] ? 'animator' : 'participant', e = _done[(x.id, grid)];
    return [
      grid == 'animator' ? t('المنشّط', 'Animateur') : '${t('تدخّلات', 'Interventions')}: ${_talks[x.id] ?? 0}',
      if (e != null)
        '${t(qualitativeAr[e['quality'] as int], qualitativeFr[e['quality'] as int])} (${points(e['total'] as num)}/${points(e['out_of'] as num)})',
    ].join(' • ');
  }
}

class GradePage extends ConsumerStatefulWidget {
  final int sessionId;
  final Student student;
  final String grid;
  final Map<String, Object?>? existing;
  const GradePage({super.key, required this.sessionId, required this.student, required this.grid, this.existing});
  @override
  ConsumerState<GradePage> createState() => _GradePageState();
}

class _GradePageState extends ConsumerState<GradePage> {
  List<Map<String, dynamic>>? _scores;
  int? _quality;
  late final _note = TextEditingController(text: (widget.existing?['note'] ?? '') as String);

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _scores = (jsonDecode(e['scores'] as String) as List).cast<Map<String, dynamic>>();
      _quality = e['quality'] as int;
    } else {
      ref.read(repoProvider).criteria(widget.grid).then((c) {
        if (mounted) {
          setState(() => _scores = [
                for (final x in c) {'label': x.label, 'points': (x.max / 2).floorToDouble(), 'max': x.max, 'coef': x.coef}
              ]);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sc = _scores;
    if (sc == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    double sum(String k) => sc.fold(0.0, (a, m) => a + (m[k] as num) * (m['coef'] as num));
    final total = sum('points'), out = sum('max');
    final auto = qualitativeIndex(out == 0 ? 0 : total / out), q = _quality ?? auto;
    return Scaffold(
      appBar: AppBar(title: Text(widget.student.name)),
      body: Body(max: 720, children: [
        for (final m in sc)
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text(m['label'] as String, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
                Text('${points(m['points'] as num)} / ${points(m['max'] as num)}',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ]),
              Slider(
                  value: (m['points'] as num).toDouble(),
                  max: (m['max'] as num).toDouble(),
                  divisions: ((m['max'] as num) * 2).round().clamp(1, 100),
                  onChanged: (v) => setState(() {
                        m['points'] = v;
                        _quality = null;
                      })),
            ]),
          ),
        Panel(
          title: '${t('المجموع', 'Total')}: ${points(total)} / ${points(out)}',
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (var i = 0; i < 5; i++)
              ChoiceChip(
                  label: Text(t(qualitativeAr[i], qualitativeFr[i])),
                  selected: q == i,
                  onSelected: (_) => setState(() => _quality = i))
          ]),
        ),
        TextField(
            controller: _note,
            minLines: 2,
            maxLines: 5,
            decoration: InputDecoration(labelText: t('ملاحظة خاصّة (لا تظهر للتلاميذ)', 'Note privée (non visible des élèves)'))),
        FilledButton.icon(
            onPressed: () async {
              await ref.read(repoProvider).saveEvaluation(
                  sessionId: widget.sessionId,
                  studentId: widget.student.id,
                  grid: widget.grid,
                  scores: sc,
                  quality: q,
                  note: _note.text.trim());
              if (context.mounted) Navigator.pop(context);
            },
            icon: const Icon(Icons.check),
            label: Text(t('حفظ التقييم', "Enregistrer l'évaluation"))),
      ]),
    );
  }
}

Future<void> awardDialog(BuildContext context, WidgetRef ref, Student x, {int? sessionId}) async {
  final b = await showDialog<BadgeDef>(
      context: context,
      builder: (c) => SimpleDialog(title: Text('${t('وسام تشجيع لـ', 'Badge pour ')}${x.name}'), children: [
            for (final b in badgeDefs)
              SimpleDialogOption(
                  onPressed: () => Navigator.pop(c, b),
                  child: Row(children: [Art(b.image, size: 32), const SizedBox(width: 12), Text('⭐ ${t(b.ar, b.fr)}')])),
          ]));
  if (b == null) return;
  await ref.read(repoProvider).awardBadge(x.id, b.id, sessionId: sessionId);
  if (context.mounted) toast(context, '⭐ ${t(b.ar, b.fr)} – ${x.name}');
}

/// Critères, barème et coefficients, modifiables par l'enseignante.
class CriteriaPage extends ConsumerStatefulWidget {
  const CriteriaPage({super.key});
  @override
  ConsumerState<CriteriaPage> createState() => _CriteriaPageState();
}

class _Row {
  final TextEditingController label, max, coef;
  _Row(String l, num m, num c)
      : label = TextEditingController(text: l),
        max = TextEditingController(text: points(m)),
        coef = TextEditingController(text: points(c));
}

class _CriteriaPageState extends ConsumerState<CriteriaPage> {
  String _grid = 'animator';
  List<_Row>? _rows;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final c = await ref.read(repoProvider).criteria(_grid);
    if (mounted) setState(() => _rows = [for (final x in c) _Row(x.label, x.max, x.coef)]);
  }

  double? _num(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.'));

  Future<void> _save() async {
    final out = <(String, double, double)>[];
    for (final r in _rows!) {
      final m = _num(r.max), k = _num(r.coef);
      if (r.label.text.trim().isEmpty || m == null || k == null || m <= 0 || k <= 0) {
        return toast(context, t('كلّ معيار يحتاج إلى اسم ونقاط وضارب أكبر من صفر.', 'Chaque critère : un nom, des points et un coefficient positifs.'));
      }
      out.add((r.label.text, m, k));
    }
    if (out.isEmpty) return toast(context, t('أضيفي معيارًا واحدًا على الأقلّ.', 'Ajoutez au moins un critère.'));
    await ref.read(repoProvider).saveCriteria(_grid, out);
    if (mounted) toast(context, t('حُفظت الشبكة', 'Grille enregistrée'));
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final total = rows?.fold(0.0, (a, r) => a + (_num(r.max) ?? 0) * (_num(r.coef) ?? 0)) ?? 0;
    return Scaffold(
      appBar: AppBar(title: Text(t('شبكات التقييم', "Grilles d'évaluation"))),
      body: Body(max: 800, children: [
        SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'animator', label: Text(t('تقييم المنشّط', 'Animateur'))),
              ButtonSegment(value: 'participant', label: Text(t('تقييم المشارك', 'Participant'))),
            ],
            selected: {_grid},
            onSelectionChanged: (v) {
              _grid = v.first;
              _load();
            }),
        Text(t('شبكة استئناسية وليست رسمية: عدّليها حسب معاييرك.', 'Grille indicative, non officielle : adaptez-la à vos critères.')),
        for (final r in rows ?? <_Row>[])
          Row(key: ObjectKey(r), children: [
            Expanded(flex: 5, child: TextField(controller: r.label, decoration: InputDecoration(labelText: t('المعيار', 'Critère')))),
            const SizedBox(width: 8),
            Expanded(
                flex: 2,
                child: TextField(
                    controller: r.max,
                    onChanged: (_) => setState(() {}),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: t('النقاط', 'Points')))),
            const SizedBox(width: 8),
            Expanded(
                flex: 2,
                child: TextField(
                    controller: r.coef,
                    onChanged: (_) => setState(() {}),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: t('الضارب', 'Coef.')))),
            IconButton(
                tooltip: t('حذف', 'Supprimer'),
                onPressed: () => setState(() => rows!.remove(r)),
                icon: const Icon(Icons.delete_outline)),
          ]),
        Text('${t('المجموع', 'Total')}: ${points(total)}', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
        Wrap(spacing: 10, runSpacing: 10, children: [
          FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check), label: Text(t('حفظ', 'Enregistrer'))),
          OutlinedButton.icon(
              onPressed: () => setState(() => rows?.add(_Row('', 2, 1))),
              icon: const Icon(Icons.add),
              label: Text(t('معيار جديد', 'Nouveau critère'))),
          TextButton(
              onPressed: () async {
                if (await confirm(context, t('استرجاع الشبكة الأصلية؟', 'Rétablir la grille initiale ?'), '')) {
                  await ref.read(repoProvider).resetCriteria(_grid);
                  await _load();
                }
              },
              child: Text(t('الشبكة الأصلية', 'Grille initiale'))),
        ]),
      ]),
    );
  }
}
