// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nmsflutter/app.dart';
import 'package:nmsflutter/core/app_config.dart';
import 'package:nmsflutter/core/api_client.dart';
import 'package:nmsflutter/features/chat/chat_screen.dart';
import 'package:nmsflutter/features/friends/friends_screen.dart';
import 'package:nmsflutter/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

void _serveApi(Dio dio, Map<String, dynamic> Function(RequestOptions) route) {
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        try {
          handler.resolve(
            Response(
              requestOptions: options,
              data: {'ok': true, 'data': route(options)},
            ),
          );
        } catch (error) {
          handler.reject(DioException(requestOptions: options, error: error));
        }
      },
    ),
  );
}

Future<void> _pumpAuthenticated(
  WidgetTester tester,
  Widget screen,
  Dio dio,
) async {
  final state = AppState(ApiClient(dio: dio))
    ..user = {'id': 1, 'username': 'Me'}
    ..isRestoring = false;
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => state,
      child: MaterialApp(home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('shows authentication screen while session is restoring', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppState(ApiClient()),
        child: const NmsApp(),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsWidgets);
  });

  testWidgets('friend rows open API-backed profiles', (
    WidgetTester tester,
  ) async {
    final dio = Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl));
    _serveApi(dio, (options) {
      if (options.uri.path.endsWith('/friends')) {
        return {
          'friends': [
            {'id': 42, 'username': 'Alice', 'avatar_url': null, 'bio': 'Hi'},
          ],
          'incoming_requests': <dynamic>[],
          'outgoing_requests': <dynamic>[],
        };
      }
      if (options.uri.path.endsWith('/users/profile')) {
        return {
          'user': {
            'id': 42,
            'username': 'Alice',
            'avatar_url': null,
            'bio': 'Hi',
          },
          'friend_count': 1,
          'post_count': 0,
          'friendship_status': 'accepted',
        };
      }
      if (options.uri.path.endsWith('/posts')) {
        return {'posts': <dynamic>[]};
      }
      throw StateError('Unexpected API request: ${options.uri}');
    });

    await _pumpAuthenticated(tester, const FriendsScreen(), dio);
    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();

    expect(find.text('1 friends  ·  0 posts'), findsOneWidget);
    expect(find.text('No posts yet'), findsOneWidget);
  });

  testWidgets('empty chat state opens new conversation search', (
    WidgetTester tester,
  ) async {
    final dio = Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl));
    _serveApi(dio, (options) {
      if (options.uri.path.endsWith('/conversations')) {
        return {'conversations': <dynamic>[], 'total_unread': 0};
      }
      if (options.uri.path.endsWith('/friends')) {
        return {
          'friends': <dynamic>[],
          'incoming_requests': <dynamic>[],
          'outgoing_requests': <dynamic>[],
        };
      }
      throw StateError('Unexpected API request: ${options.uri}');
    });

    await _pumpAuthenticated(tester, const ChatScreen(), dio);
    expect(find.text('No conversations yet'), findsOneWidget);

    await tester.tap(find.text('Start a chat'));
    await tester.pumpAndSettle();

    expect(find.text('New conversation'), findsOneWidget);
    expect(find.text('Find by name or phone'), findsOneWidget);
  });
}
