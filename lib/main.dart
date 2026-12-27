import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:marginalia/l10n/app_strings.dart';
import 'package:flutter/services.dart';

import 'screens/bookshelf_screen.dart';
import 'services/app_settings.dart';
import 'services/auth_service.dart';
import 'services/phone_pdf_library.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Allow the application to draw behind Android system bars.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  await pdfrxFlutterInitialize();
  await AppSettings.instance.load();
  await authService.load();

  runApp(const MarginaliaApp());

  unawaited(PhonePdfLibrary.instance.start());
}

class MarginaliaApp extends StatelessWidget {
  const MarginaliaApp({super.key});

  ThemeData _theme(Brightness brightness) => ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF3E2723),
      brightness: brightness,
    ),
    useMaterial3: true,
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, _) {
        final settings = AppSettings.instance;
        return MaterialApp(
          title: 'Marginalia',
          debugShowCheckedModeBanner: false,
          theme: _theme(Brightness.light),
          darkTheme: _theme(Brightness.dark),
          themeMode: settings.themeMode,
          locale: Locale(settings.languageCode),
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: AppStrings.delegates,
          home: const BookshelfScreen(),
          localeResolutionCallback: (locale, supportedLocales) {
            if (locale != null &&
                AppStrings.languageNames.containsKey(locale.languageCode)) {
              return Locale(locale.languageCode);
            }
            return const Locale('en');
          },
        );
      },
    );
  }
}
