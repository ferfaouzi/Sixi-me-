import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';
import '../../core/lang.dart';
import '../../core/platform.dart';
import '../../core/providers.dart';
import '../../core/ui.dart';

Future<ui.Image?> loadPhoto(String? path) async {
  if (path == null) return null;
  try {
    final codec = await ui.instantiateImageCodec(await File(path).readAsBytes(), targetWidth: 900);
    return (await codec.getNextFrame()).image;
  } catch (_) {
    return null;
  }
}

/// Enregistre ou partage un fichier, au choix de l'enseignante. Rien n'est envoyé automatiquement.
Future<void> outputFile(BuildContext context, WidgetRef ref, String name, String mime, Future<Uint8List> Function() build,
    {bool printable = false}) async {
  showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
          canPop: false,
          child: AlertDialog(
              content: Row(children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 20),
            Expanded(child: Text(t('جارٍ إعداد الملفّ…', 'Préparation du fichier…')))
          ]))));
  Uint8List bytes;
  try {
    // Laisse le temps à la fenêtre d'attente de s'afficher avant un calcul long.
    await Future<void>.delayed(const Duration(milliseconds: 60));
    bytes = await build();
  } catch (e) {
    if (context.mounted) {
      Navigator.pop(context);
      toast(context, '${t('تعذّر إعداد الملفّ', 'Échec de la préparation')}: $e');
    }
    return;
  }
  if (!context.mounted) return;
  Navigator.pop(context);
  final files = ref.read(filesProvider);
  final choice = await showDialog<String>(
      context: context,
      builder: (x) => SimpleDialog(title: Text(t('الملفّ جاهز', 'Fichier prêt')), children: [
            for (final (k, icon, label) in [
              if (printable) ('print', Icons.print_outlined, t('معاينة وطباعة', 'Aperçu et impression')),
              ('save', Icons.save_alt_rounded, t('حفظ في الجهاز', "Enregistrer sur l'appareil")),
              ('share', Icons.share_outlined, t('مشاركة…', 'Partager…')),
            ])
              SimpleDialogOption(
                  onPressed: () => Navigator.pop(x, k),
                  child: ListTile(leading: Icon(icon), title: Text(label))),
          ]));
  try {
    if (choice == 'print') await Printing.layoutPdf(name: name, dynamicLayout: false, onLayout: (_) => bytes);
    if (choice == 'save' && await files.save(name, bytes, mime) && context.mounted) {
      toast(context, t('تمّ حفظ الملفّ', 'Fichier enregistré'));
    }
    if (choice == 'share') await files.share(name, bytes, mime);
  } catch (e) {
    if (context.mounted) toast(context, '${t('تعذّرت العملية', "L'opération a échoué")}: $e');
  }
}

Future<void> outputPdf(BuildContext c, WidgetRef ref, String name, Future<Uint8List> Function() build) =>
    outputFile(c, ref, name, mimePdf, build, printable: true);
