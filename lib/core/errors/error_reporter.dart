import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../utils/logger.dart';
import 'exceptions.dart';
import 'failures.dart';

/// Root messenger so errors can be shown from outside the widget tree.
final rootMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// Turns any thrown object into a short message a user can act on.
String friendlyError(Object error) {
  if (error is AppException) return error.message;
  if (error is Failure) return error.message;
  if (error is TimeoutException) {
    return 'Server took too long to respond. Check your connection and retry.';
  }
  if (error is SocketException || error is http.ClientException) {
    return 'Cannot reach the server. Check your internet connection.';
  }
  if (error is FormatException) {
    return 'Unexpected response from server.';
  }
  try {
    final msg = (error as dynamic).message;
    if (msg is String && msg.trim().isNotEmpty) return msg;
  } catch (_) {}
  return error.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
}

String? _lastMessage;
DateTime _lastShownAt = DateTime.fromMillisecondsSinceEpoch(0);

/// Shows [error] as a red SnackBar; identical messages within 2s are dropped.
void reportError(Object error, [StackTrace? stack]) {
  final message = friendlyError(error);
  AppLogger.error(message, error, stack);
  showErrorMessage(message);
}

void showErrorMessage(String message) {
  final now = DateTime.now();
  if (message == _lastMessage &&
      now.difference(_lastShownAt) < const Duration(seconds: 2)) {
    return;
  }
  _lastMessage = message;
  _lastShownAt = now;

  // Provider updates can happen mid-build; defer to after the frame.
  SchedulerBinding.instance.addPostFrameCallback((_) {
    final messenger = rootMessengerKey.currentState;
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 5),
          action: SnackBarAction(
            label: 'OK',
            textColor: Colors.white,
            onPressed: () {},
          ),
        ),
      );
  });
  SchedulerBinding.instance.ensureVisualUpdate();
}

/// Surfaces provider failures and view-model `errorMessage` changes globally,
/// so an action that fails never looks like "nothing happened".
class ErrorSurfacingObserver extends ProviderObserver {
  const ErrorSurfacingObserver();

  @override
  void providerDidFail(
    ProviderBase<Object?> provider,
    Object error,
    StackTrace stackTrace,
    ProviderContainer container,
  ) {
    reportError(error, stackTrace);
  }

  @override
  void didUpdateProvider(
    ProviderBase<Object?> provider,
    Object? previousValue,
    Object? newValue,
    ProviderContainer container,
  ) {
    final next = _errorMessageOf(newValue);
    if (next == null || next.isEmpty) return;
    if (next == _errorMessageOf(previousValue)) return;
    AppLogger.error('${provider.name ?? provider.runtimeType}: $next');
    showErrorMessage(next);
  }

  static String? _errorMessageOf(Object? state) {
    if (state == null ||
        state is AsyncValue ||
        state is num ||
        state is String ||
        state is bool ||
        state is Iterable ||
        state is Map) {
      return null;
    }
    try {
      final msg = (state as dynamic).errorMessage;
      return msg is String ? msg : null;
    } catch (_) {
      return null;
    }
  }
}

/// Catches errors thrown from async tap handlers that nobody awaited.
void installGlobalErrorHandlers() {
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    previous?.call(details);
    if (details.exception is! FlutterError) {
      reportError(details.exception, details.stack);
    }
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    reportError(error, stack);
    return true;
  };
}
