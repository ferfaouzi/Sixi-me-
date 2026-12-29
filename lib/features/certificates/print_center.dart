import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/arabic.dart';
import '../../core/lang.dart';
import '../../core/providers.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../reports/documents.dart';
import '../reports/output.dart';
import '../topics/topics_page.dart';

/// Certificats, cartes, grilles et fiches imprimables.
class PrintCenter extends ConsumerWidget {
  const PrintCenter({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(repoProvider);
    Future<void> grid(String g, String title) async {
      final cid = ref.read(settingsProvider).classId;
      await outputPdf(context, ref, 'grille_$g.pdf', () async {
        final names = cid == null ? <String>[] : [for (final s in await repo.students(cid)) s.name];
        return Documents.evaluationGrid(title, await repo.criteria(g), g == 'animator' ? [] : names);
      });
    }

    return Scaffold(
      appBar: AppBar(title: Text(t('الطباعة والشهادات', 'Impression et certificats'))),
      body: Body(children: [
        TileGrid(children: [
          for (final (k, ar, fr, img) in [
            ('animator', 'شهادة المنشّط الصغير', 'Certificat du petit animateur', 'studio-microphone'),
            ('participation', 'شهادة المشاركة', 'Certificat de participation', 'person-raising-hand'),
            ('progress', 'شهادة التطوّر في التواصل الشفوي', 'Certificat de progrès', 'chart-increasing'),
          ])
            Tile(title: t(ar, fr), image: img, color: const Color(0xFFE08A2E), onTap: () => go(context, CertificatePage(k, t(ar, fr)))),
          Tile(
              title: t('بطاقات المشاركة', 'Cartes de participation'),
              subtitle: t('7 بطاقات وبطاقة تفكير، للقصّ', '7 cartes + réflexion, à découper'),
              image: 'puzzle-piece',
              color: const Color(0xFF1698A5),
              onTap: () => outputPdf(context, ref, 'cartes.pdf', Documents.participationCards)),
          Tile(
              title: t('شبكة تقييم المنشّط', "Grille de l'animateur"),
              image: 'clipboard',
              color: const Color(0xFF0F8A5F),
              onTap: () => grid('animator', 'شبكة تقييم المنشّط')),
          Tile(
              title: t('شبكة تقييم المشاركين', 'Grille des participants'),
              image: 'clipboard',
              color: const Color(0xFF0F8A5F),
              onTap: () => grid('participant', 'شبكة تقييم التلاميذ المشاركين')),
          Tile(
              title: t('بطاقة موضوع كاملة', 'Fiche complète d’un sujet'),
              image: 'page-facing-up',
              color: const Color(0xFF3E6FB0),
              onTap: () => go(
                  context,
                  TopicsPage(
                      onPick: (c, x) => outputPdf(c, ref, 'fiche_${x.id}.pdf',
                          () async => Documents.topicSheet(x, photo: await loadPhoto(x.photo)))))),
        ]),
      ]),
    );
  }
}

class CertificatePage extends ConsumerStatefulWidget {
  final String kind, title;
  const CertificatePage(this.kind, this.title, {super.key});
  @override
  ConsumerState<CertificatePage> createState() => _CertificatePageState();
}

class _CertificatePageState extends ConsumerState<CertificatePage> {
  int? _class;
  final _picked = <int>{};
  final _free = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final classes = ref.watch(classesProvider).value ?? <SchoolClass>[];
    final cid = _class ?? classes.where((c) => c.id == ref.watch(settingsProvider).classId).firstOrNull?.id ?? classes.firstOrNull?.id;
    final students = cid == null ? <Student>[] : ref.watch(studentsProvider(cid)).value ?? <Student>[];
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Body(max: 800, children: [
        if (classes.isNotEmpty)
          DropdownButtonFormField<int>(
              isExpanded: true,
              initialValue: cid,
              items: [for (final c in classes) DropdownMenuItem(value: c.id, child: Text(c.name))],
              onChanged: (v) => setState(() {
                    _class = v;
                    _picked.clear();
                  })),
        if (students.isNotEmpty)
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilterChip(
                label: Text(t('الكلّ', 'Tous')),
                selected: _picked.length == students.length,
                onSelected: (v) => setState(() => v ? _picked.addAll(students.map((s) => s.id)) : _picked.clear())),
            for (final s in students)
              FilterChip(
                  label: Text(s.name),
                  selected: _picked.contains(s.id),
                  onSelected: (v) => setState(() => v ? _picked.add(s.id) : _picked.remove(s.id)))
          ]),
        TextField(
            controller: _free,
            decoration: InputDecoration(labelText: t('أو اكتبي اسمًا', 'Ou saisir un nom')),
            onChanged: (_) => setState(() {})),
        FilledButton.icon(
            onPressed: _picked.isEmpty && _free.text.trim().isEmpty
                ? null
                : () => outputPdf(context, ref, 'certificat_${widget.kind}.pdf', () async {
                      final te = await ref.read(repoProvider).teacher();
                      return Documents.certificate(
                          kind: widget.kind,
                          names: [
                            for (final s in students)
                              if (_picked.contains(s.id)) s.name,
                            if (_free.text.trim().isNotEmpty) _free.text.trim()
                          ],
                          day: dateStr(DateTime.now()),
                          school: te['school'] as String,
                          teacher: te['name'] as String,
                          className: classes.where((c) => c.id == cid).firstOrNull?.name ?? '');
                    }),
            icon: const Icon(Icons.workspace_premium_outlined),
            label: Text(t('إعداد الشهادة', 'Préparer le certificat'))),
      ]),
    );
  }
}
