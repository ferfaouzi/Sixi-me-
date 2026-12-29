import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Pont vers le code natif : son doux et détection Android TV.
class Native {
  static const _ch = MethodChannel('tn.sixieme/native');
  static Future<void> chime(bool strong) async {
    try {
      await _ch.invokeMethod('chime', strong);
    } catch (_) {/* le son est facultatif */}
  }

  static Future<bool> isTv() async {
    try {
      return await _ch.invokeMethod<bool>('isTv') ?? false;
    } catch (_) {
      return false;
    }
  }
}

class Picked {
  final String name;
  final Uint8List bytes;
  const Picked(this.name, this.bytes);
}

/// Entrées/sorties de fichiers, remplaçables dans les tests.
class FileGateway {
  const FileGateway();
  Future<Picked?> pick(List<String> ext) async {
    // Certains gestionnaires de fichiers ignorent les filtres CSV : on vérifie l'extension nous-mêmes.
    final f = await FilePicker.pickFile();
    if (f == null) return null;
    if (!ext.contains(p.extension(f.name).replaceFirst('.', '').toLowerCase())) {
      throw const FormatException('extension');
    }
    return Picked(f.name, await f.readAsBytes());
  }

  /// true si le fichier a été enregistré, false si l'enseignante a annulé.
  Future<bool> save(String name, Uint8List bytes, String mime) async =>
      await FilePicker.saveFile(fileName: name, bytes: bytes, mimeType: mime) != null;

  Future<void> share(String name, Uint8List bytes, String mime) async {
    final f = File(p.join((await getTemporaryDirectory()).path, name));
    await f.writeAsBytes(bytes);
    await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: mime)]));
  }

  Future<Directory> privateDir(String sub) async {
    final d = Directory(p.join((await getApplicationSupportDirectory()).path, sub));
    return d.create(recursive: true);
  }
}

const mimePdf = 'application/pdf';
const mimeXlsx = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
const mimeCsv = 'text/csv';
const mimeJson = 'application/json';
