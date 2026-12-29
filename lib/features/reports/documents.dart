import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import '../../core/arabic.dart';
import '../../core/pdf_doc.dart';
import '../../models/models.dart';
import '../timer/session_engine.dart';

const disclaimer = 'محتوى تربوي مقترح، وليس وثيقة رسمية صادرة عن وزارة التربية.';
String points(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

Color catColor(Topic t) => Color(categoryOf(t.cat).color);

/// Ce que dit l'animateur à chaque étape, à partir du texte préparé ou de la fiche.
List<(StepDef, List<String>)> lessonScript(Topic t, Map<String, dynamic> script) {
  String v(String k) => (script[k] is String && (script[k] as String).trim().isNotEmpty) ? script[k] as String : t.s(k);
  List<String> lines(String k) => v(k).split('\n').where((e) => e.trim().isNotEmpty).toList();
  return [
    (lessonSteps[0], [v('open')]),
    (lessonSteps[1], ['«${v('sit')}»', v('text')]),
    (lessonSteps[2], [v('q')]),
    (lessonSteps[3], lines('sub') + lines('fol')),
    (lessonSteps[4], ['رأي أوّل: ${t.s('op1')}', 'رأي آخر: ${t.s('op2')}', ...lines('sol').map((s) => 'حلّ ممكن: $s')]),
    (lessonSteps[5], [v('con'), v('end')]),
  ];
}

class Documents {
  /// Fiche pédagogique complète.
  static Future<Uint8List> topicSheet(Topic t, {ui.Image? photo}) async {
    final d = PdfDoc(footer: disclaimer);
    await _sheet(d, t, photo);
    return d.save();
  }

  static Future<void> _sheet(PdfDoc d, Topic t, ui.Image? photo) async {
    final color = catColor(t);
    if (!t.custom) await d.text('الموضوع رقم ${t.id}', size: 10, align: TextAlign.center, after: 0);
    await d.title(t.title,
        sub: '${categoryOf(t.cat).ar}  •  ${t.levelLabel}  •  ${difficultyAr[t.difficulty]}  •  15 دقيقة', color: color);
    await d.scene(t.images, color, photo: photo);
    for (final f in topicFields) {
      if (f.key == 'acts') {
        await d.heading('الكفاءات المستهدفة', color: color);
        await d.bullets(t.competencies);
      } else if (f.key == 'words') {
        if (t.words.isEmpty) continue;
        await d.heading('${f.ar} والكلمات المفتاحية', color: color);
        await d.table(['الكلمة', 'المعنى'], [for (final w in t.words) [w.$1, w.$2]], [2, 5]);
      } else if (f.key == 'args') {
        if (t.args.isEmpty) continue;
        await d.heading(f.ar, color: color);
        await d.table(['الحجّة', 'المثال'], [for (final a in t.args) [a.$1, a.$2]], [1, 1]);
      } else if (f.key == 'dlg') {
        if (t.dialogue.isEmpty) continue;
        await d.heading(f.ar, color: color);
        for (final l in t.dialogue) {
          await d.text('${l.$1}: ${l.$2}', after: 2);
        }
      } else if (f.list) {
        if (t.l(f.key).isEmpty) continue;
        await d.heading(f.ar, color: color);
        await d.bullets(t.l(f.key));
      } else if (t.s(f.key).trim().isNotEmpty) {
        await d.heading(f.ar, color: color);
        await d.text(t.s(f.key));
      }
    }
  }

  /// Dossier « حضّرلي حصة الغد » : scénario minuté, cartes, grilles.
  static Future<Uint8List> lessonPack({
    required Topic topic,
    required String day,
    String? className,
    String? animator,
    required int level,
    required Map<String, dynamic> script,
    required List<Criterion> animatorGrid,
    required List<Criterion> participantGrid,
    List<String> students = const [],
    ui.Image? photo,
    bool cards = true,
    bool sheet = true,
  }) async {
    final d = PdfDoc(footer: disclaimer);
    final color = catColor(topic);
    await d.title(topic.title, sub: 'سيناريو حصّة تواصل شفوي – 15 دقيقة', color: color);
    await d.table(['التاريخ', 'القسم', 'المنشّط', 'مستوى المساعدة'],
        [[day, className ?? '—', animator ?? '—', animatorLevelAr[level]!]], [2, 2, 3, 3]);
    await d.scene(topic.images, color, photo: photo);
    await d.text('الهدف: ${topic.s('comm')}', weight: FontWeight.w700);
    var at = 0;
    for (final (step, lines) in lessonScript(topic, script)) {
      final end = at + step.seconds;
      await d.heading('${step.ar}  (${step.seconds ~/ 60} د: من ${mmss(at)} إلى ${mmss(end)})', color: color);
      await d.bullets(lines);
      at = end;
    }
    await d.heading('مهمّة المشاركين', color: color);
    await d.text(topic.s('part'));
    await d.heading('توجيهات للمعلّمة', color: color);
    await d.text(topic.s('tip'));
    if ((script['note'] as String? ?? '').trim().isNotEmpty) {
      await d.heading('ملاحظات المعلّمة', color: color);
      await d.text(script['note'] as String);
    }
    await _animatorCard(d, topic, script, level);
    if (cards) await _cards(d);
    await _grid(d, 'شبكة تقييم المنشّط', animatorGrid, 1, names: [?animator], topic: topic);
    await _grid(d, 'شبكة تقييم التلاميذ المشاركين', participantGrid, 12, names: students, topic: topic);
    if (sheet) {
      await d.newPage();
      await _sheet(d, topic, photo);
    }
    return d.save();
  }

  /// Aide-mémoire de l'élève animateur, selon son niveau.
  static Future<void> _animatorCard(PdfDoc d, Topic t, Map<String, dynamic> script, int level) async {
    await d.newPage();
    await d.title('ورقة المنشّط', sub: '${t.title}  •  ${animatorLevelAr[level]}', color: catColor(t));
    String v(String k) => (script[k] is String && (script[k] as String).trim().isNotEmpty) ? script[k] as String : t.s(k);
    if (level == 1) {
      await d.heading('الترحيب');
      await d.text(v('open'), size: 12.5);
    }
    if (level <= 2) {
      await d.heading('السؤال الرئيسي');
      await d.text(v('q'), size: 15, weight: FontWeight.w700);
      await d.heading(level == 1 ? 'أسئلتي' : 'أسئلة تساعدني');
      await d.bullets(v('sub').split('\n').take(level == 1 ? 10 : 3), size: 12);
      await d.heading('كلمات مفتاحية');
      await d.text(t.keywords.join('  •  '), size: 12.5);
    }
    if (level == 1) {
      await d.heading('عبارات لإدارة النقاش');
      await d.bullets(manageLines, size: 12);
      await d.heading('الخاتمة');
      await d.text(v('end'), size: 12.5);
    }
    if (level == 3) {
      await d.heading('الهدف');
      await d.text(t.s('comm'), size: 12.5);
    }
    await d.heading('مهمّتي');
    await d.text(t.s('anim'), size: 12.5);
  }

  static const manageLines = [
    'شكرًا على مداخلتك.',
    'هل يمكن أن تعطينا مثالًا؟',
    'هل يوجد رأي مختلف؟',
    'لنستمع الآن إلى زميل آخر.',
    'لنعط فرصة لمن لم يتكلّم.',
    'ماذا نستنتج من هذه المداخلات؟',
  ];

  static Future<Uint8List> participationCards() async {
    final d = PdfDoc(footer: 'أنا المنشّط الصغير – قصّ البطاقات حسب الإطار');
    await _cards(d);
    return d.save();
  }

  static Future<void> _cards(PdfDoc d) async {
    const gap = 10.0;
    for (var i = 0; i < 8; i++) {
      if (i == 0) await d.newPage();
      final w = (d.inner - gap) / 2, h = (d.height - d.margin * 2 - gap * 3 - 10) / 4;
      final r = Rect.fromLTWH(d.margin + (1 - i % 2) * (w + gap), d.margin + (i ~/ 2) * (h + gap), w, h);
      if (i >= partCards.length) {
        // 8e carte : temps de réflexion.
        d.box(r, const Color(0xFF55707A), fill: const Color(0xFFF3F6F7));
        d.layout('أفكّر', 26, family: 'Lalezar', color: const Color(0xFF55707A), width: w - 20, align: TextAlign.center)
            .paint(d.canvas, Offset(r.left + 10, r.top + 14));
        final img = await d.image(art('thinking-face'));
        if (img != null) d.drawImageFit(img, Rect.fromCenter(center: r.center.translate(0, 10), width: 62, height: 62));
        d.layout('أحتاج إلى لحظة ثم أشارك', 13, width: w - 20, align: TextAlign.center)
            .paint(d.canvas, Offset(r.left + 10, r.bottom - 36));
        continue;
      }
      final c = partCards[i], color = Color(c.color);
      d.box(r, color, fill: Color.lerp(color, Colors.white, .92));
      final img = await d.image(art(c.image));
      if (img != null) d.drawImageFit(img, Rect.fromLTWH(r.left + 12, r.top + 12, 48, 48));
      d.layout(c.ar, 22, family: 'Lalezar', color: color, width: w - 80).paint(d.canvas, Offset(r.left + 68, r.top + 8));
      d.layout(c.prompt, 12.5, weight: FontWeight.w700, width: w - 80).paint(d.canvas, Offset(r.left + 68, r.top + 42));
      d.layout(c.starters.join('\n'), 14, width: w - 28, lineHeight: 1.6).paint(d.canvas, Offset(r.left + 14, r.top + 76));
    }
  }

  static Future<Uint8List> evaluationGrid(String title, List<Criterion> grid, List<String> names) async {
    final d = PdfDoc(footer: 'شبكة استئناسية قابلة للتعديل من طرف المعلّمة');
    await _grid(d, title, grid, 15, names: names);
    return d.save();
  }

  static Future<void> _grid(PdfDoc d, String title, List<Criterion> grid, int blank,
      {List<String> names = const [], Topic? topic}) async {
    if (grid.isEmpty) return;
    if (d.pages > 0) await d.newPage();
    await d.title(title, sub: topic?.title);
    final total = grid.fold(0.0, (a, c) => a + c.max * c.coef);
    final rows = names.isEmpty ? List.filled(blank, '') : names;
    final short = grid.map((c) => '${c.label}\n/${points(c.max)}${c.coef == 1 ? '' : ' ×${points(c.coef)}'}').toList();
    await d.table(['التلميذ', ...short, 'المجموع\n/${points(total)}'],
        [for (final n in rows) [n, for (final _ in grid) '', '']], [4, for (final _ in grid) 2, 2],
        size: 9, minRow: 26);
    await d.text('التقدير النوعي: ${qualitativeAr.join(' – ')}', size: 10.5);
    if (topic != null) await d.text('مؤشّر خاصّ بالموضوع: ${topic.s('crit')}', size: 10.5);
  }

  /// kind: animator | participation | progress
  static Future<Uint8List> certificate(
      {required String kind,
      required List<String> names,
      required String day,
      String? topic,
      String school = '',
      String teacher = '',
      String className = ''}) async {
    final (title, body, image) = switch (kind) {
      'animator' => (
          'شهادة المنشّط الصغير',
          topic == null
              ? 'تقديرًا للنجاح في تنشيط حصّة حوار في القسم بثقة واحترام'
              : 'تقديرًا للنجاح في تنشيط حصّة حول موضوع «$topic» بثقة واحترام',
          'studio-microphone'
        ),
      'participation' => ('شهادة المشاركة', 'تقديرًا للمشاركة الفعّالة في الحوار واحترام آداب النقاش', 'person-raising-hand'),
      _ => ('شهادة التطوّر في التواصل الشفوي', 'تقديرًا للتحسّن الملحوظ في التعبير والاستماع وتقديم الحجج', 'chart-increasing'),
    };
    final d = PdfDoc(landscape: true, footer: '');
    for (final n in names) {
      if (d.pages > 0) {
        await d.newPage();
      } else {
        d.begin();
      }
      d.box(Rect.fromLTWH(22, 22, d.width - 44, d.height - 44), const Color(0xFF0F8A5F),
          fill: const Color(0xFFFFFCF5), radius: 26, w: 5);
      d.box(Rect.fromLTWH(34, 34, d.width - 68, d.height - 68), const Color(0xFFE08A2E), radius: 18, w: 1.5);
      final logo = await d.image('assets/images/logo.png');
      if (logo != null) d.drawImageFit(logo, Rect.fromLTWH(d.width - 150, 48, 96, 96));
      final img = await d.image(art(image));
      if (img != null) d.drawImageFit(img, const Rect.fromLTWH(56, 52, 84, 84));
      void line(String s, double top, double size,
              {String family = 'Tajawal', Color color = const Color(0xFF1E2B28), FontWeight w = FontWeight.w500}) =>
          d.layout(s, size, family: family, color: color, weight: w, width: d.width - 160, align: TextAlign.center)
              .paint(d.canvas, Offset(80, top));
      if (school.isNotEmpty) line(school, 58, 14);
      line(title, 92, 42, family: 'Lalezar', color: const Color(0xFF0F8A5F));
      line('تُمنح هذه الشهادة إلى', 190, 17);
      line(n, 222, 38, family: 'Lalezar', color: const Color(0xFFB8620F));
      line(body, 300, 19);
      line('«نتكلّم بثقة، نتحاور باحترام، ونستنتج معًا»', 350, 16, color: const Color(0xFF1698A5), w: FontWeight.w700);
      line([if (className.isNotEmpty) 'القسم: $className', 'التاريخ: $day'].join('      '), 420, 14);
      line('المعلّم(ة): ${teacher.isEmpty ? '........................' : teacher}            الإمضاء: ........................', 460, 14);
    }
    return d.save();
  }

  static Future<Uint8List> classReport(
      {required String className, required String day, required List<Map<String, Object?>> summary,
      required List<Map<String, Object?>> sessions}) async {
    final d = PdfDoc(footer: 'تقرير خاصّ بالمعلّمة – لا يُعلّق في القسم');
    await d.title('تقرير القسم: $className', sub: day);
    await d.heading('متابعة التلاميذ (ترتيب أبجدي)');
    await d.table(
        ['التلميذ', 'نشّط', 'تدخّلات', 'غيابات', 'أوسمة', 'التقدير'],
        [
          for (final r in summary)
            [
              r['name'] as String,
              '${r['turns']}',
              '${r['talks']}',
              '${r['absences']}',
              '${r['badges']}',
              r['ratio'] == null ? '—' : qualitativeAr[qualitativeIndex((r['ratio'] as num).toDouble())]
            ]
        ],
        [5, 2, 2, 2, 2, 3]);
    await d.heading('سجلّ الحصص');
    await d.table(
        ['التاريخ', 'الموضوع', 'المنشّط', 'المدّة', 'متدخّلون'],
        [
          for (final s in sessions)
            [
              (s['started_at'] as String).substring(0, 10),
              s['title'] as String,
              (s['animator'] ?? '—') as String,
              mmss((s['spent'] ?? 0) as int),
              '${s['speakers']}'
            ]
        ],
        [3, 5, 4, 2, 2]);
    return d.save();
  }

  static Future<Uint8List> studentReport(
      {required Student student, required String className, required String day,
      required List<Map<String, Object?>> evaluations, required Map<String, int> badges}) async {
    final d = PdfDoc(footer: 'تقرير فردي خاصّ بالمعلّمة والوليّ');
    await d.title(student.name, sub: '$className  •  $day');
    await d.heading('التقييمات');
    if (evaluations.isEmpty) await d.text('لا توجد تقييمات بعد.');
    for (final e in evaluations) {
      final sc = (jsonDecode(e['scores'] as String) as List).cast<Map<String, dynamic>>();
      await d.text(
          '${(e['started_at'] as String).substring(0, 10)} – ${e['title']} – ${e['grid'] == 'animator' ? 'منشّط' : 'مشارك'}'
          ' – ${qualitativeAr[e['quality'] as int]} (${points(e['total'] as num)}/${points(e['out_of'] as num)})',
          weight: FontWeight.w700);
      await d.table(['المعيار', 'النقاط'],
          [for (final s in sc) [s['label'] as String, '${points(s['points'] as num)}/${points(s['max'] as num)}']], [5, 2]);
      if ((e['note'] as String).isNotEmpty) await d.text('ملاحظة: ${e['note']}');
    }
    await d.heading('الأوسمة');
    if (badges.isEmpty) {
      await d.text('لا توجد أوسمة بعد.');
    } else {
      await d.bullets([
        for (final b in badgeDefs)
          if (badges[b.id] != null) '${b.ar}  ×${badges[b.id]}'
      ]);
    }
    if (student.note.isNotEmpty) {
      await d.heading('ملاحظات');
      await d.text(student.note);
    }
    return d.save();
  }
}
