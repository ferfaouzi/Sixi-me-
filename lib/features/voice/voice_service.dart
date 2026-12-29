import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../../core/arabic.dart';

enum MicStatus { ok, denied, blocked, noEngine, noArabic }

/// Moteurs vocaux de l'appareil, derrière une interface remplaçable en test.
abstract class VoiceEngine {
  /// true si une voix arabe est installée.
  Future<bool> arabicVoice();
  Future<void> speak(String text, {bool slow = false});
  Future<void> stopSpeaking();
  Future<MicStatus> prepareMic();

  /// Écoute ; appelle onText (texte, final) ou onError (code du moteur). L'audio n'est jamais enregistré.
  Future<void> listen({
    required bool onDevice,
    required void Function(String text, bool isFinal) onText,
    required void Function(String code) onError,
  });
  Future<void> stopListening();
}

class DeviceVoice implements VoiceEngine {
  final _tts = FlutterTts();
  final _stt = SpeechToText();
  bool? _voice;
  String? _locale;
  void Function(String)? _onError;

  @override
  Future<bool> arabicVoice() async {
    if (_voice != null) return _voice!;
    try {
      for (final l in ['ar', 'ar-SA', 'ar-TN', 'ar-EG']) {
        if (await _tts.isLanguageAvailable(l) == true) {
          await _tts.setLanguage(l);
          return _voice = true;
        }
      }
    } catch (_) {}
    return false; // non mémorisé : l'enseignante peut installer une voix puis réessayer
  }

  @override
  Future<void> speak(String text, {bool slow = false}) async {
    await _tts.stop();
    await _tts.setSpeechRate(slow ? .28 : .45);
    await _tts.speak(text.replaceAll('…', '، '));
  }

  @override
  Future<void> stopSpeaking() async => _tts.stop();

  @override
  Future<MicStatus> prepareMic() async {
    final p = await Permission.microphone.request();
    if (p.isPermanentlyDenied) return MicStatus.blocked;
    if (!p.isGranted) return MicStatus.denied;
    if (!await _stt.initialize(onError: (e) => _onError?.call(e.errorMsg))) return MicStatus.noEngine;
    final locales = await _stt.locales();
    final ar = locales.where((l) => l.localeId.toLowerCase().startsWith('ar'));
    if (ar.isEmpty) return MicStatus.noArabic;
    _locale = (ar.where((l) => l.localeId.contains('TN')).firstOrNull ?? ar.first).localeId;
    return MicStatus.ok;
  }

  @override
  Future<void> listen(
      {required bool onDevice,
      required void Function(String, bool) onText,
      required void Function(String) onError}) async {
    _onError = onError;
    await _stt.listen(
      onResult: (r) => onText(r.recognizedWords, r.finalResult),
      listenOptions: SpeechListenOptions(
        onDevice: onDevice,
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.dictation,
        localeId: _locale,
        listenFor: const Duration(seconds: 45),
        pauseFor: const Duration(seconds: 5),
      ),
    );
  }

  @override
  Future<void> stopListening() async => _stt.stop();
}

final voiceProvider = Provider<VoiceEngine>((ref) => DeviceVoice());

/// Encouragement construit sur le contenu de la phrase.
/// Règles simples et bienveillantes : ni note, ni jugement sur l'accent ou la prononciation.
String encourage(String said, {List<String> keywords = const []}) {
  final s = normalizeAr(said);
  if (s.isEmpty) return 'لم أسمعك جيّدًا. خذ نفسًا عميقًا وأعد المحاولة بهدوء.';
  bool has(List<String> w) => w.any((x) => RegExp('(^| )[وف]?${normalizeAr(x)}').hasMatch(s));
  final reason = has(['لأن', 'بسبب', 'لذلك', 'والسبب', 'على خاطر', 'خاطر']);
  final example = has(['مثل', 'مثلا', 'مرة', 'عندما', 'ذات يوم', 'كي']);
  if (s.split(' ').length < 4) return 'بداية جيّدة! حاول أن تقول جملة أطول تشرح فيها فكرتك.';
  if (reason && example) return 'أحسنت! قدّمت حجّة ومثالًا. اسأل الآن زميلًا: هل توافقني الرأي؟';
  if (reason) return 'أحسنت، هل يمكنك أن تضيف مثالًا من حياتك المدرسية؟';
  if (example) return 'مثال جميل! ماذا نستنتج منه؟ ابدأ بـ«لذلك أرى أنّ…»';
  final used = keywords.where((k) => containsAr(said, k)).firstOrNull;
  if (used != null) return 'أحسنت استعمال كلمة «$used». لماذا ترى ذلك؟ ابدأ بـ«لأنّ…»';
  return 'فكرة واضحة. علّل رأيك: ابدأ بـ«لأنّ…»';
}

/// Message en arabe pour chaque situation où le micro ne peut pas servir.
String micMessage(MicStatus s) => switch (s) {
      MicStatus.ok => '',
      MicStatus.denied => 'لم يُسمح باستعمال الميكروفون. يمكنك مواصلة التدرّب بصوتك دون تسجيل، ثم الضغط على «تكلّمت».',
      MicStatus.blocked => 'الميكروفون محجوب من إعدادات الجهاز. يمكن للمعلّمة تفعيله من الإعدادات، والتدرّب ممكن دونه.',
      MicStatus.noEngine => 'لا يوجد في هذا الجهاز محرّك للتعرّف على الكلام. تدرّب بصوتك ثم اضغط «تكلّمت».',
      MicStatus.noArabic => 'اللغة العربية غير متوفّرة في محرّك التعرّف على الكلام. تدرّب بصوتك ثم اضغط «تكلّمت».',
    };

String sttErrorMessage(String code, bool onDevice) {
  if (code.contains('network')) return 'التعرّف على الكلام يحتاج إلى الإنترنت في هذا الجهاز. واصل دونه.';
  if (code.contains('language')) {
    return onDevice
        ? 'حزمة العربية للعمل دون إنترنت غير مثبّتة. واصل دونها، أو تفعّل المعلّمة الاستعمال عبر الإنترنت من الإعدادات.'
        : 'اللغة العربية غير متوفّرة في محرّك التعرّف.';
  }
  if (code.contains('no_match') || code.contains('timeout')) return 'لم أفهم الكلام جيّدًا. هذا يحدث للجميع، أعد المحاولة بهدوء.';
  return 'تعذّر التعرّف على الكلام هذه المرّة. ليس خطأك، أعد المحاولة أو اضغط «تكلّمت».';
}
