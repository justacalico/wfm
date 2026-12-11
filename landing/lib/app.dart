import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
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
import 'shell.dart';

class LandingApp extends StatefulWidget {
  const LandingApp({super.key});
  @override
  State<LandingApp> createState() => LandingAppState();
}

class LandingAppState extends State<LandingApp> with WidgetsBindingObserver {
  LandingTheme _theme = LandingTheme.system;
  Locale? _locale;
  final _pages = GlobalKey<NavigatorState>();
  final _frame = GlobalKey<_SiteFrameState>();
  final _location = LandingLocation();

  LandingTheme get landingTheme => _theme;
  Locale? get appLocale => _locale;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _location.dispose();
    super.dispose();
  }

  @override
  Future<bool> didPopRoute() {
    final frame = _frame.currentState;
    if (frame == null) return Future.value(false);
    return Future.value(frame.dismissTop());
  }

  void _open(String route) {
    _pages.currentState?.pushNamed(route);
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
        navigatorKey: _pages,
        navigatorObservers: [_location],
        onGenerateRoute: _pageRoute,
        builder: (context, child) {
          return _PageSlot(
            pages: child ?? const SizedBox.shrink(),
            child: _SiteFrame(
              key: _frame,
              route: _location.route,
              onNavigate: _open,
            ),
          );
        },
      ),
    );
  }
}

Route<void>? _pageRoute(RouteSettings settings) {
  final page = switch (settings.name) {
    LandingRoutes.home => const HomePage(),
    LandingRoutes.info => const InfoPage(),
    LandingRoutes.server => const ServerPage(),
    LandingRoutes.clients => const ClientsPage(),
    LandingRoutes.deployment => const DeploymentPage(),
    LandingRoutes.downloads => const DownloadsPage(),
    _ => null,
  };
  if (page == null) return null;
  return PageRouteBuilder<void>(
    settings: settings,
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
    pageBuilder: (_, __, ___) => page,
    transitionsBuilder: (_, __, ___, child) => child,
  );
}

class LandingLocation extends NavigatorObserver {
  final ValueNotifier<String> route = ValueNotifier(LandingRoutes.home);
  var _disposed = false;

  void _apply(Route<dynamic>? next) {
    final name = next?.settings.name;
    if (_disposed || name == null || !name.startsWith('/')) return;
    if (route.value == name) return;
    final phase = SchedulerBinding.instance.schedulerPhase;
    final duringBuild = phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks;
    if (!duringBuild) {
      route.value = name;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed || route.value == name) return;
      route.value = name;
    });
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _apply(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _apply(previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _apply(newRoute);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _apply(previousRoute);
  }

  void dispose() {
    _disposed = true;
    route.dispose();
  }
}

class _PageSlot extends InheritedWidget {
  final Widget pages;

  const _PageSlot({required this.pages, required super.child});

  static Widget of(BuildContext context) {
    final slot = context.dependOnInheritedWidgetOfExactType<_PageSlot>();
    return slot!.pages;
  }

  @override
  bool updateShouldNotify(_PageSlot old) => pages != old.pages;
}

class _SiteFrame extends StatefulWidget {
  final ValueNotifier<String> route;
  final ValueChanged<String> onNavigate;

  const _SiteFrame({
    super.key,
    required this.route,
    required this.onNavigate,
  });

  @override
  State<_SiteFrame> createState() => _SiteFrameState();
}

class _SiteFrameState extends State<_SiteFrame> {
  final _dismissers = <VoidCallback>[];
  late final OverlayEntry _content;

  @override
  void initState() {
    super.initState();
    _content = OverlayEntry(builder: _buildContent);
  }

  void _register(VoidCallback dismiss) => _dismissers.add(dismiss);

  void _unregister(VoidCallback dismiss) => _dismissers.remove(dismiss);

  bool dismissTop() {
    if (_dismissers.isEmpty) return false;
    _dismissers.last();
    return true;
  }

  Widget _buildContent(BuildContext context) {
    final pages = _PageSlot.of(context);
    return LandingChrome(
      overlay: Overlay.of(context),
      register: _register,
      unregister: _unregister,
      child: ValueListenableBuilder<String>(
        valueListenable: widget.route,
        builder: (context, current, _) {
          return _ChromeLayout(
            header: Semantics(
              sortKey: const OrdinalSortKey(-1),
              child: LandingHeader(
                currentRoute: current,
                onNavigate: widget.onNavigate,
              ),
            ),
            body: pages,
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Overlay(initialEntries: [_content]);
  }
}

class _ChromeLayout extends MultiChildRenderObjectWidget {
  _ChromeLayout({required Widget header, required Widget body})
      : super(children: [body, header]);

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderChromeLayout();
}

class _ChromeParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderChromeLayout extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ChromeParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ChromeParentData> {
  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ChromeParentData) {
      child.parentData = _ChromeParentData();
    }
  }

  @override
  void performLayout() {
    final body = firstChild!;
    final header = childAfter(body)!;
    final width = constraints.maxWidth;
    final height = constraints.maxHeight;
    header.layout(BoxConstraints(maxWidth: width), parentUsesSize: true);
    final headerHeight = header.size.height;
    final bodyHeight = height - headerHeight;
    body.layout(
      BoxConstraints.tightFor(
        width: width,
        height: bodyHeight < 0 ? 0 : bodyHeight,
      ),
      parentUsesSize: true,
    );
    (body.parentData as _ChromeParentData).offset = Offset(0, headerHeight);
    (header.parentData as _ChromeParentData).offset = Offset.zero;
    size = Size(width, height);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return defaultHitTestChildren(result, position: position);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    defaultPaint(context, offset);
  }
}
