import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../features/voice/voice_service.dart';
import '../models/models.dart';
import 'lang.dart';
import 'pdf_doc.dart' show art;
import 'providers.dart';
import 'theme.dart';

/// Mise en page large (tablette, TV) selon l'écran ou le choix de l'enseignante.
bool isWide(BuildContext c, WidgetRef ref) => switch (ref.watch(settingsProvider).layout) {
      'phone' => false,
      'tablet' => true,
      _ => MediaQuery.sizeOf(c).width >= 840,
    };

/// Impose l'arabe et la lecture de droite à gauche, même si l'interface technique est en français.
class Ar extends StatelessWidget {
  final Widget child;
  const Ar({super.key, required this.child});
  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl, child: child);
}

class Art extends StatelessWidget {
  final String name;
  final double size;
  const Art(this.name, {super.key, this.size = 48});
  @override
  Widget build(BuildContext context) => Image.asset(art(name),
      width: size,
      height: size,
      cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round().clamp(32, 256),
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => Icon(Icons.image_outlined, size: size * .7));
}

/// Illustration du sujet : photo locale choisie par l'enseignante, sinon dessins fournis.
class Scene extends StatelessWidget {
  final Topic topic;
  final double height;
  const Scene(this.topic, {super.key, this.height = 120});
  @override
  Widget build(BuildContext context) {
    final color = Color(categoryOf(topic.cat).color);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      label: 'صورة توضيحية لموضوع ${topic.title}',
      image: true,
      child: Container(
        height: height,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(colors: [
            Color.lerp(color, dark ? Colors.black : Colors.white, dark ? .45 : .72)!,
            Color.lerp(color, dark ? Colors.black : Colors.white, dark ? .65 : .88)!,
          ]),
        ),
        child: topic.photo != null
            ? Image.file(File(topic.photo!), fit: BoxFit.cover, width: double.infinity, cacheWidth: 900,
                errorBuilder: (_, _, _) => const Center(child: Icon(Icons.broken_image_outlined)))
            : FittedBox(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    for (final (i, n) in topic.images.indexed)
                      Padding(
                          padding: EdgeInsets.only(left: 14, right: 14, top: i.isOdd ? 0 : 16, bottom: i.isOdd ? 16 : 0),
                          child: Art(n, size: 96)),
                  ]),
                ),
              ),
      ),
    );
  }
}

class Panel extends StatelessWidget {
  final String? title;
  final Widget child;
  final Widget? trailing;
  final Color? color;
  const Panel({super.key, this.title, required this.child, this.trailing, this.color});
  @override
  Widget build(BuildContext context) => Card(
        color: color,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(title!,
                      style: TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.primary)),
                  ?trailing,
                ]),
              ),
            child,
          ]),
        ),
      );
}

/// Grand bouton-tuile illustré, utilisable au doigt, à la souris et à la télécommande.
class Tile extends StatefulWidget {
  final String title, subtitle, image;
  final Color color;
  final VoidCallback onTap;
  final bool autofocus;
  const Tile(
      {super.key,
      required this.title,
      this.subtitle = '',
      required this.image,
      required this.color,
      required this.onTap,
      this.autofocus = false});
  @override
  State<Tile> createState() => _TileState();
}

class _TileState extends State<Tile> {
  bool _focus = false;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = Color.lerp(widget.color, dark ? Colors.black : Colors.white, dark ? .6 : .86)!;
    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
              color: _focus ? C.orange : widget.color.withValues(alpha: .35), width: _focus ? 4 : 1.2)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        autofocus: widget.autofocus,
        onFocusChange: (v) => setState(() => _focus = v),
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Art(widget.image, size: 52),
            const SizedBox(width: 12),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, height: 1.25)),
                if (widget.subtitle.isNotEmpty)
                  Text(widget.subtitle,
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, height: 1.3)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Grille de tuiles dont le nombre de colonnes suit la largeur disponible.
class TileGrid extends StatelessWidget {
  final List<Widget> children;
  final double minWidth;
  const TileGrid({super.key, required this.children, this.minWidth = 300});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (c, box) {
        final n = (box.maxWidth / minWidth).floor().clamp(1, 4);
        const gap = 12.0;
        final w = (box.maxWidth - gap * (n - 1)) / n;
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final x in children)
            SizedBox(width: w, child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 88), child: x))
        ]);
      });
}

class SpeakButton extends ConsumerWidget {
  final String text;
  final bool slowToo;
  const SpeakButton(this.text, {super.key, this.slowToo = false});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
            tooltip: t('استمع', 'Écouter'), icon: const Icon(Icons.volume_up_rounded), onPressed: () => say(context, ref, text)),
        if (slowToo)
          IconButton(
              tooltip: t('استمع ببطء', 'Écouter lentement'),
              icon: const Icon(Icons.slow_motion_video_rounded),
              onPressed: () => say(context, ref, text, slow: true)),
      ]);
}

Future<void> say(BuildContext context, WidgetRef ref, String text, {bool slow = false}) async {
  final v = ref.read(voiceProvider);
  if (!await v.arabicVoice()) {
    if (context.mounted) {
      toast(context, t('لا يوجد صوت عربي مثبّت في هذا الجهاز. يمكن تثبيته من إعدادات «تحويل النص إلى كلام».',
          "Aucune voix arabe installée. Ajoutez-la dans les réglages « Synthèse vocale » de l'appareil."));
    }
    return;
  }
  await v.speak(text, slow: slow);
}

void toast(BuildContext c, String s) => ScaffoldMessenger.of(c)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(s, style: const TextStyle(fontFamily: 'Tajawal', fontSize: 15))));

Future<bool> confirm(BuildContext c, String title, String body, {String? ok, bool danger = false}) async =>
    await showDialog<bool>(
        context: c,
        builder: (x) => AlertDialog(
              title: Text(title),
              content: Text(body),
              actions: [
                TextButton(onPressed: () => Navigator.pop(x, false), child: Text(t('إلغاء', 'Annuler'))),
                FilledButton(
                    style: danger ? FilledButton.styleFrom(backgroundColor: Theme.of(x).colorScheme.error) : null,
                    onPressed: () => Navigator.pop(x, true),
                    child: Text(ok ?? t('تأكيد', 'Confirmer'))),
              ],
            )) ??
    false;

/// Saisie d'un texte court. Renvoie null si annulé ou vide.
Future<String?> askText(BuildContext c, String title, {String initial = '', int lines = 1, bool allowEmpty = false}) async {
  final ctl = TextEditingController(text: initial);
  final r = await showDialog<String>(
      context: c,
      builder: (x) => AlertDialog(
            title: Text(title),
            content: SizedBox(
                width: 420,
                child: TextField(
                    controller: ctl,
                    autofocus: true,
                    minLines: lines,
                    maxLines: lines == 1 ? 1 : lines + 4,
                    onSubmitted: lines == 1 ? (v) => Navigator.pop(x, v) : null)),
            actions: [
              TextButton(onPressed: () => Navigator.pop(x), child: Text(t('إلغاء', 'Annuler'))),
              FilledButton(onPressed: () => Navigator.pop(x, ctl.text), child: Text(t('حفظ', 'Enregistrer'))),
            ],
          ));
  final v = r?.trim();
  return v == null || (v.isEmpty && !allowEmpty) ? null : v;
}

Future<T?> go<T>(BuildContext c, Widget page) => Navigator.push<T>(c, MaterialPageRoute(builder: (_) => page));

/// Affiche une valeur asynchrone avec attente et erreur lisibles.
class Async<T> extends StatelessWidget {
  final AsyncValue<T> value;
  final Widget Function(T) builder;
  const Async(this.value, this.builder, {super.key});
  @override
  Widget build(BuildContext context) => switch (value) {
        AsyncValue<T>(:final value?, hasValue: true) => builder(value),
        AsyncError(:final error) => Center(child: Text('${t('تعذّر تحميل البيانات', 'Chargement impossible')}\n$error')),
        _ => const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
      };
}

class Empty extends StatelessWidget {
  final String text, image;
  final Widget? action;
  const Empty(this.text, {super.key, this.image = 'open-book', this.action});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Art(image, size: 80),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
            if (action != null) Padding(padding: const EdgeInsets.only(top: 16), child: action),
          ]),
        ),
      );
}

/// Contenu centré à largeur confortable de lecture.
class Body extends StatelessWidget {
  final List<Widget> children;
  final double max;
  const Body({super.key, required this.children, this.max = 1100});
  @override
  Widget build(BuildContext context) => SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: max),
            child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [for (final c in children) Padding(padding: const EdgeInsets.only(bottom: 14), child: c)]),
          ),
        ),
      );
}
