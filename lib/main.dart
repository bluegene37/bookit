// Gene - Nov, 03, 2026: Implemented BookIt entrypoint with Riverpod, NeumorphicTheme (Light/Dark), GoRouter, and Supabase initialization
// Gene - Dec, 23, 2026: add global error boundaries and fallback error widget
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
// Gene - Nov, 08, 2026: Added flutter_web_plugins url_strategy import for clean path-based URLs on Vercel Web deployments
import 'package:flutter_web_plugins/url_strategy.dart';
// Gene - Dec, 19, 2026: import go_router so imperative push/go updates browser URL
import 'package:go_router/go_router.dart';

import 'core/theme/neumorphic_theme.dart';
import 'core/theme/theme_mode_provider.dart';
import 'core/router/app_router.dart';
import 'core/utils/app_error_logger.dart';
import 'services/supabase_service.dart';
// Gene - Dec, 25, 2026: import generated EN/FIL localizations and persisted localeProvider
import 'core/l10n/locale_provider.dart';
import 'l10n/app_localizations.dart';
// Gene - Dec, 30, 2026: import persisted PHP/USD display currency provider
import 'core/currency/currency_provider.dart';
import 'models/platform_config.dart';

/*
// Gene - Nov, 03, 2026: Original main() without path URL strategy
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SupabaseService.initialize();
  runApp(const ProviderScope(child: BookItApp()));
}
*/

// Gene - Nov, 08, 2026: Enabled usePathUrlStrategy() so Vercel SPA rewrites serve clean paths (/admin, /my-bookings) without /#/ hash fragments
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Gene - Dec, 23, 2026: capture uncaught framework, async, and build errors
  FlutterError.onError = (details) {
    AppErrorLogger.report(
      service: 'FlutterError',
      operation: 'onError',
      error: details.exception,
      stackTrace: details.stack,
      logToConsole: kDebugMode,
    );
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    AppErrorLogger.report(
      service: 'PlatformDispatcher',
      operation: 'onError',
      error: error,
      stackTrace: stack,
      logToConsole: kDebugMode,
    );
    return true;
  };
  ErrorWidget.builder = (details) {
    return Material(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded, size: 44),
              const SizedBox(height: 12),
              const Text(
                'Something went wrong',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                kDebugMode
                    ? details.exceptionAsString()
                    : 'Please refresh or restart BookIt and try again.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  };
  usePathUrlStrategy();
  // Gene - Dec, 19, 2026: sync address bar on context.push() and context.go()
  GoRouter.optionURLReflectsImperativeAPIs = true;
  await SupabaseService.initialize();
  runApp(const ProviderScope(child: BookItApp()));
}

class BookItApp extends ConsumerWidget {
  const BookItApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final locale = ref.watch(localeProvider);
    // Gene - Dec, 30, 2026: sync app-wide PHP/USD display currency (defaults to PHP)
    final displayCurrency = ref.watch(displayCurrencyProvider);
    PlatformConfig.activeDisplayCurrency = displayCurrency;

    /*
    return MaterialApp.router(
      title: 'BookIt - Universal Booking Platform',
      debugShowCheckedModeBanner: false,
      theme: NeumorphicTheme.lightTheme,
      darkTheme: NeumorphicTheme.darkTheme,
      themeMode: themeMode,
      routerConfig: appRouter,
    );
    */
    // Gene - Dec, 25, 2026: enable flutter_localizations (EN + FIL) on root MaterialApp
    return MaterialApp.router(
      title: 'BookIt - Universal Booking Platform',
      debugShowCheckedModeBanner: false,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: NeumorphicTheme.lightTheme,
      darkTheme: NeumorphicTheme.darkTheme,
      themeMode: themeMode,
      routerConfig: appRouter,
    );
  }
}

/*
// Gene - Nov, 03, 2026: Preserved initial counter boilerplate for documentation and history
void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Flutter Demo',
      theme: ThemeData(
        colorScheme: .fromSeed(seedColor: Colors.deepPurple),
      ),
      home: const MyHomePage(title: 'Flutter Demo Home Page'),
    );
  }
}

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key, required this.title});

  final String title;

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  int _counter = 0;

  void _incrementCounter() {
    setState(() {
      _counter++;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: Text(widget.title),
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: .center,
          children: [
            const Text('You have pushed the button this many times:'),
            Text(
              '$_counter',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _incrementCounter,
        tooltip: 'Increment',
        child: const Icon(Icons.add),
      ),
    );
  }
}
*/
