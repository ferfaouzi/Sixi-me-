import 'dart:convert';

/// Une étape de la séance.
class StepDef {
  final String key, ar, fr, hintAr, image;
  final int seconds;
  const StepDef(this.key, this.ar, this.fr, this.hintAr, this.image, this.seconds);
}

/// Déroulement imposé : 1 + 2 + 1 + 6 + 3 + 2 = 15 minutes.
const lessonSteps = [
  StepDef('welcome', 'الاستعداد والترحيب', 'Accueil', 'المنشّط يرحّب بزملائه', 'waving-hand', 60),
  StepDef('present', 'تقديم الموضوع', 'Présentation du sujet', 'يعرّف بالموضوع ويقدّم وضعية', 'open-book', 120),
  StepDef('question', 'طرح السؤال الرئيسي', 'Question principale', 'يفتح باب النقاش', 'red-question-mark', 60),
  StepDef('debate', 'الحوار والمشاركة', 'Dialogue et participation', 'يستمع، يسأل وينظّم التدخّلات', 'busts-in-silhouette', 360),
  StepDef('solutions', 'مناقشة الآراء والحلول', 'Avis et solutions', 'مقارنة الأفكار واقتراح الحلول', 'light-bulb', 180),
  StepDef('conclusion', 'الاستنتاج والخاتمة', 'Conclusion', 'تلخيص أهمّ الأفكار وتقييم سريع', 'bullseye', 120),
];
const lessonTotalSeconds = 900;

enum RunState { ready, running, paused, finished }

enum EngineEvent { none, warning, stepOver, stepChanged, finished }

/// Chronomètre pédagogique : logique pure, sans Flutter, pilotée par une horloge injectée.
///
/// Le temps se calcule à partir de l'horloge réelle : un appareil lent ou un écran
/// en veille ne fait donc pas dériver la séance.
class SessionEngine {
  final DateTime Function() clock;
  final List<int> planned;
  final List<int> spentMs;
  int index;
  RunState state;
  bool autoAdvance;
  DateTime? _last;
  bool _warned = false, _overSignalled = false;

  SessionEngine({DateTime Function()? clock, List<int>? planned, this.autoAdvance = false})
      : clock = clock ?? DateTime.now,
        planned = planned ?? [for (final s in lessonSteps) s.seconds],
        spentMs = List.filled((planned ?? lessonSteps).length, 0),
        index = 0,
        state = RunState.ready;

  int get stepCount => planned.length;
  int get totalPlanned => planned.fold(0, (a, b) => a + b);
  int get stepSpent => spentMs[index] ~/ 1000;

  /// Négatif en cas de dépassement.
  int get stepRemaining => planned[index] - stepSpent;
  int get totalSpent => spentMs.fold(0, (a, b) => a + b) ~/ 1000;

  /// Temps restant = reste de l'étape en cours + étapes à venir.
  int get totalRemaining {
    if (state == RunState.finished) return 0;
    var r = stepRemaining < 0 ? 0 : stepRemaining;
    for (var i = index + 1; i < stepCount; i++) {
      final left = planned[i] - spentMs[i] ~/ 1000;
      if (left > 0) r += left;
    }
    return r;
  }

  double get stepProgress => planned[index] == 0 ? 1 : (stepSpent / planned[index]).clamp(0, 1);
  double get totalProgress {
    if (state == RunState.finished) return 1;
    final whole = totalSpent + totalRemaining;
    return whole == 0 ? 0 : (totalSpent / whole).clamp(0, 1);
  }

  bool get isLast => index == stepCount - 1;

  void start() {
    if (state == RunState.finished || state == RunState.running) return;
    state = RunState.running;
    _last = clock();
  }

  EngineEvent pause() {
    if (state != RunState.running) return EngineEvent.none;
    final e = tick();
    if (state == RunState.running) state = RunState.paused;
    _last = null;
    return e;
  }

  void resume() => start();

  /// À appeler régulièrement. Renvoie l'évènement le plus important survenu.
  EngineEvent tick() {
    if (state != RunState.running) return EngineEvent.none;
    final now = clock();
    var delta = now.difference(_last ?? now).inMilliseconds;
    _last = now;
    if (delta < 0) delta = 0; // horloge système reculée
    var event = EngineEvent.none;
    while (true) {
      final left = planned[index] * 1000 - spentMs[index];
      if (!autoAdvance || delta < left) {
        spentMs[index] += delta;
        break;
      }
      final used = left > 0 ? left : 0;
      spentMs[index] += used;
      delta -= used;
      if (isLast) {
        state = RunState.finished;
        return EngineEvent.finished;
      }
      _enter(index + 1);
      event = EngineEvent.stepChanged;
    }
    if (!_overSignalled && stepRemaining <= 0) {
      _overSignalled = true;
      _warned = true;
      return EngineEvent.stepOver;
    }
    if (!_warned && stepRemaining <= _warnAt(index)) {
      _warned = true;
      return event == EngineEvent.none ? EngineEvent.warning : event;
    }
    return event;
  }

  int _warnAt(int i) => planned[i] >= 120 ? 30 : 15;

  void _enter(int i) {
    index = i;
    _overSignalled = planned[i] * 1000 - spentMs[i] <= 0;
    _warned = _overSignalled;
  }

  /// Étape suivante ; sur la dernière, termine la séance.
  EngineEvent next() {
    tick();
    if (state == RunState.finished) return EngineEvent.finished;
    if (isLast) {
      state = RunState.finished;
      return EngineEvent.finished;
    }
    _enter(index + 1);
    return EngineEvent.stepChanged;
  }

  /// Étape précédente. Revenir sur une étape épuisée lui rend une minute.
  void previous() {
    tick();
    if (state == RunState.finished) {
      state = RunState.paused;
      _enter(index);
    } else if (index > 0) {
      _enter(index - 1);
    }
    if (stepRemaining < 60) {
      planned[index] = stepSpent + 60;
      _enter(index);
    }
  }

  void goTo(int i) {
    tick();
    if (i < 0 || i >= stepCount) return;
    if (state == RunState.finished) state = RunState.paused;
    _enter(i);
  }

  /// Correction manuelle par l'enseignante (± secondes sur l'étape en cours).
  void adjust(int seconds) {
    tick();
    if (state == RunState.finished) return;
    final v = planned[index] + seconds;
    planned[index] = v < stepSpent ? stepSpent : v;
    _enter(index);
  }

  /// true si l'élève a terminé l'étape bien avant l'heure (il reste > 30 %).
  bool get finishingEarly =>
      state != RunState.ready && planned[index] > 0 && stepRemaining > planned[index] * .3;

  String toJson() => jsonEncode({
        'planned': planned,
        'spentMs': spentMs,
        'index': index,
        'state': state.name,
        'auto': autoAdvance,
      });

  /// Une séance interrompue (fermeture, redémarrage) est toujours restaurée en pause.
  factory SessionEngine.fromJson(String json, {DateTime Function()? clock}) {
    final m = jsonDecode(json) as Map<String, dynamic>;
    final e = SessionEngine(
        clock: clock, planned: (m['planned'] as List).cast<int>().toList(), autoAdvance: m['auto'] == true);
    final spent = (m['spentMs'] as List).cast<int>();
    for (var i = 0; i < e.stepCount && i < spent.length; i++) {
      e.spentMs[i] = spent[i];
    }
    final st = RunState.values.byName(m['state'] as String);
    e.state = st == RunState.running ? RunState.paused : st;
    e._enter((m['index'] as int).clamp(0, e.stepCount - 1));
    return e;
  }
}
