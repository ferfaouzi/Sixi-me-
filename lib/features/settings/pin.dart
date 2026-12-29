import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/lang.dart';
import '../../core/providers.dart';

/// Crée le PIN, puis affiche le code de secours.
Future<bool> createPin(BuildContext context, WidgetRef ref) async {
  final pin = await showDialog<String>(context: context, barrierDismissible: false, builder: (_) => const _PinDialog(create: true));
  if (pin == null || !context.mounted) return false;
  final code = await PinService(ref.read(repoProvider)).setPin(pin);
  await ref.read(settingsProvider.notifier).reload();
  if (!context.mounted) return true;
  await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (x) => AlertDialog(
            title: Text(t('رمز النجدة', 'Code de secours')),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(t('اكتبي هذا الرمز على ورقة. يفتح الفضاء إذا نسيتِ الرقم السرّي، ولن يظهر مرّة أخرى.',
                  "Notez ce code sur papier. Il ouvre l'espace si vous oubliez le PIN et ne sera plus affiché.")),
              const SizedBox(height: 16),
              Directionality(
                  textDirection: TextDirection.ltr,
                  child: SelectableText(code, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: 4))),
            ]),
            actions: [FilledButton(onPressed: () => Navigator.pop(x), child: Text(t('كتبته', "C'est noté")))],
          ));
  return true;
}

/// true si l'accès enseignant est accordé.
Future<bool> askPin(BuildContext context, WidgetRef ref) async {
  if (!ref.read(settingsProvider).pinSet) return true;
  final r = await showDialog<String>(context: context, builder: (_) => const _PinDialog(create: false));
  if (r == 'recovered' && context.mounted) return createPin(context, ref);
  return r == 'ok';
}

class _PinDialog extends ConsumerStatefulWidget {
  final bool create;
  const _PinDialog({required this.create});
  @override
  ConsumerState<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends ConsumerState<_PinDialog> {
  final _a = TextEditingController(), _b = TextEditingController();
  String? _error;
  bool _recovery = false;
  int _fails = 0;
  DateTime? _until;

  Future<void> _submit() async {
    if (widget.create) {
      if (_a.text.length < 4) return setState(() => _error = t('4 أرقام على الأقل', '4 chiffres minimum'));
      if (_a.text != _b.text) return setState(() => _error = t('الرقمان غير متطابقين', 'Les deux PIN diffèrent'));
      return Navigator.pop(context, _a.text);
    }
    if (_until != null && DateTime.now().isBefore(_until!)) {
      return setState(() => _error = t('محاولات كثيرة. انتظري 30 ثانية.', 'Trop d’essais. Attendez 30 secondes.'));
    }
    final s = PinService(ref.read(repoProvider));
    final ok = _recovery ? await s.checkRecovery(_a.text) : await s.check(_a.text);
    if (!mounted) return;
    if (ok) return Navigator.pop(context, _recovery ? 'recovered' : 'ok');
    if (++_fails % 5 == 0) _until = DateTime.now().add(const Duration(seconds: 30));
    setState(() {
      _error = t('رمز غير صحيح', 'Code incorrect');
      _a.clear();
    });
  }

  Widget _field(TextEditingController c, String label, {bool first = false}) => Directionality(
        textDirection: TextDirection.ltr,
        child: TextField(
          controller: c,
          autofocus: first,
          obscureText: !_recovery,
          keyboardType: _recovery ? TextInputType.text : TextInputType.number,
          inputFormatters: _recovery ? null : [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 24, letterSpacing: 6),
          decoration: InputDecoration(labelText: label),
          onSubmitted: (_) => _submit(),
        ),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.create
            ? t('اختاري رقمًا سرّيًا لفضاء المعلّمة', "Choisissez le PIN de l'espace enseignant")
            : t('فضاء المعلّمة', 'Espace enseignant')),
        content: SizedBox(
          width: 340,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _field(_a, _recovery ? t('رمز النجدة', 'Code de secours') : t('الرقم السرّي', 'PIN'), first: true),
            if (widget.create) ...[const SizedBox(height: 12), _field(_b, t('إعادة الرقم', 'Confirmer'))],
            if (_error != null)
              Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
            if (!widget.create)
              TextButton(
                  onPressed: () => setState(() {
                        _recovery = !_recovery;
                        _a.clear();
                      }),
                  child: Text(_recovery ? t('استعمال الرقم السرّي', 'Utiliser le PIN') : t('نسيت الرقم السرّي', 'PIN oublié'))),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t('إلغاء', 'Annuler'))),
          FilledButton(onPressed: _submit, child: Text(t('دخول', 'Valider'))),
        ],
      );
}
