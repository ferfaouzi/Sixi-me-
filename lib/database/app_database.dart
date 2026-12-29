import 'package:sqflite/sqflite.dart';
import '../data/expressions.dart';
import '../models/models.dart';

const dbVersion = 2;

/// Tables dans l'ordre des dépendances (parents d'abord).
const allTables = [
  'settings',
  'teachers_local',
  'topic_categories',
  'topics',
  'classes',
  'students',
  'lesson_plans',
  'lesson_sessions',
  'session_steps',
  'interventions',
  'attendance',
  'evaluation_criteria',
  'evaluations',
  'vocabulary',
  'expressions',
  'badges',
  'student_progress',
  'backups',
];

const _v1 = [
  'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)',
  "CREATE TABLE teachers_local(id INTEGER PRIMARY KEY CHECK(id=1), name TEXT NOT NULL DEFAULT '', school TEXT NOT NULL DEFAULT '', pin_hash TEXT, pin_salt TEXT, recovery_hash TEXT)",
  'CREATE TABLE topic_categories(id TEXT PRIMARY KEY, title_ar TEXT NOT NULL, title_fr TEXT NOT NULL)',
  "CREATE TABLE topics(id INTEGER PRIMARY KEY, title TEXT NOT NULL CHECK(length(trim(title))>0), category_id TEXT NOT NULL REFERENCES topic_categories(id), difficulty INTEGER NOT NULL CHECK(difficulty BETWEEN 1 AND 3), custom INTEGER NOT NULL DEFAULT 0, search TEXT NOT NULL DEFAULT '', payload TEXT NOT NULL)",
  'CREATE INDEX topics_cat ON topics(category_id)',
  "CREATE TABLE classes(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL CHECK(length(trim(name))>0), school_year TEXT NOT NULL DEFAULT '', demo INTEGER NOT NULL DEFAULT 0, UNIQUE(name, school_year))",
  "CREATE TABLE students(id INTEGER PRIMARY KEY AUTOINCREMENT, class_id INTEGER NOT NULL REFERENCES classes(id) ON DELETE CASCADE, name TEXT NOT NULL CHECK(length(trim(name))>0), note TEXT NOT NULL DEFAULT '', animator_level INTEGER NOT NULL DEFAULT 1 CHECK(animator_level BETWEEN 1 AND 3), UNIQUE(class_id, name))",
  "CREATE TABLE lesson_plans(id INTEGER PRIMARY KEY AUTOINCREMENT, class_id INTEGER REFERENCES classes(id) ON DELETE CASCADE, topic_id INTEGER NOT NULL REFERENCES topics(id) ON DELETE CASCADE, animator_id INTEGER REFERENCES students(id) ON DELETE SET NULL, day TEXT NOT NULL, level INTEGER NOT NULL DEFAULT 1, script TEXT NOT NULL DEFAULT '{}', done INTEGER NOT NULL DEFAULT 0)",
  "CREATE TABLE lesson_sessions(id INTEGER PRIMARY KEY AUTOINCREMENT, class_id INTEGER REFERENCES classes(id) ON DELETE CASCADE, topic_id INTEGER NOT NULL REFERENCES topics(id) ON DELETE CASCADE, animator_id INTEGER REFERENCES students(id) ON DELETE SET NULL, plan_id INTEGER REFERENCES lesson_plans(id) ON DELETE SET NULL, level INTEGER NOT NULL DEFAULT 1, status TEXT NOT NULL CHECK(status IN ('live','done','aborted')), started_at TEXT NOT NULL, ended_at TEXT, engine TEXT NOT NULL DEFAULT '', script TEXT NOT NULL DEFAULT '{}', note TEXT NOT NULL DEFAULT '')",
  'CREATE INDEX sessions_class ON lesson_sessions(class_id, started_at)',
  'CREATE TABLE session_steps(session_id INTEGER NOT NULL REFERENCES lesson_sessions(id) ON DELETE CASCADE, idx INTEGER NOT NULL, step_key TEXT NOT NULL, planned_sec INTEGER NOT NULL, spent_sec INTEGER NOT NULL, PRIMARY KEY(session_id, idx))',
  'CREATE TABLE interventions(id INTEGER PRIMARY KEY AUTOINCREMENT, session_id INTEGER NOT NULL REFERENCES lesson_sessions(id) ON DELETE CASCADE, student_id INTEGER NOT NULL REFERENCES students(id) ON DELETE CASCADE, card TEXT NOT NULL, at_sec INTEGER NOT NULL)',
  'CREATE INDEX interventions_session ON interventions(session_id)',
  'CREATE TABLE attendance(class_id INTEGER NOT NULL REFERENCES classes(id) ON DELETE CASCADE, student_id INTEGER NOT NULL REFERENCES students(id) ON DELETE CASCADE, day TEXT NOT NULL, present INTEGER NOT NULL, PRIMARY KEY(student_id, day))',
  "CREATE TABLE evaluation_criteria(id INTEGER PRIMARY KEY AUTOINCREMENT, grid TEXT NOT NULL CHECK(grid IN ('animator','participant')), label TEXT NOT NULL CHECK(length(trim(label))>0), max_points REAL NOT NULL CHECK(max_points>0), coef REAL NOT NULL DEFAULT 1 CHECK(coef>0), position INTEGER NOT NULL DEFAULT 0)",
  "CREATE TABLE evaluations(id INTEGER PRIMARY KEY AUTOINCREMENT, session_id INTEGER NOT NULL REFERENCES lesson_sessions(id) ON DELETE CASCADE, student_id INTEGER NOT NULL REFERENCES students(id) ON DELETE CASCADE, grid TEXT NOT NULL, scores TEXT NOT NULL, total REAL NOT NULL, out_of REAL NOT NULL, quality INTEGER NOT NULL CHECK(quality BETWEEN 0 AND 4), note TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL, UNIQUE(session_id, student_id, grid))",
  'CREATE TABLE vocabulary(id INTEGER PRIMARY KEY AUTOINCREMENT, topic_id INTEGER REFERENCES topics(id) ON DELETE CASCADE, word TEXT NOT NULL, meaning TEXT NOT NULL, search TEXT NOT NULL)',
  'CREATE INDEX vocabulary_topic ON vocabulary(topic_id)',
  'CREATE TABLE expressions(id INTEGER PRIMARY KEY AUTOINCREMENT, skill TEXT NOT NULL, body TEXT NOT NULL, custom INTEGER NOT NULL DEFAULT 0, UNIQUE(skill, body))',
  'CREATE TABLE badges(id TEXT PRIMARY KEY, title_ar TEXT NOT NULL, title_fr TEXT NOT NULL)',
  'CREATE TABLE student_progress(id INTEGER PRIMARY KEY AUTOINCREMENT, student_id INTEGER NOT NULL REFERENCES students(id) ON DELETE CASCADE, session_id INTEGER REFERENCES lesson_sessions(id) ON DELETE SET NULL, badge_id TEXT NOT NULL REFERENCES badges(id), created_at TEXT NOT NULL, UNIQUE(student_id, session_id, badge_id))',
  'CREATE TABLE backups(id INTEGER PRIMARY KEY AUTOINCREMENT, path TEXT NOT NULL UNIQUE, created_at TEXT NOT NULL, bytes INTEGER NOT NULL)',
];

/// Migrations : version cible -> instructions.
const _migrations = {
  // v2 : report du tour d'un élève absent.
  2: ['ALTER TABLE students ADD COLUMN deferred INTEGER NOT NULL DEFAULT 0'],
};

const defaultCriteria = {
  'animator': [
    ('وضوح التعبير', 4.0),
    ('فهم الموضوع', 3.0),
    ('تقديم الحجج والأمثلة', 3.0),
    ('حسن الاستماع', 3.0),
    ('احترام آداب الحوار', 3.0),
    ('إدارة النقاش وتوزيع الكلمة', 4.0),
  ],
  'participant': [
    ('وضوح التعبير', 4.0),
    ('فهم الموضوع', 3.0),
    ('تقديم الحجج والأمثلة', 3.0),
    ('حسن الاستماع', 3.0),
    ('احترام آداب الحوار', 3.0),
    ('المشاركة وإثراء النقاش', 4.0),
  ],
};

Future<void> insertDefaultCriteria(DatabaseExecutor db, String grid) async {
  var i = 0;
  for (final c in defaultCriteria[grid]!) {
    await db.insert('evaluation_criteria',
        {'grid': grid, 'label': c.$1, 'max_points': c.$2, 'coef': 1.0, 'position': i++});
  }
}

Future<void> insertDefaultExpressions(DatabaseExecutor db) async {
  final b = db.batch();
  seedExpressions.forEach((k, v) {
    for (final e in v) {
      b.insert('expressions', {'skill': k, 'body': e});
    }
  });
  await b.commit(noResult: true);
}

Future<Database> openAppDatabase(DatabaseFactory factory, String path, {int version = dbVersion}) =>
    factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: version,
        singleInstance: path != inMemoryDatabasePath,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, v) async {
          for (final s in _v1) {
            await db.execute(s);
          }
          for (var i = 2; i <= v; i++) {
            for (final s in _migrations[i] ?? const <String>[]) {
              await db.execute(s);
            }
          }
          await _seed(db);
        },
        onUpgrade: (db, from, to) async {
          for (var i = from + 1; i <= to; i++) {
            for (final s in _migrations[i] ?? const <String>[]) {
              await db.execute(s);
            }
          }
        },
      ),
    );

Future<void> _seed(Database db) async {
  final b = db.batch();
  b.insert('teachers_local', {'id': 1});
  for (final c in topicCategories) {
    b.insert('topic_categories', {'id': c.id, 'title_ar': c.ar, 'title_fr': c.fr});
  }
  for (final x in badgeDefs) {
    b.insert('badges', {'id': x.id, 'title_ar': x.ar, 'title_fr': x.fr});
  }
  await b.commit(noResult: true);
  await insertDefaultExpressions(db);
  await insertDefaultCriteria(db, 'animator');
  await insertDefaultCriteria(db, 'participant');
}
