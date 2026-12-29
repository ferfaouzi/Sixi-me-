import 'dart:async';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/arabic.dart';
import '../../core/platform.dart';
import '../../core/providers.dart';
import '../../models/models.dart';
import '../timer/session_engine.dart';

class Talk {
  final int id, studentId, at;
  final String card;
  const Talk(this.id, this.studentId, this.card, this.at);
}

/// État de la séance en cours, partagé par tous les modes d'affichage.
class LiveSession {
  final int? id; // null = entraînement, rien n'est enregistré
  final Topic topic;
  final SessionEngine engine;
  final List<Student> students;
  final Set<int> absent;
  final Student? animator;
  final int? classId;
  final int level;
  final Map<String, dynamic> script;
  final List<Talk> talks;
  final bool helpAsked;
  final int rev;
  const LiveSession({
    required this.id,
    required this.topic,
    required this.engine,
    required this.students,
    required this.absent,
    required this.animator,
    required this.classId,
    required this.level,
    required this.script,
    this.talks = const [],
    this.helpAsked = false,
    this.rev = 0,
  });
  LiveSession copy({List<Talk>? talks, bool? helpAsked, Student? animator, int? level, Set<int>? absent}) =>
      LiveSession(
        id: id,
        topic: topic,
        engine: engine,
        students: students,
        absent: absent ?? this.absent,
        animator: animator ?? this.animator,
        classId: classId,
        level: level ?? this.level,
        script: script,
        talks: talks ?? this.talks,
        helpAsked: helpAsked ?? this.helpAsked,
        rev: rev + 1,
      );

  List<Student> get participants =>
      students.where((s) => s.id != animator?.id && !absent.contains(s.id)).toList();
  Map<int, int> get counts {
    final m = <int, int>{};
    for (final x in talks) {
      m[x.studentId] = (m[x.studentId] ?? 0) + 1;
    }
    return m;
  }

  List<Student> get silent {
    final c = counts;
    return participants.where((s) => !c.containsKey(s.id)).toList();
  }

  /// Texte préparé par l'enseignante, sinon celui de la fiche.
  String text(String key) {
    final v = script[key];
    return v is String && v.trim().isNotEmpty ? v : topic.s(key);
  }

  StepDef get step => lessonSteps[engine.index];
}

class SessionCtl extends Notifier<LiveSession?> {
  Timer? _timer;
  int _sinceSave = 0;

  /// Dernier signal du chronomètre, pour l'alerte visuelle.
  EngineEvent lastEvent = EngineEvent.none;

  @override
  LiveSession? build() {
    ref.onDispose(() => _timer?.cancel());
    return null;
  }

  Future<void> begin({
    required Topic topic,
    int? classId,
    Student? animator,
    int? planId,
    int level = 1,
    Map<String, dynamic> script = const {},
    bool practice = false,
    List<int>? planned,
  }) async {
    final repo = ref.read(repoProvider), clock = ref.read(clockProvider);
    final engine = SessionEngine(
        clock: clock, planned: planned, autoAdvance: practice || ref.read(settingsProvider).autoAdvance);
    final id = practice
        ? null
        : await repo.createSession(
            classId: classId,
            topicId: topic.id,
            animatorId: animator?.id,
            planId: planId,
            level: level,
            engine: engine.toJson(),
            script: script);
    lastEvent = EngineEvent.none;
    state = LiveSession(
      id: id,
      topic: topic,
      engine: engine,
      students: classId == null ? const [] : await repo.students(classId),
      absent: classId == null ? const {} : await repo.absentOn(classId, dateStr(clock())),
      animator: animator,
      classId: classId,
      level: level,
      script: script,
    );
    _run();
  }

  /// Recharge une séance interrompue (application fermée, appareil redémarré).
  Future<bool> restore() async {
    if (state != null) return true;
    final repo = ref.read(repoProvider), clock = ref.read(clockProvider);
    final r = await repo.liveSession();
    if (r == null) return false;
    final topic = await repo.topic(r['topic_id'] as int);
    if (topic == null) return false;
    final classId = r['class_id'] as int?;
    final students = classId == null ? <Student>[] : await repo.students(classId);
    state = LiveSession(
      id: r['id'] as int,
      topic: topic,
      engine: SessionEngine.fromJson(r['engine'] as String, clock: clock),
      students: students,
      absent: classId == null ? const {} : await repo.absentOn(classId, dateStr(clock())),
      animator: students.where((s) => s.id == r['animator_id']).firstOrNull,
      classId: classId,
      level: r['level'] as int,
      script: jsonDecode(r['script'] as String) as Map<String, dynamic>,
      talks: [
        for (final i in await repo.interventions(r['id'] as int))
          Talk(i['id'] as int, i['student_id'] as int, i['card'] as String, i['at_sec'] as int)
      ],
    );
    _run();
    return true;
  }

  void _run() {
    _timer?.cancel();
    _sinceSave = 0;
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => onTimer());
  }

  /// Public pour les tests, qui avancent l'horloge eux-mêmes.
  void onTimer() {
    final s = state;
    if (s == null || s.engine.state != RunState.running) return;
    final before = s.engine.stepSpent;
    _signal(s.engine.tick());
    if (s.engine.stepSpent != before || s.engine.state != RunState.running) state = s.copy();
    if (++_sinceSave >= 10) _save();
  }

  void _signal(EngineEvent e) {
    if (e == EngineEvent.none) return;
    lastEvent = e;
    if (ref.read(settingsProvider).sound) Native.chime(e != EngineEvent.warning);
    _save();
  }

  void _save() {
    _sinceSave = 0;
    final s = state;
    if (s?.id != null) ref.read(repoProvider).saveEngine(s!.id!, s.engine.toJson());
  }

  void _do(void Function(SessionEngine e) f) {
    final s = state;
    if (s == null) return;
    f(s.engine);
    state = s.copy();
    _save();
  }

  void toggle() => _do((e) => e.state == RunState.running ? e.pause() : e.start());
  void pause() => _do((e) => e.pause());
  void next() => _do((e) => _signal(e.next()));
  void previous() => _do((e) => e.previous());
  void goTo(int i) => _do((e) => e.goTo(i));
  void adjust(int sec) => _do((e) => e.adjust(sec));
  void setAuto(bool v) => _do((e) => e.autoAdvance = v);
  void askHelp(bool v) {
    if (state != null) state = state!.copy(helpAsked: v);
  }

  Future<void> setLevel(int v) async {
    final s = state;
    if (s == null) return;
    state = s.copy(level: v);
    if (s.id != null) await ref.read(repoProvider).updateSession(s.id!, {'level': v});
  }

  Future<void> addTalk(int studentId, String card) async {
    final s = state;
    if (s == null) return;
    final at = s.engine.totalSpent;
    final id = s.id == null
        ? -s.talks.length - 1
        : await ref.read(repoProvider).addIntervention(s.id!, studentId, card, at);
    // La séance a pu être fermée pendant l'écriture.
    final now = state;
    if (now == null || now.id != s.id) return;
    state = now.copy(talks: [...now.talks, Talk(id, studentId, card, at)]);
  }

  Future<void> undoTalk() async {
    final s = state;
    if (s == null || s.talks.isEmpty) return;
    final last = s.talks.last;
    state = s.copy(talks: s.talks.sublist(0, s.talks.length - 1));
    if (s.id != null) await ref.read(repoProvider).deleteIntervention(last.id);
  }

  /// Termine et enregistre. Renvoie l'identifiant pour l'évaluation d'après séance.
  Future<int?> finish() async {
    final s = state;
    _timer?.cancel();
    if (s == null) return null;
    s.engine.pause();
    if (s.id != null) await ref.read(repoProvider).finishSession(s.id!, s.engine);
    state = null;
    return s.id;
  }

  Future<void> abort() async {
    final s = state;
    _timer?.cancel();
    state = null;
    if (s?.id != null) {
      await ref.read(repoProvider).updateSession(s!.id!,
          {'status': 'aborted', 'ended_at': DateTime.now().toIso8601String(), 'engine': s.engine.toJson()});
    }
  }
}

final sessionProvider = NotifierProvider<SessionCtl, LiveSession?>(SessionCtl.new);
