import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';
import '../core/arabic.dart';
import '../database/app_database.dart';
import '../features/lesson/turns.dart';
import '../features/timer/session_engine.dart';
import '../models/models.dart';

const firstCustomTopicId = 1000;

class RestoreException implements Exception {
  final String code; // format | checksum | version
  RestoreException(this.code);
}

class ImportResult {
  final int added, duplicates;
  const ImportResult(this.added, this.duplicates);
}

/// Accès unique aux données locales. Aucune méthode n'utilise le réseau.
class Repository {
  final Database db;

  /// Appelé après chaque écriture pour rafraîchir l'interface.
  void Function() onChange = () {};
  Repository(this.db);

  // ---------- Réglages ----------
  Future<Map<String, String>> settings() async =>
      {for (final r in await db.query('settings')) r['key'] as String: r['value'] as String};
  Future<void> setSetting(String k, String v) =>
      db.insert('settings', {'key': k, 'value': v}, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<Map<String, Object?>> teacher() async => (await db.query('teachers_local')).first;
  Future<void> updateTeacher(Map<String, Object?> v) async {
    await db.update('teachers_local', v);
    onChange();
  }

  // ---------- Sujets ----------
  /// Installe ou met à jour la bibliothèque fournie, sans toucher aux sujets personnalisés.
  Future<void> syncLibrary(List<Topic> topics, String version) async {
    if ((await settings())['library_version'] == version) return;
    await db.transaction((tx) async {
      final b = tx.batch();
      for (final t in topics) {
        final row = _topicRow(t);
        // Pas de « ON CONFLICT … DO UPDATE » : inconnu du SQLite d'Android 10 et antérieurs.
        // Pas de « OR REPLACE » non plus : il effacerait en cascade les séances du sujet.
        b.insert('topics', {...row, 'id': t.id, 'custom': 0}, conflictAlgorithm: ConflictAlgorithm.ignore);
        b.update('topics', {for (final k in ['title', 'category_id', 'difficulty', 'search', 'payload']) k: row[k]},
            where: 'id=?', whereArgs: [t.id]);
        _vocab(b, t);
      }
      b.insert('settings', {'key': 'library_version', 'value': version},
          conflictAlgorithm: ConflictAlgorithm.replace);
      await b.commit(noResult: true);
    });
  }

  void _vocab(Batch b, Topic t) {
    b.delete('vocabulary', where: 'topic_id=?', whereArgs: [t.id]);
    for (final w in t.words) {
      b.insert('vocabulary',
          {'topic_id': t.id, 'word': w.$1, 'meaning': w.$2, 'search': normalizeAr('${w.$1} ${w.$2}')});
    }
  }

  Map<String, Object?> _topicRow(Topic t) => t.toRow()
    ..['search'] = normalizeAr('${t.title} ${t.keywords.join(' ')} ${t.acts.join(' ')} ${t.mainQuestion}');

  Future<List<Topic>> topics() async =>
      (await db.query('topics', orderBy: 'id')).map(Topic.fromRow).toList();
  Future<Topic?> topic(int id) async {
    final r = await db.query('topics', where: 'id=?', whereArgs: [id]);
    return r.isEmpty ? null : Topic.fromRow(r.first);
  }

  /// Crée (id null) ou modifie un sujet personnalisé.
  Future<int> saveCustomTopic({int? id, required String title, required String cat, required int difficulty,
      required Map<String, dynamic> data}) async {
    if (id != null && id < firstCustomTopicId) throw ArgumentError('Sujet fourni : à dupliquer avant modification');
    final res = await db.transaction((tx) async {
      final max = Sqflite.firstIntValue(await tx.rawQuery('SELECT MAX(id) FROM topics')) ?? 0;
      final tid = id ?? (max < firstCustomTopicId ? firstCustomTopicId : max + 1);
      final t = Topic(id: tid, title: title.trim(), cat: cat, difficulty: difficulty, custom: true, d: data);
      if (id == null) {
        await tx.insert('topics', _topicRow(t));
      } else {
        await tx.update('topics', _topicRow(t), where: 'id=?', whereArgs: [id]);
      }
      final b = tx.batch();
      _vocab(b, t);
      await b.commit(noResult: true);
      return tid;
    });
    onChange();
    return res;
  }

  Future<void> deleteCustomTopic(int id) async {
    await db.delete('topics', where: 'id=? AND custom=1', whereArgs: [id]);
    onChange();
  }

  // ---------- Vocabulaire ----------
  Future<List<Map<String, Object?>>> searchVocabulary(String q, {int limit = 300}) => db.rawQuery(
      'SELECT v.*, t.title FROM vocabulary v LEFT JOIN topics t ON t.id=v.topic_id '
      'WHERE v.search LIKE ? GROUP BY v.search ORDER BY v.search LIMIT ?',
      ['%${normalizeAr(q)}%', limit]);
  Future<List<Map<String, Object?>>> expressions() => db.query('expressions', orderBy: 'id');
  Future<void> addExpression(String skill, String body) async {
    await db.insert('expressions', {'skill': skill, 'body': body.trim(), 'custom': 1},
        conflictAlgorithm: ConflictAlgorithm.ignore);
    onChange();
  }

  Future<void> deleteExpression(int id) async {
    await db.delete('expressions', where: 'id=? AND custom=1', whereArgs: [id]);
    onChange();
  }

  // ---------- Classes et élèves ----------
  Future<List<SchoolClass>> classes() async =>
      (await db.query('classes', orderBy: 'id')).map(SchoolClass.fromRow).toList();
  Future<int> addClass(String name, String year, {bool demo = false}) async {
    final id = await db.insert('classes', {'name': name.trim(), 'school_year': year.trim(), 'demo': demo ? 1 : 0});
    onChange();
    return id;
  }

  Future<void> renameClass(int id, String name, String year) async {
    await db.update('classes', {'name': name.trim(), 'school_year': year.trim()}, where: 'id=?', whereArgs: [id]);
    onChange();
  }

  Future<void> deleteClass(int id) async {
    await db.delete('classes', where: 'id=?', whereArgs: [id]);
    onChange();
  }

  /// Toujours triés par ordre alphabétique arabe.
  Future<List<Student>> students(int classId) async =>
      (await db.query('students', where: 'class_id=?', whereArgs: [classId])).map(Student.fromRow).toList()
        ..sort((a, b) => compareAr(a.name, b.name));

  /// Ajoute des élèves ; ignore les vides et les doublons (comparaison sans tachkil ni hamza).
  Future<ImportResult> addStudents(int classId, List<String> names) async {
    var added = 0, dup = 0;
    await db.transaction((tx) async {
      final seen = {
        for (final r in await tx.query('students', where: 'class_id=?', whereArgs: [classId]))
          normalizeAr(r['name'] as String)
      };
      for (final raw in names) {
        final n = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (n.isEmpty) continue;
        if (!seen.add(normalizeAr(n))) {
          dup++;
          continue;
        }
        await tx.insert('students', {'class_id': classId, 'name': n});
        added++;
      }
    });
    onChange();
    return ImportResult(added, dup);
  }

  Future<void> updateStudent(int id, Map<String, Object?> v) async {
    await db.update('students', v, where: 'id=?', whereArgs: [id]);
    onChange();
  }

  Future<void> deleteStudent(int id) async {
    await db.delete('students', where: 'id=?', whereArgs: [id]);
    onChange();
  }

  // ---------- Présences ----------
  Future<Set<int>> absentOn(int classId, String day) async => {
        for (final r in await db.query('attendance',
            where: 'class_id=? AND day=? AND present=0', whereArgs: [classId, day]))
          r['student_id'] as int
      };
  Future<void> setPresence(int classId, int studentId, String day, bool present) async {
    await db.insert('attendance',
        {'class_id': classId, 'student_id': studentId, 'day': day, 'present': present ? 1 : 0},
        conflictAlgorithm: ConflictAlgorithm.replace);
    onChange();
  }

  /// Marque l'absence et garde la priorité de l'élève pour son retour.
  Future<void> deferForAbsence(int classId, int studentId, String day) async {
    await db.update('students', {'deferred': 1}, where: 'id=?', whereArgs: [studentId]);
    await setPresence(classId, studentId, day, false);
  }

  Future<Map<int, TurnInfo>> turnHistory(int classId) async => {
        for (final r in await db.rawQuery(
            'SELECT animator_id a, COUNT(*) c, MAX(started_at) m FROM lesson_sessions '
            "WHERE class_id=? AND status='done' AND animator_id IS NOT NULL GROUP BY animator_id",
            [classId]))
          r['a'] as int: TurnInfo(r['c'] as int, DateTime.tryParse(r['m'] as String))
      };

  // ---------- Préparation ----------
  Future<int> savePlan({int? id, int? classId, required int topicId, int? animatorId, required String day,
      required int level, required Map<String, dynamic> script}) async {
    final v = {
      'class_id': classId,
      'topic_id': topicId,
      'animator_id': animatorId,
      'day': day,
      'level': level,
      'script': jsonEncode(script)
    };
    final r = id == null
        ? await db.insert('lesson_plans', v)
        : (await db.update('lesson_plans', v, where: 'id=?', whereArgs: [id]), id).$2;
    onChange();
    return r;
  }

  Future<List<Map<String, Object?>>> plans() => db.rawQuery(
      'SELECT p.*, t.title, c.name class_name, s.name animator FROM lesson_plans p JOIN topics t ON t.id=p.topic_id '
      'LEFT JOIN classes c ON c.id=p.class_id LEFT JOIN students s ON s.id=p.animator_id ORDER BY p.done, p.day, p.id');
  Future<void> deletePlan(int id) async {
    await db.delete('lesson_plans', where: 'id=?', whereArgs: [id]);
    onChange();
  }

  // ---------- Séances ----------
  Future<int> createSession({int? classId, required int topicId, int? animatorId, int? planId, required int level,
      required String engine, required Map<String, dynamic> script}) async {
    // Une seule séance en cours à la fois.
    await db.update('lesson_sessions', {'status': 'aborted', 'ended_at': DateTime.now().toIso8601String()},
        where: "status='live'");
    final id = await db.insert('lesson_sessions', {
      'class_id': classId,
      'topic_id': topicId,
      'animator_id': animatorId,
      'plan_id': planId,
      'level': level,
      'status': 'live',
      'started_at': DateTime.now().toIso8601String(),
      'engine': engine,
      'script': jsonEncode(script),
    });
    onChange();
    return id;
  }

  Future<void> saveEngine(int id, String engine) =>
      db.update('lesson_sessions', {'engine': engine}, where: 'id=?', whereArgs: [id]);
  Future<void> updateSession(int id, Map<String, Object?> v) async {
    await db.update('lesson_sessions', v, where: 'id=?', whereArgs: [id]);
    onChange();
  }

  Future<Map<String, Object?>?> liveSession() async {
    final r = await db.query('lesson_sessions', where: "status='live'", orderBy: 'id DESC', limit: 1);
    return r.isEmpty ? null : r.first;
  }

  Future<void> finishSession(int id, SessionEngine e) async {
    await db.transaction((tx) async {
      final s = (await tx.query('lesson_sessions', where: 'id=?', whereArgs: [id])).first;
      await tx.update('lesson_sessions',
          {'status': 'done', 'ended_at': DateTime.now().toIso8601String(), 'engine': e.toJson()},
          where: 'id=?', whereArgs: [id]);
      for (var i = 0; i < e.stepCount; i++) {
        await tx.insert(
            'session_steps',
            {
              'session_id': id,
              'idx': i,
              'step_key': i < lessonSteps.length ? lessonSteps[i].key : 'step$i',
              'planned_sec': e.planned[i],
              'spent_sec': e.spentMs[i] ~/ 1000
            },
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      if (s['animator_id'] != null) {
        await tx.update('students', {'deferred': 0}, where: 'id=?', whereArgs: [s['animator_id']]);
      }
      if (s['plan_id'] != null) {
        await tx.update('lesson_plans', {'done': 1}, where: 'id=?', whereArgs: [s['plan_id']]);
      }
    });
    onChange();
  }

  Future<List<Map<String, Object?>>> sessionLog({int? classId}) => db.rawQuery(
      'SELECT s.*, t.title, c.name class_name, a.name animator, '
      '(SELECT COUNT(*) FROM interventions i WHERE i.session_id=s.id) talks, '
      '(SELECT COUNT(DISTINCT student_id) FROM interventions i WHERE i.session_id=s.id) speakers, '
      '(SELECT SUM(spent_sec) FROM session_steps x WHERE x.session_id=s.id) spent '
      'FROM lesson_sessions s JOIN topics t ON t.id=s.topic_id LEFT JOIN classes c ON c.id=s.class_id '
      "LEFT JOIN students a ON a.id=s.animator_id WHERE s.status<>'live' ${classId == null ? '' : 'AND s.class_id=?'} "
      'ORDER BY s.started_at DESC',
      [?classId]);
  Future<void> deleteSession(int id) async {
    await db.delete('lesson_sessions', where: 'id=?', whereArgs: [id]);
    onChange();
  }

  Future<int> addIntervention(int sessionId, int studentId, String card, int atSec) => db.insert(
      'interventions', {'session_id': sessionId, 'student_id': studentId, 'card': card, 'at_sec': atSec});
  Future<void> deleteIntervention(int id) => db.delete('interventions', where: 'id=?', whereArgs: [id]);
  Future<List<Map<String, Object?>>> interventions(int sessionId) =>
      db.query('interventions', where: 'session_id=?', whereArgs: [sessionId], orderBy: 'id');

  // ---------- Évaluation ----------
  Future<List<Criterion>> criteria(String grid) async =>
      (await db.query('evaluation_criteria', where: 'grid=?', whereArgs: [grid], orderBy: 'position,id'))
          .map(Criterion.fromRow)
          .toList();
  Future<void> saveCriteria(String grid, List<(String, double, double)> rows) async {
    await db.transaction((tx) async {
      await tx.delete('evaluation_criteria', where: 'grid=?', whereArgs: [grid]);
      for (var i = 0; i < rows.length; i++) {
        await tx.insert('evaluation_criteria', {
          'grid': grid,
          'label': rows[i].$1.trim(),
          'max_points': rows[i].$2,
          'coef': rows[i].$3,
          'position': i
        });
      }
    });
    onChange();
  }

  Future<void> resetCriteria(String grid) async {
    await db.delete('evaluation_criteria', where: 'grid=?', whereArgs: [grid]);
    await insertDefaultCriteria(db, grid);
    onChange();
  }

  /// scores : [{label, points, max, coef}] figés, pour que changer la grille ne fausse pas l'historique.
  Future<void> saveEvaluation({required int sessionId, required int studentId, required String grid,
      required List<Map<String, dynamic>> scores, int? quality, String note = ''}) async {
    double sum(double Function(Map<String, dynamic>) f) => scores.fold(0.0, (a, m) => a + f(m));
    final total = sum((m) => (m['points'] as num) * (m['coef'] as num).toDouble());
    final out = sum((m) => (m['max'] as num) * (m['coef'] as num).toDouble());
    await db.insert(
        'evaluations',
        {
          'session_id': sessionId,
          'student_id': studentId,
          'grid': grid,
          'scores': jsonEncode(scores),
          'total': total,
          'out_of': out,
          'quality': quality ?? qualitativeIndex(out == 0 ? 0 : total / out),
          'note': note,
          'created_at': DateTime.now().toIso8601String()
        },
        conflictAlgorithm: ConflictAlgorithm.replace);
    onChange();
  }

  Future<List<Map<String, Object?>>> evaluations({int? studentId, int? classId, int? sessionId}) => db.rawQuery(
      'SELECT e.*, s.name student, t.title, l.started_at FROM evaluations e JOIN students s ON s.id=e.student_id '
      'JOIN lesson_sessions l ON l.id=e.session_id JOIN topics t ON t.id=l.topic_id WHERE 1=1 '
      '${studentId == null ? '' : 'AND e.student_id=? '}${classId == null ? '' : 'AND s.class_id=? '}'
      '${sessionId == null ? '' : 'AND e.session_id=? '}ORDER BY e.created_at',
      [?studentId, ?classId, ?sessionId]);

  // ---------- Encouragements ----------
  Future<void> awardBadge(int studentId, String badge, {int? sessionId}) async {
    await db.insert(
        'student_progress',
        {
          'student_id': studentId,
          'session_id': sessionId,
          'badge_id': badge,
          'created_at': DateTime.now().toIso8601String()
        },
        conflictAlgorithm: ConflictAlgorithm.ignore);
    onChange();
  }

  Future<List<Map<String, Object?>>> badgesOf(int studentId) =>
      db.query('student_progress', where: 'student_id=?', whereArgs: [studentId], orderBy: 'id');

  /// Une ligne par élève pour le suivi et les exports.
  Future<List<Map<String, Object?>>> classSummary(int classId) async {
    final rows = await db.rawQuery(
        'SELECT s.id, s.name, s.animator_level, s.note, '
        "(SELECT COUNT(*) FROM lesson_sessions l WHERE l.animator_id=s.id AND l.status='done') turns, "
        '(SELECT COUNT(*) FROM interventions i WHERE i.student_id=s.id) talks, '
        '(SELECT COUNT(*) FROM attendance a WHERE a.student_id=s.id AND a.present=0) absences, '
        '(SELECT COUNT(*) FROM student_progress p WHERE p.student_id=s.id) badges, '
        '(SELECT AVG(e.total/e.out_of) FROM evaluations e WHERE e.student_id=s.id AND e.out_of>0) ratio '
        'FROM students s WHERE s.class_id=?',
        [classId]);
    return rows.toList()..sort((a, b) => compareAr(a['name'] as String, b['name'] as String));
  }

  // ---------- Sauvegarde ----------
  /// Exporte toutes les données de l'enseignante. Le PIN n'est jamais exporté.
  Future<String> exportBackup() async {
    final data = <String, dynamic>{};
    for (final tbl in allTables) {
      if (tbl == 'backups' || tbl == 'topic_categories' || tbl == 'badges') continue;
      var rows = await db.query(tbl);
      if (tbl == 'topics') rows = rows.where((r) => r['custom'] == 1).toList();
      if (tbl == 'vocabulary') rows = rows.where((r) => (r['topic_id'] as int? ?? 0) >= firstCustomTopicId).toList();
      if (tbl == 'teachers_local') {
        rows = [for (final r in rows) {'id': r['id'], 'name': r['name'], 'school': r['school']}];
      }
      if (tbl == 'settings') rows = rows.where((r) => r['key'] != 'library_version').toList();
      data[tbl] = rows;
    }
    final body = jsonEncode(data);
    return jsonEncode({
      'app': 'petit_animateur',
      'db': dbVersion,
      'created_at': DateTime.now().toIso8601String(),
      'sha256': sha256.convert(utf8.encode(body)).toString(),
      'data': body
    });
  }

  /// Remplace les données locales. Tout ou rien : en cas d'erreur, rien n'est modifié.
  Future<void> restoreBackup(String text) async {
    final Map<String, dynamic> outer, data;
    try {
      outer = jsonDecode(text) as Map<String, dynamic>;
      if (outer['app'] != 'petit_animateur') throw const FormatException();
      final body = outer['data'] as String;
      if (sha256.convert(utf8.encode(body)).toString() != outer['sha256']) throw RestoreException('checksum');
      data = jsonDecode(body) as Map<String, dynamic>;
    } on RestoreException {
      rethrow;
    } catch (_) {
      throw RestoreException('format');
    }
    if ((outer['db'] as int) > dbVersion) throw RestoreException('version');
    await db.transaction((tx) async {
      await _wipe(tx);
      for (final tbl in allTables) {
        for (final r in (data[tbl] as List? ?? const [])) {
          final row = Map<String, Object?>.from(r as Map);
          if (tbl == 'teachers_local') {
            await tx.update(tbl, {'name': row['name'], 'school': row['school']});
          } else {
            await tx.insert(tbl, row, conflictAlgorithm: tbl == 'settings' ? ConflictAlgorithm.replace : null);
          }
        }
      }
    });
    onChange();
  }

  Future<void> _wipe(DatabaseExecutor tx) async {
    for (final tbl in allTables.reversed) {
      if (const ['topic_categories', 'badges', 'teachers_local', 'backups'].contains(tbl)) continue;
      await tx.delete(tbl,
          where: tbl == 'topics'
              ? 'custom=1'
              : tbl == 'vocabulary'
                  ? 'topic_id>=$firstCustomTopicId'
                  : tbl == 'settings'
                      ? "key<>'library_version'"
                      : null);
    }
  }

  /// Efface classes, élèves, séances, évaluations, sujets personnels, réglages et PIN.
  Future<void> eraseEverything() async {
    await db.transaction((tx) async {
      await _wipe(tx);
      await tx.delete('backups');
      await tx.update('teachers_local',
          {'name': '', 'school': '', 'pin_hash': null, 'pin_salt': null, 'recovery_hash': null});
      await insertDefaultCriteria(tx, 'animator');
      await insertDefaultCriteria(tx, 'participant');
      await insertDefaultExpressions(tx);
    });
    onChange();
  }

  Future<void> logBackup(String path, int bytes) => db.insert(
      'backups', {'path': path, 'created_at': DateTime.now().toIso8601String(), 'bytes': bytes},
      conflictAlgorithm: ConflictAlgorithm.replace);
  Future<List<Map<String, Object?>>> backups() => db.query('backups', orderBy: 'id DESC');
  Future<void> forgetBackup(int id) => db.delete('backups', where: 'id=?', whereArgs: [id]);
}
