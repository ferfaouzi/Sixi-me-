import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';

/// Images d'illustration décodées, partagées entre écrans et PDF.
Future<ui.Image?> loadAssetImage(String path) async {
  try {
    final data = await rootBundle.load(path);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    return (await codec.getNextFrame()).image;
  } catch (_) {
    return null;
  }
}

String art(String name) => 'assets/images/art/$name.png';

/// Flutter fournit 4 octets par pixel ; une image PDF sans transparence en attend 3.
Uint8List rgbaToRgb(Uint8List rgba) {
  final out = Uint8List(rgba.length ~/ 4 * 3);
  for (var i = 0, o = 0; i < rgba.length; i += 4) {
    out[o++] = rgba[i];
    out[o++] = rgba[i + 1];
    out[o++] = rgba[i + 2];
  }
  return out;
}

/// Générateur PDF A4 pour l'arabe.
///
/// Les pages sont dessinées par le moteur de texte de Flutter (liaisons, tachkil et sens de
/// lecture exacts) puis insérées dans le PDF en image haute définition. Contrepartie assumée :
/// le texte du PDF n'est pas sélectionnable.
class PdfDoc {
  final bool landscape;
  final String footer;
  final double margin;

  /// 2.5 ≈ 180 points par pouce : net à l'impression, une seule page en mémoire à la fois.
  final double scale;
  final _pdf = PdfDocument(deflate: _deflate);
  final _images = <String, ui.Image?>{};
  late ui.PictureRecorder _rec;
  late Canvas canvas;
  double y = 0;
  int pages = 0;
  bool _open = false;

  PdfDoc({this.landscape = false, this.footer = 'أنا المنشّط الصغير', this.margin = 36, this.scale = 2.5});

  static List<int> _deflate(List<int> b) => _zlib(b);
  static List<int> Function(List<int>) _zlib = (b) => b;
  static void useCompression(List<int> Function(List<int>) f) => _zlib = f;

  double get width => landscape ? 842 : 595;
  double get height => landscape ? 595 : 842;
  double get inner => width - margin * 2;
  double get bottom => height - margin - 14;

  void begin() {
    _rec = ui.PictureRecorder();
    canvas = Canvas(_rec);
    canvas.scale(scale);
    canvas.drawRect(Rect.fromLTWH(0, 0, width, height), Paint()..color = Colors.white);
    y = margin;
    pages++;
    _open = true;
  }

  Future<void> end() async {
    if (!_open) return;
    _open = false;
    if (footer.isNotEmpty) {
      final tp = layout('$footer  •  $pages', 8.5, color: Colors.black54, width: inner, align: TextAlign.center);
      tp.paint(canvas, Offset(margin, height - margin + 6));
    }
    final pic = _rec.endRecording();
    final w = (width * scale).round(), h = (height * scale).round();
    final img = await pic.toImage(w, h);
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    pic.dispose();
    img.dispose();
    final page = PdfPage(_pdf, pageFormat: PdfPageFormat(width, height));
    final pi = PdfImage(_pdf, image: rgbaToRgb(data!.buffer.asUint8List()), width: w, height: h, alpha: false);
    page.getGraphics().drawImage(pi, 0, 0, width, height);
  }

  Future<void> newPage() async {
    await end();
    begin();
  }

  Future<void> need(double h) async {
    if (!_open) begin();
    if (y + h > bottom && y > margin) await newPage();
  }

  Future<Uint8List> save() async {
    await end();
    return _pdf.save();
  }

  TextPainter layout(String s, double size,
      {FontWeight weight = FontWeight.w400,
      Color color = const Color(0xFF1E2B28),
      double? width,
      TextAlign align = TextAlign.start,
      int? maxLines,
      String family = 'Tajawal',
      double lineHeight = 1.45}) {
    return TextPainter(
      text: TextSpan(
          text: s,
          style: TextStyle(fontFamily: family, fontSize: size, fontWeight: weight, color: color, height: lineHeight)),
      textDirection: TextDirection.rtl,
      textAlign: align,
      maxLines: maxLines,
      ellipsis: maxLines == null ? null : '…',
    )..layout(minWidth: width ?? inner, maxWidth: width ?? inner);
  }

  Future<void> text(String s,
      {double size = 11.5,
      FontWeight weight = FontWeight.w400,
      Color color = const Color(0xFF1E2B28),
      TextAlign align = TextAlign.start,
      double after = 4,
      double indent = 0,
      String family = 'Tajawal'}) async {
    for (final part in s.split('\n')) {
      if (part.trim().isEmpty) continue;
      var rest = part;
      while (rest.isNotEmpty) {
        var tp = layout(rest, size, weight: weight, color: color, width: inner - indent, align: align, family: family);
        var take = rest;
        if (tp.height > height - margin * 2 - 14) {
          // Paragraphe plus long qu'une page : coupe sur un espace.
          final cut = rest.lastIndexOf(' ', math.max(1, rest.length ~/ (tp.height / 600).ceil()));
          if (cut > 0) {
            take = rest.substring(0, cut);
            tp = layout(take, size, weight: weight, color: color, width: inner - indent, align: align, family: family);
          }
        }
        await need(tp.height);
        tp.paint(canvas, Offset(margin, y));
        y += tp.height + after;
        rest = rest.substring(take.length).trimLeft();
      }
    }
  }

  Future<void> title(String s, {String? sub, Color color = const Color(0xFF0F8A5F)}) async {
    await text(s, size: 24, color: color, align: TextAlign.center, after: 0, family: 'Lalezar');
    if (sub != null) await text(sub, size: 12, align: TextAlign.center, color: Colors.black87, after: 10);
  }

  Future<void> heading(String s, {Color color = const Color(0xFF0F8A5F)}) async {
    await need(60);
    y += 6;
    final tp = layout(s, 14, weight: FontWeight.w700, color: Colors.white, width: inner - 20);
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(margin, y, inner, tp.height + 6), const Radius.circular(7)),
        Paint()..color = color);
    tp.paint(canvas, Offset(margin + 10, y + 4));
    y += tp.height + 12;
  }

  Future<void> bullets(Iterable<String> items, {double size = 11.5}) async {
    for (final s in items) {
      final tp = layout(s, size, width: inner - 16);
      await need(tp.height);
      canvas.drawCircle(Offset(width - margin - 5, y + size * .75), 2.3, Paint()..color = const Color(0xFFE08A2E));
      tp.paint(canvas, Offset(margin, y));
      y += tp.height + 3;
    }
  }

  /// Tableau de droite à gauche ; flex = largeurs relatives. L'en-tête est répété à chaque page.
  Future<void> table(List<String> head, List<List<String>> rows, List<int> flex,
      {double size = 10.5, double minRow = 22}) async {
    final sum = flex.fold(0, (a, b) => a + b);
    final ws = [for (final f in flex) inner * f / sum];
    double drawRow(List<String> cells, {bool header = false, bool measure = false}) {
      final tps = [
        for (var i = 0; i < cells.length; i++)
          layout(cells[i], size,
              width: ws[i] - 10,
              weight: header ? FontWeight.w700 : FontWeight.w400,
              color: header ? Colors.white : const Color(0xFF1E2B28))
      ];
      final h = math.max(minRow, tps.fold(0.0, (double a, t) => math.max(a, t.height)) + 8);
      if (measure) return h;
      var x = width - margin;
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .7
        ..color = const Color(0xFF9DB5AD);
      for (var i = 0; i < cells.length; i++) {
        x -= ws[i];
        final r = Rect.fromLTWH(x, y, ws[i], h);
        if (header) canvas.drawRect(r, Paint()..color = const Color(0xFF0F8A5F));
        canvas.drawRect(r, line);
        tps[i].paint(canvas, Offset(x + 5, y + (h - tps[i].height) / 2 + 1));
      }
      return h;
    }

    await need(minRow * 2 + 10);
    y += drawRow(head, header: true);
    for (final r in rows) {
      final h = drawRow(r, measure: true);
      if (y + h > bottom) {
        await newPage();
        y += drawRow(head, header: true);
      }
      y += drawRow(r);
    }
    y += 8;
  }

  Future<ui.Image?> image(String path) async => _images[path] ??= await loadAssetImage(path);

  void drawImageFit(ui.Image img, Rect box) {
    final k = math.min(box.width / img.width, box.height / img.height);
    final w = img.width * k, h = img.height * k;
    canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromCenter(center: box.center, width: w, height: h),
        Paint()..filterQuality = FilterQuality.high);
  }

  /// Illustration du sujet : trois dessins sur un bandeau de couleur.
  Future<void> scene(List<String> names, Color color, {double h = 86, ui.Image? photo}) async {
    await need(h + 10);
    final r = Rect.fromLTWH(margin, y, inner, h);
    canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(12)), Paint()..color = Color.lerp(color, Colors.white, .82)!);
    if (photo != null) {
      drawImageFit(photo, r.deflate(6));
    } else {
      final n = names.length;
      for (var i = 0; i < n; i++) {
        final img = await image(art(names[i]));
        if (img != null) {
          drawImageFit(
              img,
              Rect.fromCenter(
                  center: Offset(r.right - inner * (i + 1) / (n + 1), r.center.dy), width: h * .74, height: h * .74));
        }
      }
    }
    y += h + 10;
  }

  void box(Rect r, Color stroke, {Color? fill, double radius = 12, double w = 2}) {
    final rr = RRect.fromRectAndRadius(r, Radius.circular(radius));
    if (fill != null) canvas.drawRRect(rr, Paint()..color = fill);
    canvas.drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w
          ..color = stroke);
  }
}
