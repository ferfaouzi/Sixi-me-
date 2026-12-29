import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'app.dart';
import 'core/providers.dart';
import 'data/library.dart';
import 'data/repository.dart';
import 'database/app_database.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final f in ['Tajawal', 'Lalezar']) {
      yield LicenseEntryWithLineBreaks([f], await rootBundle.loadString('assets/fonts/OFL-$f.txt'));
    }
  });
  try {
    final db = await openAppDatabase(databaseFactory, p.join(await getDatabasesPath(), 'petit_animateur.db'));
    final repo = Repository(db);
    await installLibrary(repo);
    final settings = await SettingsCtl.load(repo);
    runApp(ProviderScope(
      overrides: [repoProvider.overrideWithValue(repo), settingsProvider.overrideWith(() => SettingsCtl(settings))],
      child: const PetitAnimateurApp(),
    ));
  } catch (e, st) {
    FlutterError.dumpErrorToConsole(FlutterErrorDetails(exception: e, stack: st), forceReport: true);
    // Jamais d'écran noir : on explique, sans effacer les données.
    runApp(MaterialApp(
        home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('تعذّر فتح بيانات التطبيق. أعد تشغيل الجهاز.\n$e')))))));
  }
}
