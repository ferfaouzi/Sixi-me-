import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/repository.dart';
import '../models/models.dart';
import 'arabic.dart';
import 'lang.dart';
import 'platform.dart';

final repoProvider = Provider<Repository>((ref) => throw UnimplementedError('fourni par main()'));
final filesProvider = Provider<FileGateway>((ref) => const FileGateway());
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Incrémenté à chaque écriture : les lectures qui en dépendent se rafraîchissent.
class Tick extends Notifier<int> {
  @override
  int build() {
    ref.watch(repoProvider).onChange = bump;
    return 0;
  }

  void bump() => state++;
}

final tickProvider = NotifierProvider<Tick, int>(Tick.new);

final topicsProvider = FutureProvider<List<Topic>>((ref) {
  ref.watch(tickProvider);
  return ref.watch(repoProvider).topics();
});
final classesProvider = FutureProvider<List<SchoolClass>>((ref) {
  ref.watch(tickProvider);
  return ref.watch(repoProvider).classes();
});
final studentsProvider = FutureProvider.family<List<Student>, int>((ref, id) {
  ref.watch(tickProvider);
  return ref.watch(repoProvider).students(id);
});
final absentProvider = FutureProvider.family<Set<int>, int>((ref, id) {
  ref.watch(tickProvider);
  return ref.watch(repoProvider).absentOn(id, dateStr(ref.watch(clockProvider)()));
});

class AppSettings {
  final bool dark, french, sound, autoAdvance, sttOnDevice, pinSet;
  final double textScale;
  final String layout; // auto | phone | tablet
  final int? classId;
  const AppSettings({
    this.dark = false,
    this.french = false,
    this.sound = false,
    this.autoAdvance = false,
    this.sttOnDevice = true,
    this.pinSet = false,
    this.textScale = 1,
    this.layout = 'auto',
    this.classId,
  });
}

class SettingsCtl extends Notifier<AppSettings> {
  final AppSettings initial;
  SettingsCtl([this.initial = const AppSettings()]);

  static Future<AppSettings> load(Repository repo) async {
    final m = await repo.settings();
    final te = await repo.teacher();
    final s = AppSettings(
      dark: m['dark'] == '1',
      french: m['french'] == '1',
      sound: m['sound'] == '1',
      autoAdvance: m['auto_advance'] == '1',
      sttOnDevice: m['stt_on_device'] != '0',
      pinSet: te['pin_hash'] != null,
      textScale: double.tryParse(m['text_scale'] ?? '') ?? 1,
      layout: m['layout'] ?? 'auto',
      classId: int.tryParse(m['class_id'] ?? ''),
    );
    Lang.fr = s.french;
    return s;
  }

  @override
  AppSettings build() => initial;

  Future<void> set(String key, Object? value) async {
    final v = value is bool ? (value ? '1' : '0') : '${value ?? ''}';
    await ref.read(repoProvider).setSetting(key, v);
    await reload();
  }

  Future<void> reload() async => state = await load(ref.read(repoProvider));
}

final settingsProvider = NotifierProvider<SettingsCtl, AppSettings>(SettingsCtl.new);

/// PIN local de l'enseignante : jamais stocké en clair.
class PinService {
  final Repository repo;
  PinService(this.repo);
  static String hash(String pin, String salt) {
    var d = utf8.encode('$salt:$pin') as List<int>;
    for (var i = 0; i < 5000; i++) {
      d = sha256.convert(d).bytes;
    }
    return base64Encode(d);
  }

  static String _random(int n, String alphabet) {
    final r = Random.secure();
    return List.generate(n, (_) => alphabet[r.nextInt(alphabet.length)]).join();
  }

  /// Enregistre le PIN et renvoie un code de secours à noter sur papier.
  Future<String> setPin(String pin) async {
    final salt = _random(16, '0123456789abcdef'), rec = _random(8, '23456789ABCDEFGHJKMNPQRSTUVWXYZ');
    await repo.updateTeacher({'pin_salt': salt, 'pin_hash': hash(pin, salt), 'recovery_hash': hash(rec, salt)});
    return rec;
  }

  Future<bool> check(String input) => _matches(input, 'pin_hash');
  Future<bool> checkRecovery(String input) => _matches(input.trim().toUpperCase(), 'recovery_hash');
  Future<bool> _matches(String input, String col) async {
    final te = await repo.teacher();
    return te[col] != null && te[col] == hash(input, te['pin_salt'] as String);
  }

  Future<void> clear() => repo.updateTeacher({'pin_salt': null, 'pin_hash': null, 'recovery_hash': null});
}
