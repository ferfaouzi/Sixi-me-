import 'dart:convert';

/// Domaines A..I de la bibliothèque + sujets personnalisés.
class TopicCategory {
  final String id, ar, fr, icon;
  final int color;
  const TopicCategory(this.id, this.ar, this.fr, this.icon, this.color);
}

const topicCategories = [
  TopicCategory('A', 'القيم والأخلاق', 'Valeurs et morale', 'handshake', 0xFF0F8A5F),
  TopicCategory('B', 'الحياة المدرسية', 'Vie scolaire', 'school', 0xFF1698A5),
  TopicCategory('C', 'العائلة والمجتمع', 'Famille et société', 'house-with-garden', 0xFFD9782D),
  TopicCategory('D', 'البيئة والطبيعة', 'Environnement et nature', 'deciduous-tree', 0xFF4D8B31),
  TopicCategory('E', 'الصحة والتغذية والرياضة', 'Santé, nutrition, sport', 'red-apple', 0xFFC8553D),
  TopicCategory('F', 'التكنولوجيا والحياة الرقمية', 'Technologie et numérique', 'laptop', 0xFF3E6FB0),
  TopicCategory('G', 'الثقافة والوطن والمهن والمستقبل', 'Culture, patrie, métiers, avenir', 'mosque', 0xFFB0443C),
  TopicCategory('H', 'مواضيع خيالية ومواقف للتعبير', 'Imaginaire et situations', 'rocket', 0xFF7A5BA8),
  TopicCategory('I', 'مواضيع جدلية', 'Sujets à débattre', 'balance-scale', 0xFF8A6A2F),
  TopicCategory('X', 'مواضيعي الخاصة', 'Mes sujets', 'pencil', 0xFF55707A),
];

TopicCategory categoryOf(String id) =>
    topicCategories.firstWhere((c) => c.id == id, orElse: () => topicCategories.last);

const difficultyAr = {1: 'سهل', 2: 'متوسط', 3: 'متقدّم'};
const difficultyFr = {1: 'Facile', 2: 'Moyen', 3: 'Avancé'};
const animatorLevelAr = {1: 'منشّط مبتدئ', 2: 'منشّط متدرّب', 3: 'منشّط مستقل'};
const animatorLevelFr = {1: 'Débutant (aide complète)', 2: 'En progrès (mots-clés)', 3: 'Autonome'};

/// Actes de langage : compétence orale visée.
const speechActs = {
  'يعرّف': 'يعرّف بالموضوع بجمل قصيرة وواضحة.',
  'يصف': 'يصف موقفًا أو مشهدًا بترتيب منطقي.',
  'يسرد': 'يسرد تجربة عاشها بتسلسل زمني.',
  'يعلّل': 'يبدي رأيه ويعلّله بحجّة مناسبة.',
  'يمثّل': 'يدعم فكرته بمثال من الواقع.',
  'يقارن': 'يقارن بين رأيين أو وضعيتين.',
  'يقترح': 'يقترح حلولًا قابلة للتطبيق.',
  'يوافق ويخالف': 'يوافق أو يخالف غيره بأدب.',
  'يستفسر': 'يطرح أسئلة ويطلب توضيحات.',
  'ينصح': 'يوجّه نصيحة بلطف.',
  'يعتذر': 'يعتذر ويقبل الاعتذار بعبارات مناسبة.',
  'يفترض': 'يعبّر عن الافتراض والتخيّل (لو… لـ…).',
  'يستنتج': 'يلخّص الأفكار ويستنتج.',
};

class Topic {
  final int id;
  final String title;
  final String cat;
  final int difficulty;
  final bool custom;

  /// Champs de la fiche : String, ou List<String> pour les listes.
  final Map<String, dynamic> d;
  const Topic({
    required this.id,
    required this.title,
    required this.cat,
    required this.difficulty,
    required this.custom,
    required this.d,
  });

  String s(String k) => (d[k] ?? '') is String ? (d[k] ?? '') as String : (d[k] as List).join('\n');
  List<String> l(String k) {
    final v = d[k];
    if (v == null) return const [];
    if (v is String) return v.isEmpty ? const [] : [v];
    return (v as List).cast<String>();
  }

  List<String> get images => l('img');
  String? get photo => (d['photo'] as String?)?.isEmpty ?? true ? null : d['photo'] as String;
  String get mainQuestion => s('q');

  /// (mot, sens)
  List<(String, String)> get words => l('words').map((w) {
        final i = w.indexOf('=');
        return i < 0 ? (w.trim(), '') : (w.substring(0, i).trim(), w.substring(i + 1).trim());
      }).toList();
  List<String> get keywords => words.map((w) => w.$1).toList();

  /// (argument, exemple)
  List<(String, String)> get args => l('args').map((w) {
        final i = w.indexOf('::');
        return i < 0 ? (w.trim(), '') : (w.substring(0, i).trim(), w.substring(i + 2).trim());
      }).toList();

  /// (locuteur, réplique) ; م = animateur, 1..3 = élèves.
  List<(String, String)> get dialogue => l('dlg').map((w) {
        final i = w.indexOf(':');
        final who = i < 0 ? 'م' : w.substring(0, i).trim();
        final txt = i < 0 ? w : w.substring(i + 1).trim();
        final name = switch (who) {
          'م' => 'المنشّط',
          '1' => 'التلميذ الأوّل',
          '2' => 'التلميذ الثاني',
          '3' => 'التلميذ الثالث',
          _ => who,
        };
        return (name, txt);
      }).toList();

  List<String> get acts => l('acts');
  List<String> get competencies =>
      [for (final a in acts) speechActs[a] ?? a, 'يحترم دوره في الكلام ويستمع إلى غيره.'];

  /// Niveau d'animation conseillé, déduit de la difficulté.
  String get levelLabel => 'السنة السادسة ابتدائي';

  Map<String, Object?> toRow() => {
        'id': id,
        'title': title,
        'category_id': cat,
        'difficulty': difficulty,
        'custom': custom ? 1 : 0,
        'search': '',
        'payload': jsonEncode(d),
      };
  factory Topic.fromRow(Map<String, Object?> r) => Topic(
        id: r['id'] as int,
        title: r['title'] as String,
        cat: r['category_id'] as String,
        difficulty: r['difficulty'] as int,
        custom: r['custom'] == 1,
        d: jsonDecode(r['payload'] as String) as Map<String, dynamic>,
      );
}

/// Définition des champs d'une fiche (ordre d'affichage, d'édition et d'impression).
/// list: une entrée par ligne. min: nombre minimal d'entrées exigé pour la bibliothèque fournie.
class TopicField {
  final String key, ar, fr;
  final bool list;
  final int min;
  final String hint;
  const TopicField(this.key, this.ar, this.fr, {this.list = false, this.min = 1, this.hint = ''});
}

const topicFields = [
  TopicField('comm', 'الهدف التواصلي', 'Objectif de communication'),
  TopicField('edu', 'الهدف التربوي', 'Objectif éducatif'),
  TopicField('acts', 'الأعمال اللغوية', 'Actes de langage', list: true, min: 2, hint: 'يعلّل'),
  TopicField('pre', 'المكتسبات السابقة المقترحة', 'Prérequis proposés'),
  TopicField('words', 'الرصيد اللغوي', 'Lexique', list: true, min: 4, hint: 'كلمة=معناها'),
  TopicField('expr', 'التعابير المفيدة', 'Expressions utiles', list: true, min: 3),
  TopicField('aids', 'وسائل الدعم', 'Supports'),
  TopicField('sit', 'وضعية الانطلاق', 'Situation de départ'),
  TopicField('text', 'نص قصير', 'Texte court'),
  TopicField('open', 'كلام المنشّط عند البداية', "Ouverture de l'animateur"),
  TopicField('q', 'السؤال الرئيسي', 'Question principale'),
  TopicField('sub', 'أسئلة فرعية', 'Sous-questions', list: true, min: 4),
  TopicField('fol', 'أسئلة متابعة', 'Relances', list: true, min: 2),
  TopicField('think', 'أسئلة تفكير', 'Questions de réflexion', list: true, min: 2),
  TopicField('op1', 'رأي أوّل', 'Première opinion'),
  TopicField('op2', 'رأي مخالف محترم', 'Opinion différente'),
  TopicField('args', 'حجج وأمثلة', 'Arguments et exemples', list: true, min: 3, hint: 'حجّة :: مثال'),
  TopicField('sol', 'حلول ممكنة', 'Solutions possibles', list: true, min: 3),
  TopicField('dlg', 'حوار نموذجي غير إلزامي', 'Dialogue modèle', list: true, min: 5, hint: 'م: كلام المنشّط'),
  TopicField('con', 'استنتاج مقترح غير مفروض', 'Conclusion proposée'),
  TopicField('end', 'الخاتمة', 'Clôture'),
  TopicField('anim', 'مهمّة المنشّط', "Mission de l'animateur"),
  TopicField('part', 'مهمّة المشاركين', 'Mission des participants'),
  TopicField('tip', 'توجيهات للمعلّمة', "Conseils à l'enseignante"),
  TopicField('err', 'أخطاء متوقّعة', 'Erreurs attendues'),
  TopicField('crit', 'مؤشّر تقييم خاصّ بالموضوع', "Indicateur d'évaluation propre au sujet"),
  TopicField('rem', 'نشاط علاجي', 'Remédiation'),
  TopicField('enr', 'نشاط إثرائي', 'Enrichissement'),
  TopicField('home', 'امتداد منزلي اختياري', 'Prolongement à la maison'),
];

class SchoolClass {
  final int id;
  final String name, year;
  final bool demo;
  const SchoolClass(this.id, this.name, this.year, this.demo);
  factory SchoolClass.fromRow(Map<String, Object?> r) =>
      SchoolClass(r['id'] as int, r['name'] as String, r['school_year'] as String, r['demo'] == 1);
}

class Student {
  final int id, classId;
  final String name, note;
  final int animatorLevel;

  /// true : absent quand son tour est venu, donc prioritaire à son retour.
  final bool deferred;
  const Student(this.id, this.classId, this.name, this.note, this.animatorLevel, this.deferred);
  factory Student.fromRow(Map<String, Object?> r) => Student(
      r['id'] as int, r['class_id'] as int, r['name'] as String, (r['note'] ?? '') as String,
      r['animator_level'] as int, r['deferred'] == 1);
}

class Criterion {
  final int id;
  final String grid; // animator | participant
  final String label;
  final double max, coef;
  const Criterion(this.id, this.grid, this.label, this.max, this.coef);
  factory Criterion.fromRow(Map<String, Object?> r) => Criterion(r['id'] as int, r['grid'] as String,
      r['label'] as String, (r['max_points'] as num).toDouble(), (r['coef'] as num).toDouble());
}

const qualitativeAr = ['في طور التعلّم', 'مقبول', 'جيّد', 'جيّد جدًّا', 'متميّز'];
const qualitativeFr = ['En cours', 'Acceptable', 'Bien', 'Très bien', 'Excellent'];

/// Appréciation indicative à partir du ratio points/barème. L'enseignante peut la changer.
int qualitativeIndex(double ratio) => ratio < .4
    ? 0
    : ratio < .55
        ? 1
        : ratio < .7
            ? 2
            : ratio < .85
                ? 3
                : 4;

class BadgeDef {
  final String id, ar, fr, image;
  const BadgeDef(this.id, this.ar, this.fr, this.image);
}

const badgeDefs = [
  BadgeDef('animator', 'منشّط متميّز', 'Animateur remarquable', 'studio-microphone'),
  BadgeDef('listener', 'مستمع جيّد', 'Bonne écoute', 'ear'),
  BadgeDef('argument', 'صاحب حجّة مقنعة', 'Argument convaincant', 'balance-scale'),
  BadgeDef('idea', 'صاحب فكرة مبتكرة', 'Idée originale', 'light-bulb'),
  BadgeDef('respect', 'محترم للرأي المخالف', "Respect de l'avis différent", 'handshake'),
  BadgeDef('active', 'مشارك نشيط', 'Participation active', 'person-raising-hand'),
  BadgeDef('team', 'متعاون مع المجموعة', "Esprit d'équipe", 'busts-in-silhouette'),
  BadgeDef('progress', 'تحسّن ملحوظ', 'Progrès notable', 'chart-increasing'),
  BadgeDef('brave', 'شجاع في التعبير', "Courage de s'exprimer", 'flexed-biceps'),
];

/// Cartes de participation imprimables.
class PartCard {
  final String id, ar, fr, image, prompt;
  final int color;
  final List<String> starters;
  const PartCard(this.id, this.ar, this.fr, this.image, this.color, this.prompt, this.starters);
}

const partCards = [
  PartCard('opinion', 'بطاقة الرأي', 'Carte Opinion', 'speech-balloon', 0xFF0F8A5F, 'أعبّر عن رأيي',
      ['في رأيي…', 'أعتقد أنّ…', 'من وجهة نظري…']),
  PartCard('argument', 'بطاقة الحجّة', 'Carte Argument', 'balance-scale', 0xFF1698A5, 'أوافق وأعلّل',
      ['أوافقك الرأي لأنّ…', 'والدليل على ذلك…', 'والسبب هو…']),
  PartCard('example', 'بطاقة المثال', 'Carte Exemple', 'light-bulb', 0xFFE08A2E, 'أقدّم مثالًا',
      ['من الأمثلة على ذلك…', 'حدث لي مرّة أن…', 'لنأخذ مثلًا…']),
  PartCard('question', 'بطاقة السؤال', 'Carte Question', 'red-question-mark', 0xFF3E6FB0, 'أطرح سؤالًا',
      ['ماذا تقصد بـ…؟', 'هل يمكن أن توضّح…؟', 'ماذا يحدث لو…؟']),
  PartCard('disagree', 'بطاقة الاختلاف', 'Carte Désaccord', 'left-right-arrow', 0xFFC8553D, 'أختلف باحترام',
      ['أحترم رأيك، لكن…', 'أختلف معك لأنّ…', 'لديّ وجهة نظر أخرى…']),
  PartCard('solution', 'بطاقة الحلّ', 'Carte Solution', 'puzzle-piece', 0xFF7A5BA8, 'أقترح حلًّا',
      ['أقترح أن…', 'يمكننا أن…', 'ما رأيكم لو…؟']),
  PartCard('conclusion', 'بطاقة الاستنتاج', 'Carte Conclusion', 'bullseye', 0xFF8A6A2F, 'ألخّص فكرة',
      ['نستنتج أنّ…', 'في الختام…', 'أهمّ ما توصّلنا إليه…']),
];

PartCard cardOf(String id) => partCards.firstWhere((c) => c.id == id, orElse: () => partCards.first);
