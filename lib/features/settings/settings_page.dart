import 'dart:convert';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import '../../core/lang.dart';
import '../../core/platform.dart';
import '../../core/providers.dart';
import '../../core/ui.dart';
import '../../data/repository.dart';
import '../evaluation/evaluation_page.dart';
import '../lesson/session_controller.dart';
import 'pin.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  Future<void> _backup(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(repoProvider), files = ref.read(filesProvider);
    final text = await repo.exportBackup(), bytes = utf8.encode(text);
    final dir = await files.privateDir('backups');
    final stamp = DateTime.now().toIso8601String().substring(0, 19).replaceAll(':', '-');
    final f = File(p.join(dir.path, 'sauvegarde_$stamp.json'));
    await f.writeAsBytes(bytes, flush: true);
    await repo.logBackup(f.path, bytes.length);
    // Copie hors de l'application, choisie par l'enseignante : elle survit à une désinstallation.
    final saved = await files.save(p.basename(f.path), bytes, mimeJson);
    if (context.mounted) {
      toast(
          context,
          saved
              ? t('حُفظت النسخة في الجهاز.', "Sauvegarde enregistrée sur l'appareil.")
              : t('حُفظت نسخة داخل التطبيق فقط. تضيع إذا حُذف التطبيق.', "Copie gardée dans l'application seulement ; perdue si elle est désinstallée."));
    }
  }

  Future<void> _restore(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(repoProvider), files = ref.read(filesProvider);
    final internal = [
      for (final b in await repo.backups())
        if (File(b['path'] as String).existsSync()) b
    ];
    if (!context.mounted) return;
    final src = await showDialog<Object>(
        context: context,
        builder: (x) => SimpleDialog(title: Text(t('اختاري النسخة', 'Choisir la sauvegarde')), children: [
              SimpleDialogOption(
                  onPressed: () => Navigator.pop(x, 'file'), child: Text(t('ملفّ من الجهاز…', "Fichier de l'appareil…"))),
              for (final b in internal.take(6))
                SimpleDialogOption(
                    onPressed: () => Navigator.pop(x, b['path']),
                    child: Text((b['created_at'] as String).substring(0, 16).replaceFirst('T', ' '))),
            ]));
    if (src == null) return;
    try {
      final String text;
      if (src == 'file') {
        final f = await files.pick(['json']);
        if (f == null) return;
        text = utf8.decode(f.bytes);
      } else {
        text = await File(src as String).readAsString();
      }
      if (!context.mounted ||
          !await confirm(context, t('استرجاع النسخة؟', 'Restaurer ?'),
              t('تعوّض النسخة كلّ البيانات الحالية.', 'Les données actuelles seront remplacées.'), danger: true)) {
        return;
      }
      await ref.read(sessionProvider.notifier).abort();
      await repo.restoreBackup(text);
      await ref.read(settingsProvider.notifier).reload();
      if (context.mounted) toast(context, t('تمّ الاسترجاع', 'Restauration terminée'));
    } on RestoreException catch (e) {
      if (context.mounted) {
        toast(
            context,
            switch (e.code) {
              'checksum' => t('الملفّ تالف أو معدّل. لم يتغيّر شيء.', "Fichier altéré. Rien n'a été modifié."),
              'version' => t('النسخة من إصدار أحدث. حدّثي التطبيق أوّلًا.', "Sauvegarde d'une version plus récente."),
              _ => t('هذا ليس ملفّ نسخة احتياطية. لم يتغيّر شيء.', "Ce n'est pas une sauvegarde. Rien n'a été modifié."),
            });
      }
    } catch (_) {
      if (context.mounted) toast(context, t('تعذّر الاسترجاع. لم يتغيّر شيء.', "Échec. Rien n'a été modifié."));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider), ctl = ref.read(settingsProvider.notifier), repo = ref.read(repoProvider);
    Widget sw(String title, String sub, bool v, String key) => SwitchListTile(
        contentPadding: EdgeInsets.zero, title: Text(title), subtitle: sub.isEmpty ? null : Text(sub), value: v, onChanged: (x) => ctl.set(key, x));
    return Scaffold(
      appBar: AppBar(title: Text(t('الإعدادات', 'Réglages'))),
      body: Body(max: 800, children: [
        Panel(
            title: t('العرض واللغة', 'Affichage et langue'),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SegmentedButton<bool>(
                  segments: const [ButtonSegment(value: false, label: Text('العربية')), ButtonSegment(value: true, label: Text('Français'))],
                  selected: {s.french},
                  onSelectionChanged: (v) => ctl.set('french', v.first)),
              Text(t('شاشات التلميذ والمحتوى التربوي تبقى بالعربية.', "Les écrans élève et le contenu restent en arabe."),
                  style: const TextStyle(fontSize: 13)),
              sw(t('الوضع الداكن', 'Mode sombre'), '', s.dark, 'dark'),
              Text('${t('حجم النصّ', 'Taille du texte')}: ${(s.textScale * 100).round()}%'),
              Slider(value: s.textScale, min: .9, max: 1.5, divisions: 6, onChanged: (v) => ctl.set('text_scale', v.toStringAsFixed(1))),
              Text(t('شكل الواجهة', 'Disposition')),
              const SizedBox(height: 6),
              Wrap(spacing: 8, children: [
                for (final (k, l) in [('auto', t('آلي', 'Auto')), ('phone', t('هاتف', 'Smartphone')), ('tablet', t('لوحة رقمية', 'Tablette'))])
                  ChoiceChip(label: Text(l), selected: s.layout == k, onSelected: (_) => ctl.set('layout', k))
              ]),
            ])),
        Panel(
            title: t('الحصّة', 'Séance'),
            child: Column(children: [
              sw(t('الانتقال الآلي بين المراحل', 'Passage automatique des étapes'),
                  t('إذا كان معطّلًا لا ينتقل التطبيق أبدًا دون ضغطة.', "Désactivé : l'application ne change jamais d'étape seule."), s.autoAdvance, 'auto_advance'),
              sw(t('صوت خفيف عند نهاية المرحلة', "Son doux en fin d'étape"), '', s.sound, 'sound'),
              ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t('شبكات التقييم', "Grilles d'évaluation")),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => go(context, const CriteriaPage())),
            ])),
        Panel(
            title: t('الصوت', 'Voix'),
            child: Column(children: [
              sw(
                  t('التعرّف على الكلام داخل الجهاز فقط', "Reconnaissance vocale sur l'appareil uniquement"),
                  t('عند تعطيله قد يرسل محرّك الجهاز الصوت عبر الإنترنت. أبقيه مفعّلًا لحماية التلاميذ.',
                      "Désactivé, le moteur de l'appareil peut envoyer la voix par Internet. À garder activé pour protéger les élèves."),
                  s.sttOnDevice,
                  'stt_on_device'),
              Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton.icon(
                      onPressed: () => say(context, ref, 'مرحبًا، أنا المنشّط الصغير.'),
                      icon: const Icon(Icons.volume_up_outlined),
                      label: Text(t('تجربة الصوت العربي', 'Tester la voix arabe')))),
            ])),
        Panel(
            title: t('المعلّم(ة) والمدرسة', 'Enseignant et école'),
            child: FutureBuilder(
                key: ValueKey(ref.watch(tickProvider)),
                future: repo.teacher(),
                builder: (c, te) => Column(children: [
                      for (final (k, l) in [('name', t('الاسم على الشهادات', 'Nom sur les certificats')), ('school', t('المدرسة', 'École'))])
                        ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(l),
                            subtitle: Text((te.data?[k] ?? '') as String),
                            trailing: const Icon(Icons.edit_outlined),
                            onTap: () async {
                              final v = await askText(context, l, initial: (te.data?[k] ?? '') as String, allowEmpty: true);
                              if (v != null) await repo.updateTeacher({k: v});
                            }),
                      ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(t('تغيير الرقم السرّي', 'Changer le PIN')),
                          trailing: const Icon(Icons.lock_outline),
                          onTap: () => createPin(context, ref)),
                    ]))),
        Panel(
            title: t('البيانات', 'Données'),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(t('كلّ البيانات في هذا الجهاز. لا حساب ولا إشهار ولا إرسال آلي.',
                  "Tout reste sur cet appareil. Ni compte, ni publicité, ni envoi automatique.")),
              const SizedBox(height: 10),
              Wrap(spacing: 10, runSpacing: 10, children: [
                FilledButton.icon(onPressed: () => _backup(context, ref), icon: const Icon(Icons.save_alt), label: Text(t('نسخة احتياطية', 'Sauvegarder'))),
                OutlinedButton.icon(onPressed: () => _restore(context, ref), icon: const Icon(Icons.restore), label: Text(t('استرجاع', 'Restaurer'))),
                OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                    onPressed: () async {
                      if (!await confirm(context, t('حذف كلّ البيانات؟', 'Tout supprimer ?'),
                          t('الأقسام والتلاميذ والحصص والتقييمات ومواضيعك والنسخ الداخلية. لا يمكن التراجع.',
                              'Classes, élèves, séances, évaluations, vos sujets et copies internes. Irréversible.'),
                          danger: true)) {
                        return;
                      }
                      await ref.read(sessionProvider.notifier).abort();
                      await repo.eraseEverything();
                      final files = ref.read(filesProvider);
                      for (final d in ['photos', 'backups']) {
                        final dir = await files.privateDir(d);
                        if (dir.existsSync()) dir.deleteSync(recursive: true);
                      }
                      await ctl.reload();
                      if (context.mounted) Navigator.popUntil(context, (r) => r.isFirst);
                    },
                    icon: const Icon(Icons.delete_forever_outlined),
                    label: Text(t('حذف كلّ شيء', 'Tout supprimer'))),
              ]),
            ])),
        Panel(
            title: t('حول التطبيق', 'À propos'),
            child: Text(t(
                'أنا المنشّط الصغير – Le Petit Animateur 2027\nالمواضيع والبطاقات وشبكات التقييم مقترحات تربوية وليست وثائق رسمية. '
                    'اختيار حصّة بـ15 دقيقة منسجم مع وثيقة «برامج المرحلة الابتدائيّة مخفّفة 2020-2021» لوزارة التربية؛ راجعي البرنامج الساري.\n'
                    'الرسوم: Fluent Emoji (MIT). الخطوط: Tajawal وLalezar (OFL).',
                "أنا المنشّط الصغير – Le Petit Animateur 2027\nSujets, fiches et grilles sont des propositions pédagogiques, non des documents officiels. "
                    "La séance de 15 min est cohérente avec les « Programmes allégés du primaire 2020-2021 » du ministère ; vérifiez le programme en vigueur.\n"
                    'Dessins : Fluent Emoji (MIT). Polices : Tajawal et Lalezar (OFL).'))),
      ]),
    );
  }
}
