import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'core/providers.dart';
import 'core/theme.dart';
import 'features/dashboard/home_page.dart';
import 'features/lesson/session_controller.dart';

class PetitAnimateurApp extends ConsumerStatefulWidget {
  final Widget home;
  const PetitAnimateurApp({super.key, this.home = const HomePage()});
  @override
  ConsumerState<PetitAnimateurApp> createState() => _AppState();
}

class _AppState extends ConsumerState<PetitAnimateurApp> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(sessionProvider.notifier).restore();
      adaptToTv(ref);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    return MaterialApp(
      title: 'أنا المنشّط الصغير',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(dark: false),
      darkTheme: buildTheme(dark: true),
      themeMode: s.dark ? ThemeMode.dark : ThemeMode.light,
      locale: Locale(s.french ? 'fr' : 'ar'),
      supportedLocales: const [Locale('ar'), Locale('fr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      scrollBehavior: const MaterialScrollBehavior().copyWith(dragDevices: PointerDeviceKind.values.toSet()),
      // La touche centrale des télécommandes doit activer le bouton sélectionné.
      shortcuts: {
        ...WidgetsApp.defaultShortcuts,
        const SingleActivator(LogicalKeyboardKey.select): const ActivateIntent(),
        const SingleActivator(LogicalKeyboardKey.gameButtonA): const ActivateIntent(),
      },
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
            data: mq.copyWith(textScaler: TextScaler.linear((mq.textScaler.scale(1) * s.textScale).clamp(.8, 1.8))),
            child: child!);
      },
      home: widget.home,
    );
  }
}
