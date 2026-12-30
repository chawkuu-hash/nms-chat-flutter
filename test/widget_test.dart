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

  testWidgets('chat inbox supports unread filtering and local search', (
    WidgetTester tester,
  ) async {
    final dio = Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl));
    _serveApi(dio, (options) {
      if (options.uri.path.endsWith('/conversations')) {
        return {
          'total_unread': 2,
          'conversations': [
            {
              'id': 5,
              'type': 'direct',
              'title': 'Alice',
              'avatar_url': null,
              'peer': {'id': 2, 'username': 'Alice'},
              'unread_count': 0,
              'last_message': {
                'sender_id': 2,
                'message_type': 'text',
                'content': 'Hello there',
                'created_at': '2026-12-30 12:00:00',
              },
            },
            {
              'id': 6,
              'type': 'group',
              'title': 'Project Team',
              'avatar_url': null,
              'peer': null,
              'unread_count': 2,
              'last_message': {
                'sender_id': 3,
                'message_type': 'text',
                'content': 'Meet now',
                'created_at': '2026-12-30 12:05:00',
              },
            },
          ],
        };
      }
      throw StateError('Unexpected API request: ${options.uri}');
    });

    await _pumpAuthenticated(tester, const ChatScreen(), dio);
    expect(find.text('Alice'), findsOneWidget);
    expect(find.text('Project Team'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Unread · 2'));
    await tester.pumpAndSettle();
    expect(find.text('Alice'), findsNothing);
    expect(find.text('Project Team'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
    await tester.enterText(find.byType(TextField), 'Alice');
    await tester.pumpAndSettle();
    expect(find.text('Alice'), findsNWidgets(2));
    expect(find.text('Project Team'), findsNothing);
  });

  testWidgets('chat text messages use multipart API and show its response', (
    WidgetTester tester,
  ) async {
    final dio = Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl));
    var sentMultipart = false;
    String? sentContent;
    _serveApi(dio, (options) {
      if (options.method == 'GET' &&
          options.uri.path.endsWith('/conversations/7/messages')) {
        return {
          'messages': <dynamic>[],
          'peer_last_read_id': 0,
          'deleted_ids': <dynamic>[],
          'total_unread': 0,
        };
      }
      if (options.method == 'POST' &&
          options.uri.path.endsWith('/conversations/7/messages')) {
        final data = options.data;
        if (data is FormData) {
          sentMultipart = true;
          sentContent = Map.fromEntries(data.fields)['content'];
        }
        return {
          'message': {
            'id': 13,
            'conversation_id': 7,
            'sender_id': 1,
            'sender_name': 'Me',
            'message_type': 'text',
            'content': 'Sent by API',
            'created_at': '2026-12-30 12:00:00',
            'reply_to': null,
          },
        };
      }
      throw StateError('Unexpected API request: ${options.uri}');
    });

    await _pumpAuthenticated(
      tester,
      const ConversationScreen(conversationId: 7, title: 'Alice', peerId: 42),
      dio,
    );
    await tester.enterText(find.byType(TextField), 'Hello API');
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();

    expect(sentMultipart, isTrue);
    expect(sentContent, 'Hello API');
    expect(find.text('Sent by API'), findsOneWidget);
  });
}
