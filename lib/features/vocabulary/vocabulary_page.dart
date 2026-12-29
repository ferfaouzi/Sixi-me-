import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/arabic.dart';
import '../../core/lang.dart';
import '../../core/providers.dart';
import '../../core/ui.dart';
import '../../data/expressions.dart';

/// Dictionnaire des mots des sujets et banque d'expressions, avec recherche.
class VocabularyPage extends ConsumerStatefulWidget {
  final bool teacher;
  const VocabularyPage({super.key, this.teacher = false});
  @override
  ConsumerState<VocabularyPage> createState() => _VocabularyPageState();
}

class _VocabularyPageState extends ConsumerState<VocabularyPage> {
  String _q = '';
  String? _skill;
  bool _words = false;

  @override
  Widget build(BuildContext context) {
    final tick = ref.watch(tickProvider), repo = ref.read(repoProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t('المفردات والتعابير', 'Vocabulaire et expressions'))),
      floatingActionButton: widget.teacher && !_words
          ? FloatingActionButton.extended(
              onPressed: () async {
                final v = await askText(context, '${t('تعبير جديد', 'Nouvelle expression')} – ${expressionSkills[_skill ?? 'opinion']!.$1}');
                if (v != null) await repo.addExpression(_skill ?? 'opinion', v);
              },
              icon: const Icon(Icons.add),
              label: Text(t('تعبير', 'Expression')))
          : null,
      body: Body(max: 900, children: [
        SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, label: Text(t('تعابير الحوار', 'Expressions'))),
              ButtonSegment(value: true, label: Text(t('كلمات المواضيع', 'Mots'))),
            ],
            selected: {_words},
            onSelectionChanged: (v) => setState(() => _words = v.first)),
        TextField(
            onChanged: (v) => setState(() => _q = v),
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t('ابحث عن كلمة', 'Chercher un mot'))),
        if (!_words)
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in expressionSkills.entries)
              FilterChip(
                  label: Text(t(e.value.$1, e.value.$2)),
                  selected: _skill == e.key,
                  onSelected: (v) => setState(() => _skill = v ? e.key : null))
          ]),
        if (_words)
          FutureBuilder(
              key: ValueKey('w$tick$_q'),
              future: repo.searchVocabulary(_q),
              builder: (c, s) => !s.hasData
                  ? const LinearProgressIndicator()
                  : s.data!.isEmpty
                      ? Empty(t('لم نجد هذه الكلمة.', 'Mot introuvable.'), image: 'magnifying-glass-tilted-left')
                      : Ar(
                          child: Column(children: [
                          for (final w in s.data!)
                            ListTile(
                                title: Text(w['word'] as String, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                                subtitle: Text('${w['meaning']}${w['title'] == null ? '' : '\n${w['title']}'}'),
                                trailing: SpeakButton('${w['word']}، ${w['meaning']}')),
                          if (s.data!.length >= 300) Text(t('اكتبي كلمة لتضييق البحث.', 'Précisez la recherche.')),
                        ])))
        else
          FutureBuilder(
              key: ValueKey('e$tick'),
              future: repo.expressions(),
              builder: (c, s) {
                final all = (s.data ?? const <Map<String, Object?>>[])
                    .where((e) => (_skill == null || e['skill'] == _skill) && containsAr(e['body'] as String, _q))
                    .toList();
                return Ar(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (final k in expressionSkills.entries)
                      if (all.any((e) => e['skill'] == k.key))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Panel(
                              title: k.value.$1,
                              child: Column(children: [
                                for (final e in all.where((e) => e['skill'] == k.key))
                                  Row(children: [
                                    Expanded(child: Text(e['body'] as String, style: const TextStyle(fontSize: 18))),
                                    if (widget.teacher && e['custom'] == 1)
                                      IconButton(
                                          tooltip: t('حذف', 'Supprimer'),
                                          onPressed: () => repo.deleteExpression(e['id'] as int),
                                          icon: const Icon(Icons.delete_outline)),
                                    SpeakButton(e['body'] as String),
                                  ])
                              ])),
                        )
                  ]),
                );
              }),
      ]),
    );
  }
}
