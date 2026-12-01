// Gene - Nov 07, 2026: Structured error telemetry logger replacing silent catch blocks across repositories and services
// Gene - December, 2, 2026: Added external telemetry sink callback (Sentry / Crashlytics / OTel integration hook)
import 'package:flutter/foundation.dart';

class AppErrorEvent {
  final String service;
  final String operation;
  final Object error;
  final StackTrace? stackTrace;
  final DateTime timestamp;

  const AppErrorEvent({
    required this.service,
    required this.operation,
    required this.error,
    this.stackTrace,
    required this.timestamp,
  });

  @override
  String toString() =>
      '[$service.$operation] $error (${timestamp.toIso8601String()})';
}

typedef AppErrorTelemetrySink = void Function(AppErrorEvent event);

class AppErrorLogger {
  AppErrorLogger._();

  static final List<AppErrorEvent> _events = [];
  static const int defaultMaxBufferSize = 100;

  /// Optional external telemetry sink (wire Sentry.captureException / FirebaseCrashlytics here at app startup).
  static AppErrorTelemetrySink? telemetrySink;

  static List<AppErrorEvent> get recentEvents => List.unmodifiable(_events);

  static void report({
    required String service,
    required String operation,
    required Object error,
    StackTrace? stackTrace,
    int maxBufferSize = defaultMaxBufferSize,
    bool logToConsole = false,
  }) {
    final event = AppErrorEvent(
      service: service,
      operation: operation,
      error: error,
      stackTrace: stackTrace,
      timestamp: DateTime.now(),
    );

    _events.insert(0, event);
    if (_events.length > maxBufferSize) {
      _events.removeRange(maxBufferSize, _events.length);
    }

    final sink = telemetrySink;
    if (sink != null) {
      try {
        sink(event);
      } catch (_) {}
    }

    if (logToConsole && kDebugMode) {
      debugPrint(event.toString());
    }
  }

  static void clear() {
    _events.clear();
  }
}
