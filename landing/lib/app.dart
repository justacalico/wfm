import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'common.dart';
import 'l10n/app_localizations.dart';
import 'pages/clients_page.dart';
import 'pages/deployment_page.dart';
import 'pages/downloads_page.dart';
import 'pages/home_page.dart';
import 'pages/info_page.dart';
import 'pages/server_page.dart';
import 'routes.dart';

class LandingApp extends StatefulWidget {
  const LandingApp({super.key});
  @override
  State<LandingApp> createState() => LandingAppState();
}

class LandingAppState extends State<LandingApp> {
  LandingTheme _theme = LandingTheme.system;
  Locale? _locale;

  LandingTheme get landingTheme => _theme;
  Locale? get appLocale => _locale;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      setState(() {
        _theme = LandingTheme.values[p.getInt('theme') ?? 0];
        final code = p.getString('locale');
        if (code != null && code.isNotEmpty) {
          final parts = code.split('_');
          _locale = Locale(
            parts[0],
            parts.length > 1 && parts[1].isNotEmpty ? parts[1] : null,
          );
        }
      });
    });
  }

  void setTheme(LandingTheme t) {
    setState(() => _theme = t);
    SharedPreferences.getInstance().then((p) => p.setInt('theme', t.index));
  }

  void setLocale(Locale? l) {
    setState(() => _locale = l);
    SharedPreferences.getInstance().then(
      (p) => l == null
          ? p.remove('locale')
          : p.setString(
              'locale',
              l.countryCode == null
                  ? l.languageCode
                  : '${l.languageCode}_${l.countryCode}',
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = _theme == LandingTheme.oled
        ? landingThemeData(Brightness.dark, oled: true)
        : landingThemeData(Brightness.dark);
    return LandingSettings(
      theme: _theme,
      locale: _locale,
      onThemeChanged: setTheme,
      onLocaleChanged: setLocale,
      child: MaterialApp(
        onGenerateTitle: (context) => context.l10n.appTitle,
        debugShowCheckedModeBanner: false,
        theme: landingThemeData(Brightness.light),
        darkTheme: dark,
        themeMode: switch (_theme) {
          LandingTheme.system => ThemeMode.system,
          LandingTheme.light => ThemeMode.light,
          _ => ThemeMode.dark,
        },
        locale: _locale,
        supportedLocales: landingLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        routes: {
          LandingRoutes.home: (_) => const HomePage(),
          LandingRoutes.info: (_) => const InfoPage(),
          LandingRoutes.server: (_) => const ServerPage(),
          LandingRoutes.clients: (_) => const ClientsPage(),
          LandingRoutes.deployment: (_) => const DeploymentPage(),
          LandingRoutes.downloads: (_) => const DownloadsPage(),
        },
      ),
    );
  }
}
