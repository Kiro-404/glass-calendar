import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'screens/home_shell.dart';
import 'screens/onboarding_screen.dart';
import 'services/academic_store.dart';
import 'services/alarm_store.dart';
import 'services/inbox_store.dart';
import 'services/card_store.dart';
import 'services/db.dart';
import 'services/donation_service.dart';
import 'services/event_store.dart';
import 'services/focus_store.dart';
import 'services/note_store.dart';
import 'services/notification_service.dart';
import 'services/settings_store.dart';
import 'services/study_plan.dart';
import 'services/widget_sync.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SettingsStore.instance.load();
  await DonationService.instance.initialize();
  await initializeDateFormatting();
  SettingsStore.instance.applyLocale();
  await Db.instance.open();
  await NotificationService.instance.init();
  await EventStore.instance.load();
  await AlarmStore.instance.load();
  await NoteStore.instance.load();
  await CardStore.instance.load();
  await FocusStore.instance.load();
  await AcademicStore.instance.load();
  await InboxStore.instance.load();
  StudyPlan.instance.attach();
  WidgetSync.instance.attach();
  runApp(const GlassCalendarApp());
}

class GlassCalendarApp extends StatelessWidget {
  const GlassCalendarApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: SettingsStore.instance,
      builder: (context, _) {
        final s = SettingsStore.instance;
        return MaterialApp(
          title: 'Glass Calendar',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          darkTheme: buildDarkTheme(),
          themeMode: switch (s.themeMode) {
            'light' => ThemeMode.light,
            'dark' => ThemeMode.dark,
            _ => ThemeMode.system,
          },
          locale: Locale(s.effectiveLang),
          supportedLocales: const [Locale('en'), Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          builder: (context, child) =>
              _ThemeShell(child: child ?? const SizedBox.shrink()),
          home: AnimatedSwitcher(
            duration: const Duration(milliseconds: 350),
            child: s.onboarded
                ? const HomeShell(key: ValueKey('home'))
                : const OnboardingScreen(key: ValueKey('onboarding')),
          ),
        );
      },
    );
  }
}

/// Applies system-bar styling only. Theme colours are provided by separate
/// light and dark ThemeData instances above; the UI is never colour-inverted.
class _ThemeShell extends StatelessWidget {
  final Widget child;
  const _ThemeShell({required this.child});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final overlay = (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
        .copyWith(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(value: overlay, child: child);
  }
}
