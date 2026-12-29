import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/arabic.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../animator/animator_page.dart';
import '../lesson/session_controller.dart';
import '../timer/timer_widgets.dart';

/// « أنا أشارك » : huit façons de participer, utilisables sur un seul écran pour toute la classe.
class ParticipantsPage extends ConsumerWidget {
  final bool guarded;
  const ParticipantsPage({super.key, this.guarded = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sessionProvider);
    final think = Tile(
        title: 'أفكّر',
        subtitle: 'أحتاج إلى دقيقة هادئة قبل الكلام',
        image: 'thinking-face',
        color: const Color(0xFF55707A),
        onTap: () => _think(context, s));
    return Guard(
      on: guarded,
      child: Ar(
        child: Scaffold(
          appBar: AppBar(title: const Text('أنا أشارك')),
          body: Body(children: [
            if (s != null)
              Panel(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(s.text('q'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, height: 1.5)),
                const SizedBox(height: 8),
                StepsBar(s.engine),
                Text('${s.step.ar} • ${mmss(s.engine.stepRemaining)}', textAlign: TextAlign.center),
              ])),
            const Text('كيف تريد أن تشارك الآن؟', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            TileGrid(children: [
              think,
              for (final c in partCards)
                Tile(title: c.prompt, subtitle: c.ar, image: c.image, color: Color(c.color), onTap: () => _open(context, c)),
            ]),
          ]),
        ),
      ),
    );
  }

  void _think(BuildContext context, LiveSession? s) => _sheet(context, const Color(0xFF55707A), 'thinking-face', 'أفكّر', [
        'ماذا أعرف عن الموضوع؟',
        'ما رأيي أنا؟',
        'ما السبب؟',
        'هل عندي مثال من حياتي؟',
        if (s != null) 'كلمات قد تفيدني: ${s.topic.keywords.join('، ')}',
      ]);

  void _open(BuildContext context, PartCard c) => _sheet(context, Color(c.color), c.image, c.prompt, c.starters);

  void _sheet(BuildContext context, Color color, String image, String title, List<String> lines) => showDialog<void>(
      context: context,
      builder: (x) => Ar(
            child: Dialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26), side: BorderSide(color: color, width: 5)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Art(image, size: 84),
                    Text(title, style: TextStyle(fontFamily: 'Lalezar', fontSize: 34, color: color)),
                    const SizedBox(height: 12),
                    for (final l in lines)
                      Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(children: [
                            Expanded(child: Text(l, style: const TextStyle(fontSize: 23, height: 1.4))),
                            SpeakButton(l)
                          ])),
                    const SizedBox(height: 14),
                    FilledButton(autofocus: true, onPressed: () => Navigator.pop(x), child: const Text('أنا جاهز، أرفع يدي')),
                  ]),
                ),
              ),
            ),
          ));
}
