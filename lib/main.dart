import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'application/session_controller.dart';
import 'features/auth/api_login_screen.dart';
import 'features/platform/platform_screen.dart';
import 'features/workspace/workspace_screen.dart';
import 'ui/brand_theme.dart';
import 'ui/theme_toggle.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();
  SharedPreferences? preferences;
  try {
    preferences = await SharedPreferences.getInstance();
  } catch (_) {}
  runApp(BarberApp(preferences: preferences));
}

class BarberApp extends StatefulWidget {
  const BarberApp({super.key, this.preferences, this.apiBase, this.transport});
  final SharedPreferences? preferences;
  final Uri? apiBase;
  final http.Client? transport;
  static const themePreferenceKey = 'barber.dark_theme';
  @override
  State<BarberApp> createState() => _BarberAppState();
}

class _BarberAppState extends State<BarberApp> {
  late bool dark =
      widget.preferences?.getBool(BarberApp.themePreferenceKey) ?? true;
  late final SessionController session;
  final navigator = GlobalKey<NavigatorState>();
  Object? scope;
  Future<void> pendingSave = Future.value();
  @override
  void initState() {
    super.initState();
    tzdata.initializeTimeZones();
    const configured = String.fromEnvironment('API_BASE_URL');
    session = SessionController(
        base: widget.apiBase ??
            (configured.isNotEmpty
                ? Uri.parse(configured)
                : Uri.base.resolve('/api/v1/')),
        transport: widget.transport);
    session.addListener(checkScope);
  }

  void checkScope() {
    final next = session.inTenant
        ? session.tenant
        : session.isSuperadmin
            ? session.platform
            : null;
    if (!identical(scope, next)) {
      scope = next;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) navigator.currentState?.popUntil((route) => route.isFirst);
      });
    }
  }

  void toggle() {
    setState(() => dark = !dark);
    final value = dark;
    pendingSave = pendingSave.then((_) async {
      await widget.preferences?.setBool(BarberApp.themePreferenceKey, value);
    }).catchError((Object _) {});
  }

  @override
  void dispose() {
    session.removeListener(checkScope);
    session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
      title: 'Barber • Gestão',
      navigatorKey: navigator,
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate
      ],
      debugShowCheckedModeBanner: false,
      theme: buildBrandTheme(brightness: Brightness.light),
      darkTheme: buildBrandTheme(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      themeAnimationDuration: Duration.zero,
      builder: (context, child) => ThemeControl(
          isDark: dark,
          onToggle: toggle,
          child: child ?? const SizedBox.shrink()),
      home: ListenableBuilder(
          listenable: session,
          builder: (context, _) => session.inTenant
              ? WorkspaceScreen(
                  key: ObjectKey(session.tenant), session: session)
              : session.isSuperadmin
                  ? PlatformScreen(
                      key: ObjectKey(session.platform), session: session)
                  : ApiLoginScreen(session: session)));
}
