import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import '../../core/arabic.dart';
import '../../core/lang.dart';
import '../../core/providers.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../lesson/prepare_page.dart';
import '../reports/documents.dart';
import '../reports/output.dart';

/// Bibliothèque. Avec [onPick], sert de sélecteur ; avec [teacher], permet d'ajouter des sujets.
class TopicsPage extends ConsumerStatefulWidget {
  final bool teacher;
  final void Function(BuildContext, Topic)? onPick;
  final String? title;
  const TopicsPage({super.key, this.teacher = false, this.onPick, this.title});
  @override
  ConsumerState<TopicsPage> createState() => _TopicsPageState();
}

class _TopicsPageState extends ConsumerState<TopicsPage> {
  String _q = '';
  String? _cat;
  int? _diff;
  String? _act;

  @override
  Widget build(BuildContext context) {
    final topics = ref.watch(topicsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title ?? t('مكتبة المواضيع', 'Bibliothèque des sujets'))),
      floatingActionButton: widget.teacher
          ? FloatingActionButton.extended(
              onPressed: () => go(context, const TopicEditor()),
              icon: const Icon(Icons.add),
              label: Text(t('موضوع جديد', 'Nouveau sujet')))
          : null,
      body: SafeArea(
        child: Async(topics, (all) {
          final q = normalizeAr(_q);
          final list = all
              .where((x) =>
                  (_cat == null || x.cat == _cat) &&
                  (_diff == null || x.difficulty == _diff) &&
                  (_act == null || x.acts.contains(_act)) &&
                  (q.isEmpty || normalizeAr('${x.id} ${x.title} ${x.keywords.join(' ')} ${x.mainQuestion}').contains(q)))
              .toList();
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: TextField(
                  onChanged: (v) => setState(() => _q = v),
                  decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: t('ابحث بالعنوان أو الكلمة أو الرقم', 'Titre, mot ou numéro'))),
            ),
            SizedBox(
              height: 52,
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                for (final c in topicCategories)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FilterChip(
                        avatar: Art(c.icon, size: 22),
                        label: Text(t(c.ar, c.fr)),
                        selected: _cat == c.id,
                        onSelected: (v) => setState(() => _cat = v ? c.id : null)),
                  ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: [
                      for (final d in [1, 2, 3])
                        Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: ChoiceChip(
                                label: Text(t(difficultyAr[d]!, difficultyFr[d]!)),
                                selected: _diff == d,
                                onSelected: (v) => setState(() => _diff = v ? d : null))),
                      const SizedBox(width: 8),
                      DropdownButton<String?>(
                          value: _act,
                          hint: Text(t('كلّ الكفاءات', 'Toutes compétences')),
                          items: [
                            DropdownMenuItem(value: null, child: Text(t('كلّ الكفاءات', 'Toutes compétences'))),
                            for (final a in speechActs.keys) DropdownMenuItem(value: a, child: Text(a)),
                          ],
                          onChanged: (v) => setState(() => _act = v)),
                    ]),
                  ),
                ),
                const SizedBox(width: 10),
                Text('${list.length}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
              ]),
            ),
            Expanded(
              child: list.isEmpty
                  ? Empty(_cat == 'X'
                      ? t('لم تضيفي مواضيع خاصّة بعد.', 'Aucun sujet personnel pour le moment.')
                      : t('لا يوجد موضوع مطابق.', 'Aucun sujet trouvé.'))
                  : LayoutBuilder(builder: (c, box) {
                      final n = (box.maxWidth / 400).floor().clamp(1, 4);
                      return GridView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: n,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                            mainAxisExtent: 64 + 44 * MediaQuery.textScalerOf(context).scale(1)),
                        itemCount: list.length,
                        itemBuilder: (c, i) {
                          final x = list[i];
                          return Tile(
                            title: x.custom ? x.title : '${x.id}. ${x.title}',
                            subtitle: '${categoryOf(x.cat).ar} • ${difficultyAr[x.difficulty]}',
                            image: x.images.firstOrNull ?? 'pencil',
                            color: Color(categoryOf(x.cat).color),
                            onTap: () => widget.onPick != null
                                ? widget.onPick!(context, x)
                                : go(context, TopicPage(x.id, teacher: widget.teacher)),
                          );
                        },
                      );
                    }),
            ),
          ]);
        }),
      ),
    );
  }
}

/// Fiche complète. L'élève n'y voit que ce qui lui est destiné.
class TopicPage extends ConsumerWidget {
  final int id;
  final bool teacher;
  const TopicPage(this.id, {super.key, this.teacher = false});

  static const _teacherOnly = {'tip', 'err', 'crit', 'rem', 'aids', 'pre', 'con'};

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final x = ref.watch(topicsProvider).value?.where((e) => e.id == id).firstOrNull;
    if (x == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    return Scaffold(
      appBar: AppBar(title: Text(x.title), actions: [
        if (teacher) ...[
          IconButton(
              tooltip: t('طباعة البطاقة', 'Imprimer la fiche'),
              icon: const Icon(Icons.print_outlined),
              onPressed: () => outputPdf(context, ref, 'fiche_${x.id}.pdf',
                  () async => Documents.topicSheet(x, photo: await loadPhoto(x.photo)))),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'copy') await go(context, TopicEditor(source: x, duplicate: true));
              if (v == 'edit') await go(context, TopicEditor(source: x));
              if (v == 'del' &&
                  context.mounted &&
                  await confirm(context, t('حذف الموضوع؟', 'Supprimer le sujet ?'),
                      t('تُحذف معه التحضيرات والحصص المرتبطة به.', 'Les préparations et séances liées seront supprimées.'),
                      danger: true)) {
                await ref.read(repoProvider).deleteCustomTopic(x.id);
                if (context.mounted) Navigator.pop(context);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'copy', child: Text(t('نسخ وتعديل', 'Dupliquer et modifier'))),
              if (x.custom) PopupMenuItem(value: 'edit', child: Text(t('تعديل', 'Modifier'))),
              if (x.custom) PopupMenuItem(value: 'del', child: Text(t('حذف', 'Supprimer'))),
            ],
          ),
        ]
      ]),
      floatingActionButton: teacher
          ? FloatingActionButton.extended(
              onPressed: () => go(context, PreparePage(topic: x)),
              icon: const Icon(Icons.event_available_rounded),
              label: Text(t('حضّري هذه الحصّة', 'Préparer la séance')))
          : null,
      body: Ar(
        child: Body(max: 900, children: [
          Scene(x, height: 150),
          Wrap(spacing: 8, runSpacing: 6, children: [
            if (!x.custom) Chip(label: Text('رقم ${x.id}')),
            Chip(label: Text(categoryOf(x.cat).ar)),
            Chip(label: Text(x.levelLabel)),
            Chip(label: Text(difficultyAr[x.difficulty]!)),
          ]),
          for (final f in topicFields)
            if ((teacher || !_teacherOnly.contains(f.key)) && x.l(f.key).isNotEmpty) _field(context, x, f),
          if (teacher) const Text(disclaimer, textAlign: TextAlign.center),
        ]),
      ),
    );
  }

  Widget _field(BuildContext context, Topic x, TopicField f) {
    const body = TextStyle(fontSize: 16.5, height: 1.6);
    final spoken = {'sit', 'text', 'q', 'open'}.contains(f.key);
    return Panel(
      title: f.key == 'acts' ? 'الكفاءات المستهدفة' : f.ar,
      trailing: spoken ? SpeakButton(x.s(f.key), slowToo: true) : null,
      child: switch (f.key) {
        'acts' => bulletList(x.competencies),
        'words' => Column(children: [
            for (final w in x.words)
              ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(w.$1, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  subtitle: Text(w.$2, style: const TextStyle(fontSize: 15)),
                  trailing: SpeakButton('${w.$1}، ${w.$2}'))
          ]),
        'args' => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final a in x.args)
              Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: a.$1, style: const TextStyle(fontWeight: FontWeight.w700)),
                    if (a.$2.isNotEmpty) TextSpan(text: '\nمثال: ${a.$2}'),
                  ]), style: body))
          ]),
        'dlg' => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final d in x.dialogue)
              Text.rich(
                  TextSpan(children: [
                    TextSpan(
                        text: '${d.$1}: ',
                        style: TextStyle(fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.secondary)),
                    TextSpan(text: d.$2)
                  ]),
                  style: body)
          ]),
        _ => f.list ? bulletList(x.l(f.key)) : Text(x.s(f.key), style: body),
      },
    );
  }
}

Widget bulletList(List<String> items, {double size = 16.5}) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final s in items)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: EdgeInsets.only(top: size * .55), child: const Icon(Icons.circle, size: 7)),
            const SizedBox(width: 10),
            Expanded(child: Text(s, style: TextStyle(fontSize: size, height: 1.5))),
          ]),
        )
    ]);

/// Création, duplication ou modification d'un sujet personnel (nombre illimité).
class TopicEditor extends ConsumerStatefulWidget {
  final Topic? source;
  final bool duplicate;
  const TopicEditor({super.key, this.source, this.duplicate = false});
  @override
  ConsumerState<TopicEditor> createState() => _TopicEditorState();
}

class _TopicEditorState extends ConsumerState<TopicEditor> {
  late final _title = TextEditingController(
      text: widget.source == null ? '' : '${widget.source!.title}${widget.duplicate ? ' (نسختي)' : ''}');
  late final _ctl = {for (final f in topicFields) f.key: TextEditingController(text: widget.source?.s(f.key) ?? '')};
  late String _cat = widget.source?.cat ?? 'X';
  late int _diff = widget.source?.difficulty ?? 1;
  late String? _photo = widget.source?.photo;
  String? _error;

  static const _essential = {'comm', 'sit', 'open', 'q', 'sub', 'con', 'end'};

  Future<void> _pickPhoto() async {
    try {
      final files = ref.read(filesProvider);
      final f = await files.pick(['jpg', 'jpeg', 'png', 'webp']);
      if (f == null) return;
      final dir = await files.privateDir('photos');
      final out = File(p.join(dir.path, '${DateTime.now().millisecondsSinceEpoch}${p.extension(f.name)}'));
      await out.writeAsBytes(f.bytes);
      setState(() => _photo = out.path);
    } on FormatException {
      if (mounted) toast(context, t('اختاري صورة (jpg أو png)', 'Choisissez une image (jpg ou png)'));
    }
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty || _ctl['q']!.text.trim().isEmpty) {
      return setState(() => _error = t('العنوان والسؤال الرئيسي ضروريان', 'Le titre et la question principale sont requis'));
    }
    final data = <String, dynamic>{
      'img': widget.source?.images ?? ['speech-balloon', 'light-bulb', 'busts-in-silhouette'],
      if (_photo != null) 'photo': _photo,
      for (final f in topicFields)
        f.key: f.list
            ? _ctl[f.key]!.text.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList()
            : _ctl[f.key]!.text.trim(),
    };
    await ref.read(repoProvider).saveCustomTopic(
        id: widget.duplicate || widget.source == null ? null : widget.source!.id,
        title: _title.text,
        cat: _cat,
        difficulty: _diff,
        data: data);
    if (mounted) {
      toast(context, t('حُفظ الموضوع', 'Sujet enregistré'));
      Navigator.pop(context);
    }
  }

  Widget _input(TopicField f) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Ar(
          child: TextField(
            controller: _ctl[f.key],
            minLines: f.list ? 3 : 1,
            maxLines: f.list ? 10 : 6,
            decoration: InputDecoration(
                labelText: t(f.ar, f.fr),
                alignLabelWithHint: true,
                helperText: f.list
                    ? '${t('عنصر في كلّ سطر', 'Un élément par ligne')}${f.hint.isEmpty ? '' : ' – ${f.hint}'}'
                    : null),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: Text(widget.source == null || widget.duplicate
                ? t('موضوع جديد', 'Nouveau sujet')
                : t('تعديل الموضوع', 'Modifier le sujet'))),
        body: Body(max: 800, children: [
          Ar(child: TextField(controller: _title, decoration: InputDecoration(labelText: t('العنوان *', 'Titre *')))),
          Wrap(spacing: 16, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            DropdownButton<String>(
                isExpanded: true,
                value: _cat,
                items: [for (final c in topicCategories) DropdownMenuItem(value: c.id, child: Text(t(c.ar, c.fr)))],
                onChanged: (v) => setState(() => _cat = v!)),
            for (final d in [1, 2, 3])
              ChoiceChip(
                  label: Text(t(difficultyAr[d]!, difficultyFr[d]!)),
                  selected: _diff == d,
                  onSelected: (_) => setState(() => _diff = d)),
            OutlinedButton.icon(
                onPressed: _pickPhoto,
                icon: const Icon(Icons.image_outlined),
                label: Text(_photo == null ? t('إضافة صورة (اختياري)', 'Ajouter une image') : t('تغيير الصورة', "Changer l'image"))),
            if (_photo != null)
              TextButton(onPressed: () => setState(() => _photo = null), child: Text(t('حذف الصورة', "Retirer l'image"))),
          ]),
          for (final f in topicFields)
            if (_essential.contains(f.key)) _input(f),
          Card(
              child: ExpansionTile(
                  title: Text(t('بقيّة عناصر البطاقة', 'Autres champs de la fiche')),
                  childrenPadding: const EdgeInsets.all(12),
                  children: [
                for (final f in topicFields)
                  if (!_essential.contains(f.key)) _input(f)
              ])),
          if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check), label: Text(t('حفظ الموضوع', 'Enregistrer'))),
        ]),
      );
}
