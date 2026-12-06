import 'dart:convert';
import 'dart:developer';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../config/app_config.dart';
import '../localization/locale_provider.dart';
import '../router/app_router.dart';
import 'mock_api_interceptor.dart';
import 'safe_auth_storage.dart';

/// Global callback registered by AuthNotifier to reset auth state
/// without introducing circular provider dependencies between Dio and Auth.
void Function()? onSessionExpiredCallback;

final secureStorageProvider = Provider<FlutterSecureStorage>((ref) {
  return const FlutterSecureStorage();
});

final safeAuthStorageProvider = Provider<SafeAuthStorage>((ref) {
  return SafeAuthStorage(ref.watch(secureStorageProvider));
});

final dioProvider = Provider<Dio>((ref) {
  final authStorage = ref.watch(safeAuthStorageProvider);
  final currentLocale = ref.watch(localeProvider);
  final langCode = currentLocale.languageCode;

  final dio = Dio(
    BaseOptions(
      baseUrl: AppConfig.baseUrl,
      connectTimeout: AppConfig.connectTimeout,
      receiveTimeout: AppConfig.receiveTimeout,
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'Accept-Language': langCode,
        'X-Locale': langCode,
      },
    ),
  );

  // Allow self-signed or intermediate staging certificates to prevent SSL handshake aborts
  dio.httpClientAdapter = IOHttpClientAdapter(
    createHttpClient: () {
      final client = HttpClient();
      client.badCertificateCallback =
          (X509Certificate cert, String host, int port) => true;
      return client;
    },
  );

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        // Automatically inject current language code into query parameters if not present
        if (!options.queryParameters.containsKey('lang')) {
          options.queryParameters['lang'] = langCode;
        }
        options.headers['Accept-Language'] = langCode;
        options.headers['X-Locale'] = langCode;

        final token = await authStorage.readToken();
        if (token != null && token.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $token';
        }

        log('🚀 [DIO REQUEST] ${options.method} ${options.uri}');
        final headersFormatted = options.headers.entries
            .map((e) => '   ${e.key}: ${e.value}')
            .join('\n');
        log('📋 [REQUEST HEADERS]:\n$headersFormatted');
        if (kDebugMode) {
          debugPrint('🚀 [DIO REQUEST] ${options.method} ${options.uri}');
          debugPrint('📋 [REQUEST HEADERS]:\n$headersFormatted');
        }

        if (options.data != null) {
          String bodyFormatted;
          try {
            if (options.data is FormData) {
              final formData = options.data as FormData;
              final fields = formData.fields
                  .map((e) => '   ${e.key}: ${e.value}')
                  .join('\n');
              final files = formData.files
                  .map((e) => '   ${e.key}: ${e.value.filename}')
                  .join('\n');
              bodyFormatted = 'FormData fields:\n$fields';
              if (files.isNotEmpty) {
                bodyFormatted += '\nFormData files:\n$files';
              }
            } else if (options.data is Map || options.data is List) {
              bodyFormatted =
                  const JsonEncoder.withIndent('  ').convert(options.data);
            } else {
              bodyFormatted = options.data.toString();
            }
          } catch (_) {
            bodyFormatted = options.data.toString();
          }
          log('📦 [REQUEST BODY]:\n$bodyFormatted');
          if (kDebugMode) {
            debugPrint('📦 [REQUEST BODY]:\n$bodyFormatted');
          }
        }
        return handler.next(options);
      },
      onResponse: (response, handler) {
        log('✅ [DIO RESPONSE ${response.statusCode}] ${response.requestOptions.uri}');
        if (response.data != null) {
          String resBodyFormatted;
          try {
            if (response.data is Map || response.data is List) {
              resBodyFormatted =
                  const JsonEncoder.withIndent('  ').convert(response.data);
            } else {
              resBodyFormatted = response.data.toString();
            }
          } catch (_) {
            resBodyFormatted = response.data.toString();
          }
          log('📄 [RESPONSE BODY]:\n$resBodyFormatted');
          if (kDebugMode) {
            debugPrint('📄 [RESPONSE BODY]:\n$resBodyFormatted');
          }
        }
        final resData = response.data;
        if (resData is Map) {
          final s = resData['status'];
          if (s == 1 || s == true) {
            log('🟢 [API SUCCESS: status=1] ${response.requestOptions.uri}');
          } else if (s == 0 || s == false) {
            log('🔴 [API PROBLEM: status=0] ${response.requestOptions.uri} -> ${resData['message'] ?? resData['code'] ?? 'status: 0'}');

            final msg = (resData['message'] ?? resData['code'])?.toString().toLowerCase() ?? '';
            final path = response.requestOptions.path;
            final isAuthPath = path.contains('/login') ||
                path.contains('/register') ||
                path.contains('/forgot-password') ||
                path.contains('/reset-password');
            final hadAuthHeader = response.requestOptions.headers.containsKey('Authorization') &&
                response.requestOptions.headers['Authorization']?.toString().isNotEmpty == true;
            if (!isAuthPath && hadAuthHeader && (msg.contains('unauthenticated') || msg.contains('token expired'))) {
              authStorage.readToken().then((token) async {
                if (token != null && token.isNotEmpty) {
                  log('⚠️ [AUTH] Session expired (status 0: $msg). Clearing session & redirecting to login.');
                  await authStorage.clearSession();
                  try {
                    onSessionExpiredCallback?.call();
                  } catch (_) {}
                  navigateToLoginOnSessionExpired(
                    message: langCode == 'ar'
                        ? 'انتهت صلاحية الجلسة، يرجى تسجيل الدخول مجدداً'
                        : 'Session expired. Please sign in again.',
                  );
                }
              });
            }
          }
        }
        return handler.next(response);
      },
      onError: (DioException error, handler) async {
        log('❌ [DIO ERROR] ${error.type} for ${error.requestOptions.uri}: ${error.message}');
        if (error.response?.data != null) {
          log('📄 [DIO ERROR DATA] ${error.response?.data}');
        }

        final path = error.requestOptions.path;
        final isAuthPath = path.contains('/login') ||
            path.contains('/register') ||
            path.contains('/forgot-password') ||
            path.contains('/reset-password');

        final statusCode = error.response?.statusCode;
        final resData = error.response?.data;
        final is401 = statusCode == 401;
        final hasUnauthMsg = resData is Map &&
            ((resData['message']?.toString().toLowerCase().contains('unauthenticated') == true) ||
             (resData['code']?.toString().toLowerCase().contains('unauthenticated') == true) ||
             (resData['error']?.toString().toLowerCase().contains('unauthenticated') == true));

        final hadAuthHeader = error.requestOptions.headers.containsKey('Authorization') &&
            error.requestOptions.headers['Authorization']?.toString().isNotEmpty == true;

        // If server returns 401 / Unauthenticated on an authenticated call, clean up stale/invalid auth token and redirect to login
        if (!isAuthPath && hadAuthHeader && (is401 || hasUnauthMsg)) {
          final token = await authStorage.readToken();
          if (token != null && token.isNotEmpty) {
            log('⚠️ [AUTH] Encountered 401 Unauthenticated for ${error.requestOptions.uri}. Removing invalid auth_token from storage & redirecting.');
            await authStorage.clearSession();
            try {
              onSessionExpiredCallback?.call();
            } catch (_) {}
            navigateToLoginOnSessionExpired(
              message: langCode == 'ar'
                  ? 'انتهت صلاحية الجلسة، يرجى تسجيل الدخول مجدداً'
                  : 'Session expired. Please sign in again.',
            );
          }
        }
        return handler.next(error);
      },
    ),
  );

  // Fallback to rich mock data when server is completely unreachable or offline
  dio.interceptors.add(MockApiInterceptor());

  return dio;
});
