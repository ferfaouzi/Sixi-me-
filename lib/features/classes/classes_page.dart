import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/arabic.dart';
import '../../core/lang.dart';
import '../../core/platform.dart';
import '../../core/providers.dart';
import '../../core/ui.dart';
import '../../data/repository.dart';
import '../../data/tabular.dart';
import '../../models/models.dart';
import '../evaluation/evaluation_page.dart';
import '../lesson/prepare_page.dart';
import '../lesson/turns.dart';
import '../reports/documents.dart';
import '../reports/output.dart';
import 'demo_class.dart';

class ClassesPage extends ConsumerWidget {
  const ClassesPage({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final name = await askText(context, t('اسم القسم (مثال: السادسة أ)', 'Nom de la classe (ex. السادسة أ)'));
    if (name == null) return;
    final now = DateTime.now(), y = now.month >= 8 ? now.year : now.year - 1;
    try {
      final id = await ref.read(repoProvider).addClass(name, '$y-${y + 1}');
      await ref.read(settingsProvider.notifier).set('class_id', id);
      if (context.mounted) await go(context, ClassPage(id));
    } catch (_) {
      if (context.mounted) toast(context, t('يوجد قسم بهذا الاسم.', 'Cette classe existe déjà.'));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(title: Text(t('الأقسام والتلاميذ', 'Classes et élèves'))),
        floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _add(context, ref), icon: const Icon(Icons.add), label: Text(t('قسم جديد', 'Nouvelle classe'))),
        body: Async(ref.watch(classesProvider), (list) {
          final demo = OutlinedButton.icon(
              onPressed: () async {
                final id = await createDemoClass(ref.read(repoProvider));
                if (context.mounted) await go(context, ClassPage(id));
              },
              icon: const Icon(Icons.science_outlined),
              label: Text(t('تجربة بقسم خيالي (35 تلميذًا)', 'Essayer avec une classe fictive (35 élèves)')));
          if (list.isEmpty) {
            return Empty(t('أنشئي قسمك الأوّل، ثم أضيفي التلاميذ أو استوردي القائمة.', 'Créez votre première classe, puis ajoutez ou importez les élèves.'),
                image: 'school', action: demo);
          }
          return Body(children: [
            for (final c in list)
              Card(
                child: ListTile(
                  leading: Art(c.demo ? 'test-tube' : 'school', size: 40),
                  title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text([
                    if (c.year.isNotEmpty) c.year,
                    '${ref.watch(studentsProvider(c.id)).value?.length ?? 0} ${t('تلميذ', 'élèves')}'
                  ].join(' • ')),
                  onTap: () => go(context, ClassPage(c.id)),
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) async {
                      final repo = ref.read(repoProvider);
                      if (v == 'ren') {
                        final n = await askText(context, t('اسم القسم', 'Nom de la classe'), initial: c.name);
                        if (n != null) await repo.renameClass(c.id, n, c.year);
                      } else if (await confirm(context, t('حذف القسم؟', 'Supprimer la classe ?'),
                          t('يُحذف التلاميذ والحصص والتقييمات نهائيًا.', 'Élèves, séances et évaluations seront définitivement supprimés.'),
                          danger: true)) {
                        await repo.deleteClass(c.id);
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'ren', child: Text(t('تغيير الاسم', 'Renommer'))),
                      PopupMenuItem(value: 'del', child: Text(t('حذف', 'Supprimer'))),
                    ],
                  ),
                ),
              ),
            if (!list.any((c) => c.demo)) demo,
          ]);
        }),
      );
}

class ClassPage extends ConsumerWidget {
  final int id;
  const ClassPage(this.id, {super.key});

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    try {
      final f = await ref.read(filesProvider).pick(['csv', 'txt', 'xlsx']);
      if (f == null || !context.mounted) return;
      final names = extractNames(readTable(f.name, f.bytes));
      if (names.isEmpty) {
        return toast(context, t('لم نجد أسماء في الملفّ.', 'Aucun nom trouvé dans le fichier.'));
      }
      final ok = await confirm(
          context,
          t('استيراد ${names.length} اسمًا؟', 'Importer ${names.length} noms ?'),
          names.take(8).join('\n') + (names.length > 8 ? '\n…' : ''));
      if (!ok) return;
      final r = await ref.read(repoProvider).addStudents(id, names);
      if (context.mounted) {
        toast(context, t('أُضيف ${r.added}، وتُجوهل ${r.duplicates} مكرّر.', '${r.added} ajoutés, ${r.duplicates} doublons ignorés.'));
      }
    } catch (_) {
      if (context.mounted) {
        toast(context, t('ملفّ غير صالح. استعملي CSV أو XLSX.', 'Fichier non valide. Utilisez CSV ou XLSX.'));
      }
    }
  }

  Future<void> _export(BuildContext context, WidgetRef ref, SchoolClass c, String kind) async {
    final repo = ref.read(repoProvider), day = dateStr(ref.read(clockProvider)());
    if (kind == 'pdf') {
      return outputPdf(context, ref, 'classe_$id.pdf', () async => Documents.classReport(
          className: c.name, day: day, summary: await repo.classSummary(id), sessions: await repo.sessionLog(classId: id)));
    }
    return outputFile(context, ref, 'classe_$id.$kind', kind == 'xlsx' ? mimeXlsx : mimeCsv, () async {
      final sheets = await classSheets(repo, id);
      return kind == 'xlsx' ? toXlsx(sheets) : toCsv(sheets.values.first);
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(classesProvider).value?.where((e) => e.id == id).firstOrNull;
    final absent = ref.watch(absentProvider(id)).value ?? {};
    if (c == null) return Scaffold(appBar: AppBar(), body: const SizedBox());
    final repo = ref.read(repoProvider), day = dateStr(ref.read(clockProvider)());
    return Scaffold(
      appBar: AppBar(title: Text(c.name), actions: [
        PopupMenuButton<String>(
          tooltip: t('تصدير', 'Exporter'),
          icon: const Icon(Icons.ios_share_rounded),
          onSelected: (v) => _export(context, ref, c, v),
          itemBuilder: (_) => [
            PopupMenuItem(value: 'pdf', child: Text(t('تقرير PDF', 'Rapport PDF'))),
            PopupMenuItem(value: 'xlsx', child: Text(t('نتائج Excel', 'Résultats Excel'))),
            PopupMenuItem(value: 'csv', child: Text(t('نتائج CSV', 'Résultats CSV'))),
          ],
        ),
      ]),
      body: Async(ref.watch(studentsProvider(id)), (students) => Body(children: [
            NextAnimatorPanel(classId: id, students: students, absent: absent),
            Wrap(spacing: 10, runSpacing: 10, children: [
              FilledButton.icon(
                  onPressed: () async {
                    final v = await askText(context, t('أسماء التلاميذ (اسم في كلّ سطر)', "Noms des élèves (un par ligne)"), lines: 5);
                    if (v == null) return;
                    final r = await repo.addStudents(id, v.split('\n'));
                    if (r.duplicates > 0 && context.mounted) {
                      toast(context, t('تُجوهل ${r.duplicates} اسم مكرّر.', '${r.duplicates} doublon(s) ignoré(s).'));
                    }
                  },
                  icon: const Icon(Icons.person_add_alt),
                  label: Text(t('إضافة تلاميذ', 'Ajouter des élèves'))),
              OutlinedButton.icon(
                  onPressed: () => _import(context, ref),
                  icon: const Icon(Icons.upload_file_outlined),
                  label: Text(t('استيراد Excel/CSV', 'Importer Excel/CSV'))),
            ]),
            if (students.isEmpty)
              Empty(t('لا يوجد تلاميذ بعد.', 'Aucun élève.'), image: 'student')
            else
              Panel(
                title: '${t('التلاميذ', 'Élèves')} (${students.length}) – ${t('حاضرون', 'présents')}: ${students.length - absent.length}',
                child: Column(children: [
                  for (final s in students)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(s.name, style: const TextStyle(fontSize: 17)),
                      subtitle: Text([
                        t(animatorLevelAr[s.animatorLevel]!, animatorLevelFr[s.animatorLevel]!),
                        if (s.deferred) t('دور مؤجّل، له الأولويّة', 'tour reporté, prioritaire'),
                      ].join(' • ')),
                      onTap: () => go(context, StudentPage(s.id, id)),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(absent.contains(s.id) ? t('غائب', 'absent') : t('حاضر', 'présent')),
                        Switch(value: !absent.contains(s.id), onChanged: (v) => repo.setPresence(id, s.id, day, v)),
                      ]),
                    ),
                ]),
              ),
          ])),
    );
  }
}

/// Tableaux exportés : synthèse puis détail des évaluations.
Future<Map<String, List<List<Object?>>>> classSheets(Repository repo, int classId) async {
  final summary = await repo.classSummary(classId);
  final evals = await repo.evaluations(classId: classId);
  return {
    'المتابعة': [
      ['التلميذ', 'مستوى التنشيط', 'مرّات التنشيط', 'التدخّلات', 'الغيابات', 'الأوسمة', 'المعدّل /20', 'التقدير', 'ملاحظات'],
      for (final r in summary)
        [
          r['name'],
          animatorLevelAr[r['animator_level']],
          r['turns'],
          r['talks'],
          r['absences'],
          r['badges'],
          r['ratio'] == null ? null : (r['ratio'] as num) * 20.0,
          r['ratio'] == null ? '' : qualitativeAr[qualitativeIndex((r['ratio'] as num).toDouble())],
          r['note']
        ],
    ],
    'التقييمات': [
      ['التاريخ', 'التلميذ', 'الموضوع', 'الدور', 'المجموع', 'من', 'التقدير', 'ملاحظة'],
      for (final e in evals)
        [
          (e['started_at'] as String).substring(0, 10),
          e['student'],
          e['title'],
          e['grid'] == 'animator' ? 'منشّط' : 'مشارك',
          (e['total'] as num).toDouble(),
          (e['out_of'] as num).toDouble(),
          qualitativeAr[e['quality'] as int],
          e['note']
        ],
    ],
  };
}

/// Prochain animateur : tour équitable, tirage au sort, report en cas d'absence.
class NextAnimatorPanel extends ConsumerStatefulWidget {
  final int classId;
  final List<Student> students;
  final Set<int> absent;
  const NextAnimatorPanel({super.key, required this.classId, required this.students, required this.absent});
  @override
  ConsumerState<NextAnimatorPanel> createState() => _NextAnimatorPanelState();
}

class _NextAnimatorPanelState extends ConsumerState<NextAnimatorPanel> {
  int? _drawn;
  @override
  Widget build(BuildContext context) {
    if (widget.students.isEmpty) return const SizedBox();
    final repo = ref.read(repoProvider);
    return FutureBuilder(
      future: repo.turnHistory(widget.classId),
      builder: (c, snap) {
        final h = snap.data ?? {};
        final order = fairOrder(widget.students, h, widget.absent);
        if (order.isEmpty) return Panel(child: Text(t('كلّ التلاميذ غائبون اليوم.', "Tous les élèves sont absents aujourd'hui.")));
        final next = order.where((s) => s.id == _drawn).firstOrNull ?? order.first;
        return Panel(
          title: t('المنشّط القادم', 'Prochain animateur'),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(next.name, style: const TextStyle(fontFamily: 'Lalezar', fontSize: 30)),
            Text('${t('عدد مرّات التنشيط', "Nombre d'animations")}: ${h[next.id]?.count ?? 0}'),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.icon(
                  onPressed: () async {
                    await ref.read(settingsProvider.notifier).set('class_id', widget.classId);
                    if (context.mounted) await go(context, const PreparePage(tomorrow: false));
                  },
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(t('ابدئي حصّة', 'Démarrer une séance'))),
              OutlinedButton.icon(
                  onPressed: () => setState(() => _drawn = fairDraw(widget.students, h, widget.absent, Random())?.id),
                  icon: const Icon(Icons.casino_outlined),
                  label: Text(t('قرعة', 'Tirage au sort'))),
              OutlinedButton.icon(
                  onPressed: () async {
                    _drawn = null;
                    await repo.deferForAbsence(widget.classId, next.id, dateStr(ref.read(clockProvider)()));
                    if (context.mounted) toast(context, t('أُجّل دوره، وله الأولويّة عند عودته.', 'Tour reporté, prioritaire à son retour.'));
                  },
                  icon: const Icon(Icons.event_busy_outlined),
                  label: Text(t('غائب: تأجيل الدور', 'Absent : reporter'))),
            ]),
          ]),
        );
      },
    );
  }
}

/// Suivi individuel, réservé à l'enseignante.
class StudentPage extends ConsumerWidget {
  final int id, classId;
  const StudentPage(this.id, this.classId, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(studentsProvider(classId)).value?.where((e) => e.id == id).firstOrNull;
    if (s == null) return Scaffold(appBar: AppBar(), body: const SizedBox());
    final repo = ref.read(repoProvider);
    return Scaffold(
      appBar: AppBar(title: Text(s.name), actions: [
        IconButton(
            tooltip: t('تقرير فردي', 'Rapport individuel'),
            icon: const Icon(Icons.print_outlined),
            onPressed: () => outputPdf(context, ref, 'eleve_$id.pdf', () async {
                  final b = <String, int>{};
                  for (final r in await repo.badgesOf(id)) {
                    b.update(r['badge_id'] as String, (v) => v + 1, ifAbsent: () => 1);
                  }
                  final name = (await repo.classes()).firstWhere((c) => c.id == classId).name;
                  return Documents.studentReport(
                      student: s, className: name, day: dateStr(DateTime.now()), evaluations: await repo.evaluations(studentId: id), badges: b);
                })),
        PopupMenuButton<String>(
          onSelected: (v) async {
            if (v == 'ren') {
              final n = await askText(context, t('الاسم', 'Nom'), initial: s.name);
              if (n != null) {
                try {
                  await repo.updateStudent(id, {'name': n});
                } catch (_) {
                  if (context.mounted) toast(context, t('يوجد تلميذ بهذا الاسم.', 'Cet élève existe déjà.'));
                }
              }
            } else if (await confirm(context, t('حذف التلميذ؟', "Supprimer l'élève ?"),
                t('تُحذف كلّ بياناته نهائيًا.', 'Toutes ses données seront supprimées.'), danger: true)) {
              if (context.mounted) Navigator.pop(context);
              await repo.deleteStudent(id);
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'ren', child: Text(t('تعديل الاسم', 'Modifier le nom'))),
            PopupMenuItem(value: 'del', child: Text(t('حذف', 'Supprimer'))),
          ],
        ),
      ]),
      body: Body(max: 800, children: [
        Panel(
            title: t('مستوى التنشيط', "Niveau d'animation"),
            child: LevelPicker(value: s.animatorLevel, onChanged: (v) => repo.updateStudent(id, {'animator_level': v}))),
        Panel(
            title: t('ملاحظة خاصّة', 'Note privée'),
            trailing: IconButton(
                icon: const Icon(Icons.edit_outlined),
                onPressed: () async {
                  final v = await askText(context, t('ملاحظة خاصّة', 'Note privée'), initial: s.note, lines: 4, allowEmpty: true);
                  if (v != null) await repo.updateStudent(id, {'note': v});
                }),
            child: Text(s.note.isEmpty ? '—' : s.note)),
        Panel(
            title: t('الأوسمة', 'Badges'),
            trailing: TextButton.icon(
                onPressed: () => awardDialog(context, ref, s),
                icon: const Icon(Icons.star_outline_rounded),
                label: Text(t('منح وسام', 'Attribuer'))),
            child: FutureBuilder(
                key: ValueKey(ref.watch(tickProvider)),
                future: repo.badgesOf(id),
                builder: (c, b) {
                  final n = <String, int>{};
                  for (final r in b.data ?? const <Map<String, Object?>>[]) {
                    n.update(r['badge_id'] as String, (v) => v + 1, ifAbsent: () => 1);
                  }
                  return Wrap(spacing: 8, runSpacing: 8, children: [
                    if (n.isEmpty) const Text('—'),
                    for (final d in badgeDefs)
                      if (n[d.id] != null) Chip(avatar: Art(d.image, size: 24), label: Text('${t(d.ar, d.fr)} ×${n[d.id]}'))
                  ]);
                })),
        Panel(
            title: t('تطوّر التقييمات', 'Évolution'),
            child: FutureBuilder(
                key: ValueKey(ref.watch(tickProvider)),
                future: repo.evaluations(studentId: id),
                builder: (c, e) {
                  final list = e.data ?? const <Map<String, Object?>>[];
                  if (list.isEmpty) return Text(t('لا توجد تقييمات بعد.', "Pas encore d'évaluation."));
                  return Column(children: [
                    for (final x in list)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Text('${(x['started_at'] as String).substring(0, 10)} – ${x['title']} – ${t(qualitativeAr[x['quality'] as int], qualitativeFr[x['quality'] as int])}'),
                          const SizedBox(height: 4),
                          LinearProgressIndicator(
                              minHeight: 10,
                              borderRadius: BorderRadius.circular(6),
                              value: (x['out_of'] as num) == 0 ? 0 : (x['total'] as num) / (x['out_of'] as num)),
                          if ((x['note'] as String).isNotEmpty) Text('${x['note']}', style: const TextStyle(fontSize: 13)),
                        ]),
                      )
                  ]);
                })),
      ]),
    );
  }
}
