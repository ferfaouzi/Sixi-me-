import '../models/models.dart';

/// Lit les fichiers assets/topics/*.txt :
/// `## id|titre|difficulté|image,image,image` puis `@champ valeur|valeur`.
List<Topic> parseTopics(String source, String category) {
  final out = <Topic>[];
  final listKeys = {for (final f in topicFields) if (f.list) f.key};
  int? id;
  var title = '', diff = 1;
  var data = <String, dynamic>{};
  void flush() {
    if (id != null) {
      out.add(Topic(id: id, title: title, cat: category, difficulty: diff, custom: false, d: data));
    }
  }

  for (final raw in source.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    if (line.startsWith('## ')) {
      flush();
      final p = line.substring(3).split('|');
      if (p.length != 4) throw FormatException('En-tête invalide: $line');
      id = int.parse(p[0].trim());
      title = p[1].trim();
      diff = int.parse(p[2].trim());
      data = {'img': p[3].split(',').map((e) => e.trim()).toList()};
    } else if (line.startsWith('@')) {
      final i = line.indexOf(' ');
      if (i < 0) throw FormatException('Champ vide: $line (sujet $id)');
      final key = line.substring(1, i), value = line.substring(i + 1).trim();
      data[key] = listKeys.contains(key)
          ? value.split('|').map((e) => e.trim()).where((e) => e.isNotEmpty).toList()
          : value;
    } else {
      throw FormatException('Ligne inattendue: $line (sujet $id)');
    }
  }
  flush();
  return out;
}

/// Champs manquants ou trop courts d'une fiche.
List<String> missingFields(Topic t) => [
      for (final f in topicFields)
        if (f.list ? t.l(f.key).length < f.min : t.s(f.key).trim().isEmpty) f.key,
    ];
