import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../core/arabic.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../animator/animator_page.dart';
import '../lesson/session_controller.dart';
import '../timer/session_engine.dart';
import '../timer/timer_widgets.dart';

enum BoardMode {
  board('السبورة الرقمية', 'Tableau numérique', Icons.co_present_outlined),
  tv('التلفاز', 'Télévision', Icons.tv_rounded),
  projector('جهاز العرض', 'Vidéoprojecteur', Icons.videocam_outlined);

  final String ar, fr;
  final IconData icon;
  const BoardMode(this.ar, this.fr, this.icon);
}

/// Affichage collectif plein écran.
/// - tableau : fond vert sombre, commandes tactiles toujours visibles ;
/// - TV : très gros caractères, marges de sécurité, commandes à la télécommande ;
/// - projecteur : fond blanc, contraste maximal dans une salle éclairée.
class BoardPage extends ConsumerStatefulWidget {
  final BoardMode mode;
  final bool guarded;
  const BoardPage(this.mode, {super.key, this.guarded = false});
  @override
  ConsumerState<BoardPage> createState() => _BoardPageState();
}

class _BoardPageState extends ConsumerState<BoardPage> {
  bool _aids = false;
  late bool _controls = widget.mode == BoardMode.board;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (widget.mode != BoardMode.board) {
      SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    }
    WakelockPlus.enable().ignore();
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([]);
    WakelockPlus.disable().ignore();
    super.dispose();
  }

  KeyEventResult _key(FocusNode n, KeyEvent k) {
    if (k is! KeyDownEvent) return KeyEventResult.ignored;
    final ctl = ref.read(sessionProvider.notifier), key = k.logicalKey;
    if (key == LogicalKeyboardKey.mediaPlayPause || key == LogicalKeyboardKey.space) {
      ctl.toggle();
    } else if (key == LogicalKeyboardKey.pageDown || key == LogicalKeyboardKey.mediaTrackNext) {
      ctl.next();
    } else if (key == LogicalKeyboardKey.pageUp || key == LogicalKeyboardKey.mediaTrackPrevious) {
      ctl.previous();
    } else if (!_controls &&
        (key == LogicalKeyboardKey.select ||
            key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.arrowDown ||
            key == LogicalKeyboardKey.arrowUp)) {
      setState(() => _controls = true);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sessionProvider);
    final dark = widget.mode != BoardMode.projector;
    final theme = buildTheme(dark: dark);
    final bg = switch (widget.mode) {
      BoardMode.board => C.board,
      BoardMode.tv => const Color(0xFF06110E),
      BoardMode.projector => Colors.white,
    };
    return Guard(
      on: widget.guarded,
      child: Ar(
        child: Theme(
          data: theme.copyWith(
              scaffoldBackgroundColor: bg, colorScheme: theme.colorScheme.copyWith(surface: bg)),
          child: Focus(
            autofocus: true,
            onKeyEvent: _key,
            child: Scaffold(
              body: s == null
                  ? const Empty('شكرًا لكم على مشاركتكم!', image: 'clapping-hands')
                  : GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _controls = !_controls),
                      child: SafeArea(
                          child: Padding(
                              padding: EdgeInsets.all(widget.mode == BoardMode.tv ? 36 : 14), child: Builder(
                                  builder: (c) => MediaQuery.withNoTextScaling(child: _content(c, s)))))),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, LiveSession s) {
    final e = s.engine, size = MediaQuery.sizeOf(context);
    final land = size.width > size.height;
    // Taille du texte proportionnelle à l'écran, donc lisible du fond de la classe.
    final u = (land ? size.height / 100 : size.width / 62).clamp(4.0, 16.0);
    final color = Theme.of(context).colorScheme;
    final body = switch (s.step.key) {
      'welcome' => s.topic.title,
      'present' => s.text('sit'),
      'conclusion' => 'ماذا نستنتج؟',
      _ => s.text('q'),
    };
    final middle = Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      if (s.step.key == 'welcome' || s.step.key == 'present' || land) Flexible(child: Scene(s.topic, height: u * 24)),
      SizedBox(height: u * 2),
      Flexible(
          flex: 3,
          child: FittedBox(
              fit: BoxFit.scaleDown,
              child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: land ? size.width * .6 : size.width - 40),
                  child: Text(body,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: u * (body.length > 90 ? 5 : 7), fontWeight: FontWeight.w800, height: 1.4))))),
      if (_aids)
        Padding(
          padding: EdgeInsets.only(top: u * 1.5),
          child: Text(
              s.step.key == 'conclusion' ? s.text('con') : s.topic.keywords.join('  •  '),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: u * 3.6, color: color.tertiary)),
        ),
    ]);
    final clock = Column(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
      StepClock(e, size: land ? u * 34 : u * 26),
      SizedBox(height: u * 1.5),
      if (s.animator != null) Text('المنشّط: ${s.animator!.name}', textAlign: TextAlign.center, style: TextStyle(fontSize: u * 3)),
    ]);
    return Column(children: [
      Row(children: [
        Art(s.step.image, size: u * 7),
        SizedBox(width: u * 1.5),
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s.step.ar, style: TextStyle(fontSize: u * 4.6, fontWeight: FontWeight.w800, height: 1.2, color: color.primary)),
          Text(s.step.hintAr, style: TextStyle(fontSize: u * 2.9)),
        ])),
        Text(e.state == RunState.paused ? 'استراحة' : mmss(e.totalRemaining),
            style: TextStyle(fontSize: u * 3.6, fontWeight: FontWeight.w700)),
      ]),
      StepsBar(e, height: u * 1.6),
      Expanded(
          child: land
              ? Row(children: [Expanded(flex: 7, child: middle), SizedBox(width: u * 2), Expanded(flex: 3, child: clock)])
              : Column(children: [Expanded(child: middle), clock])),
      if (_controls)
        FocusTraversalGroup(
          child: Wrap(spacing: 10, runSpacing: 8, alignment: WrapAlignment.center, children: [
            const TimerControls(full: false),
            FilledButton.tonalIcon(
                onPressed: () => setState(() => _aids = !_aids),
                icon: Icon(_aids ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                label: Text(_aids ? 'إخفاء المساعدة' : 'إظهار المساعدة')),
            OutlinedButton.icon(
                onPressed: () => Navigator.maybePop(context), icon: const Icon(Icons.close_fullscreen), label: const Text('خروج')),
          ]),
        ),
    ]);
  }
}
