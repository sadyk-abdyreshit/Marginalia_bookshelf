import 'package:flutter/cupertino.dart'
    show CupertinoLocalizations, DefaultCupertinoLocalizations;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class AppStrings {
  const AppStrings(this.languageCode);

  final String languageCode;

  /// The languages the user can choose from.
  static const languageNames = <String, String>{
    'en': 'English',
    'ru': 'Русский',
  };

  static final supportedLocales = [
    for (final code in languageNames.keys) Locale(code),
  ];

  static const delegates = <LocalizationsDelegate<dynamic>>[
    _AppStringsDelegate(),
    _EnglishFallback<MaterialLocalizations>(DefaultMaterialLocalizations()),
    _EnglishFallback<WidgetsLocalizations>(DefaultWidgetsLocalizations()),
    _EnglishFallback<CupertinoLocalizations>(DefaultCupertinoLocalizations()),
  ];

  static AppStrings of(BuildContext context) {
    final strings = Localizations.of<AppStrings>(context, AppStrings);

    if (strings != null) {
      return strings;
    }

    final locale = Localizations.maybeLocaleOf(context);
    final code = locale?.languageCode ?? 'en';

    return AppStrings(languageNames.containsKey(code) ? code : 'en');
  }

  /// Looks up [key]. Placeholders like {title} are replaced from [args].
  String t(String key, [Map<String, String>? args]) {
    var text = _table[languageCode]?[key] ?? _en[key] ?? key;
    if (args != null) {
      args.forEach((name, value) {
        text = text.replaceAll('{$name}', value);
      });
    }
    return text;
  }
}

extension AppStringsContext on BuildContext {
  String tr(String key, [Map<String, String>? args]) =>
      AppStrings.of(this).t(key, args);
}

class _AppStringsDelegate extends LocalizationsDelegate<AppStrings> {
  const _AppStringsDelegate();

  @override
  bool isSupported(Locale locale) =>
      AppStrings.languageNames.containsKey(locale.languageCode);

  @override
  Future<AppStrings> load(Locale locale) =>
      SynchronousFuture<AppStrings>(AppStrings(locale.languageCode));

  @override
  bool shouldReload(covariant LocalizationsDelegate<AppStrings> old) => false;
}

/// Flutter's built-in widgets only ship English texts. This lets the app run
/// in other languages without crashing, using the English ones.
class _EnglishFallback<T> extends LocalizationsDelegate<T> {
  const _EnglishFallback(this.value);

  final T value;

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<T> load(Locale locale) => SynchronousFuture<T>(value);

  @override
  bool shouldReload(covariant LocalizationsDelegate<T> old) => false;
}

const _table = <String, Map<String, String>>{'en': _en, 'ru': _ru};

const _en = <String, String>{
  // Tabs and sections
  'home': 'Home',
  'pdfs': 'PDFs',
  'library': 'Library',
  'profile': 'Profile',
  'continueReading': 'Continue reading',
  'myPdfs': 'My PDFs',
  'physicalBooks': 'Physical books',
  'emptyHome': 'Nothing in progress.\nOpen a PDF to start reading.',
  'emptyPdfs':
      'No PDFs yet.\nTap + to import one, or turn on phone search in Settings.',
  'emptyLibrary': 'No physical books yet.\nTap + to add one.',
  'addBook': 'Add book',
  // Dialogs and messages
  'removeBookTitle': 'Remove book?',
  'removeBookBody': '"{title}" will be removed.',
  'cancel': 'Cancel',
  'remove': 'Remove',
  'errLoadBooks': 'Could not load your books.',
  'errImport': 'Could not import the PDF.',
  'errSavePhysical': 'Could not save the physical book.',
  'errOpenBook': 'Could not open "{title}".',
  'physicalHint': '"{title}" is a physical book. Long-press to remove it.',
  'noPdfAttached': '{title} has no PDF attached.',
  'pdfMissing': 'The PDF for "{title}" is no longer on this device.',
  'phonePdfNoRemove': "PDFs from your phone can't be removed from here.",
  'addedToLibrary': '"{title}" added to your library.',
  // Profile
  'profileGuestTitle': 'Welcome to Marginalia',
  'profileGuestText': 'Sign in to create your reader profile.',
  'signIn': 'Sign in',
  'signOut': 'Sign out',
  'planTitle': 'Subscription',
  'planFree': 'Free plan',
  'planPlus': 'Marginalia Plus',
  'plansSoon':
      'Paid plans are not available yet. Everything in Marginalia is free for now.',
  'statsTitle': 'Your library',
  'statPdfs': 'PDFs',
  'statPhysical': 'Physical',
  'statReading': 'Reading',
  'settings': 'Settings',
  'providerEmail': 'Email',
  'providerGoogle': 'Google',
  // Sign in
  'signInTitle': 'Sign in',
  'createAccountTitle': 'Create account',
  'nameLabel': 'Name',
  'emailLabel': 'Email',
  'passwordLabel': 'Password',
  'emailInvalid': 'Enter a valid email address',
  'passwordShort': 'At least 6 characters',
  'continueWithGoogle': 'Continue with Google',
  'or': 'or',
  'noAccount': 'No account? Create one',
  'haveAccount': 'Already have an account? Sign in',
  'demoNote':
      'Demo mode: accounts are not connected to a server yet. Your profile is stored on this phone only.',
  'googleSoon':
      'Google sign-in will be available once the account server is connected.',
  // Settings
  'settingsTitle': 'Settings',
  'appearance': 'Appearance',
  'themeMode': 'Theme',
  'themeSystem': 'System',
  'themeLight': 'Light',
  'themeDark': 'Dark',
  'themeNote':
      'Light and dark mode change menus, dialogs and settings. Shelf colors follow the wallpaper.',
  'wallpaper': 'Wallpaper',
  'wallpaperTropical': 'Tropical',
  'wallpaperMidnight': 'Midnight',
  'wallpaperDusk': 'Dusk',
  'wallpaperPaper': 'Paper',
  'language': 'Interface language',
  'filesTitle': 'Files',
  'scanPhonePdfs': 'Show PDFs from this phone',
  'scanSubtitle': "Search the phone's storage for PDF files",
  'allowAccess': 'Allow access',
  'scanAccessNeeded': 'Access to files is needed',
  'scanNow': 'Scan now',
  'scanning': 'Searching...',
  'scanFound': '{n} PDFs found',
  'accessHint': 'Turn on "Allow access to manage all files", then come back.',
  'about': 'About Marginalia',
  'version': 'Version',
  'aboutDescription':
      'A virtual bookshelf for your PDFs and paper books, with a reader built for comfort.',
};

const _ru = <String, String>{
  'home': 'Главная',
  'pdfs': 'PDF',
  'library': 'Библиотека',
  'profile': 'Профиль',
  'continueReading': 'Продолжить чтение',
  'myPdfs': 'Мои PDF',
  'physicalBooks': 'Бумажные книги',
  'emptyHome': 'Пока ничего не читается.\nОткройте PDF, чтобы начать.',
  'emptyPdfs':
      'PDF пока нет.\nНажмите +, чтобы добавить, или включите поиск по телефону в настройках.',
  'emptyLibrary': 'Бумажных книг пока нет.\nНажмите +, чтобы добавить.',
  'addBook': 'Добавить книгу',
  'removeBookTitle': 'Удалить книгу?',
  'removeBookBody': '«{title}» будет удалена.',
  'cancel': 'Отмена',
  'remove': 'Удалить',
  'errLoadBooks': 'Не удалось загрузить книги.',
  'errImport': 'Не удалось импортировать PDF.',
  'errSavePhysical': 'Не удалось сохранить книгу.',
  'errOpenBook': 'Не удалось открыть «{title}».',
  'physicalHint':
      '«{title}» — бумажная книга. Нажмите и удерживайте, чтобы удалить.',
  'noPdfAttached': 'У «{title}» нет прикреплённого PDF.',
  'pdfMissing': 'PDF «{title}» больше нет на устройстве.',
  'phonePdfNoRemove': 'PDF с телефона нельзя удалить отсюда.',
  'addedToLibrary': '«{title}» добавлена в библиотеку.',
  'profileGuestTitle': 'Добро пожаловать в Marginalia',
  'profileGuestText': 'Войдите, чтобы создать профиль читателя.',
  'signIn': 'Войти',
  'signOut': 'Выйти',
  'planTitle': 'Подписка',
  'planFree': 'Бесплатный тариф',
  'planPlus': 'Marginalia Plus',
  'plansSoon':
      'Платные тарифы пока недоступны. Сейчас всё в Marginalia бесплатно.',
  'statsTitle': 'Ваша библиотека',
  'statPdfs': 'PDF',
  'statPhysical': 'Бумажные',
  'statReading': 'Читаю',
  'settings': 'Настройки',
  'providerEmail': 'Эл. почта',
  'providerGoogle': 'Google',
  'signInTitle': 'Вход',
  'createAccountTitle': 'Создать аккаунт',
  'nameLabel': 'Имя',
  'emailLabel': 'Эл. почта',
  'passwordLabel': 'Пароль',
  'emailInvalid': 'Введите корректный адрес почты',
  'passwordShort': 'Не менее 6 символов',
  'continueWithGoogle': 'Продолжить с Google',
  'or': 'или',
  'noAccount': 'Нет аккаунта? Создать',
  'haveAccount': 'Уже есть аккаунт? Войти',
  'demoNote':
      'Демо-режим: аккаунты пока не подключены к серверу. Профиль хранится только на этом телефоне.',
  'googleSoon':
      'Вход через Google появится после подключения сервера аккаунтов.',
  'settingsTitle': 'Настройки',
  'appearance': 'Оформление',
  'themeMode': 'Тема',
  'themeSystem': 'Системная',
  'themeLight': 'Светлая',
  'themeDark': 'Тёмная',
  'themeNote':
      'Светлая и тёмная темы меняют меню, диалоги и настройки. Цвета полок зависят от обоев.',
  'wallpaper': 'Обои',
  'wallpaperTropical': 'Тропики',
  'wallpaperMidnight': 'Полночь',
  'wallpaperDusk': 'Сумерки',
  'wallpaperPaper': 'Бумага',
  'language': 'Язык интерфейса',
  'filesTitle': 'Файлы',
  'scanPhonePdfs': 'Показывать PDF с телефона',
  'scanSubtitle': 'Поиск PDF-файлов в памяти телефона',
  'allowAccess': 'Разрешить доступ',
  'scanAccessNeeded': 'Нужен доступ к файлам',
  'scanNow': 'Сканировать',
  'scanning': 'Идёт поиск...',
  'scanFound': 'Найдено PDF: {n}',
  'accessHint':
      'Включите «Разрешить доступ к управлению всеми файлами» и вернитесь.',
  'about': 'О приложении Marginalia',
  'version': 'Версия',
  'aboutDescription':
      'Виртуальная книжная полка для ваших PDF и бумажных книг и удобная читалка.',
};
