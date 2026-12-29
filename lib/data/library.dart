import 'package:flutter/services.dart';
import '../models/models.dart';
import 'repository.dart';
import 'topic_parser.dart';

/// À incrémenter à chaque modification de assets/topics.
const libraryVersion = '1';

Future<List<Topic>> loadLibrary() async => [
      for (final c in topicCategories)
        if (c.id != 'X') ...parseTopics(await rootBundle.loadString('assets/topics/${c.id}.txt'), c.id),
    ];

/// Ne lit les fiches que si la version installée diffère : démarrage rapide ensuite.
Future<void> installLibrary(Repository repo) async {
  if ((await repo.settings())['library_version'] == libraryVersion) return;
  await repo.syncLibrary(await loadLibrary(), libraryVersion);
}
