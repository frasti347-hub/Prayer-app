import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/services/prayer_history_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/supabase_fixture.dart';

void main() {
  late SupabaseClient client;
  late SupabasePrayerHistoryService history;
  final requests = <http.Request>[];
  var switchAccount = false;
  var failRequests = false;
  setUp(() async {
    requests.clear();
    switchAccount = false;
    failRequests = false;
    client = SupabaseClient(
      'https://example.supabase.co',
      'sb_publishable_test',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        if (failRequests) {
          return http.Response(
            '{"message":"unavailable"}',
            503,
            request: request,
          );
        }
        if (switchAccount) await restoreTestSession(client, accountB);
        if (request.method == 'HEAD') {
          return http.Response(
            '',
            200,
            headers: {'content-range': '*/7'},
            request: request,
          );
        }
        if (request.method == 'POST') {
          return http.Response('', 201, request: request);
        }
        if (request.url.queryParameters['select'] == 'id') {
          return http.Response('[{"id":"older"}]', 200, request: request);
        }
        return http.Response(
          '[{"date":"2026-10-18","prayer_name":"Fajr","response_bucket":"bright_green"}]',
          200,
          request: request,
        );
      }),
    );
    history = SupabasePrayerHistoryService(client);
    await restoreTestSession(client);
  });
  tearDown(() => client.dispose());

  test(
    'history queries use the signed-in user and requested date range',
    () async {
      final page = await history.loadPage(
        DateTime(2026, 10, 1),
        DateTime(2026, 10, 18),
      );
      expect(page.records.single.prayer, PrayerName.fajr);
      expect(page.records.single.bucket, ResponseBucket.brightGreen);
      expect(page.hasMore, isTrue);
      for (final request in requests) {
        expect(request.url.queryParameters['user_id'], 'eq.$accountA');
      }
      expect(
        requests.first.url.queryParametersAll['date'],
        containsAll(['gte.2026-10-01', 'lte.2026-10-18']),
      );
      expect(requests.last.url.queryParameters['date'], 'lt.2026-10-01');
    },
  );
  test(
    'missed counts use server totals for each prayer and the current account',
    () async {
      expect((await history.missedCounts()).values, everyElement(7));
      expect(requests, hasLength(5));
      for (final request in requests) {
        expect(request.method, 'HEAD');
        expect(request.url.queryParameters['user_id'], 'eq.$accountA');
        expect(request.url.queryParameters['response_bucket'], 'eq.red');
      }
    },
  );
  test(
    'upserts use a stable conflict target and original UTC confirmation',
    () async {
      final instant = DateTime.utc(2026, 10, 18, 1, 30);
      for (var attempt = 0; attempt < 2; attempt++) {
        await history.upsertOutcome(
          date: DateTime(2026, 10, 18),
          prayer: PrayerName.fajr,
          bucket: ResponseBucket.greenYellow,
          confirmedAt: instant,
        );
      }
      expect(requests, hasLength(2));
      expect(requests.first.body, requests.last.body);
      final body = jsonDecode(requests.last.body) as Map;
      expect(body['user_id'], accountA);
      expect(body['confirmed_at'], instant.toIso8601String());
      expect(
        requests.last.url.queryParameters['on_conflict'],
        'user_id,date,prayer_name',
      );
    },
  );
  test('invalid outcomes are rejected before writing', () async {
    await expectLater(
      history.upsertOutcome(
        date: DateTime(2026, 10, 18),
        prayer: PrayerName.fajr,
        bucket: ResponseBucket.brightGreen,
        confirmedAt: null,
      ),
      throwsArgumentError,
    );
    expect(requests, isEmpty);
  });
  test('an answer without an alarm has no confirmation time', () async {
    await expectLater(
      history.upsertOutcome(
        date: DateTime(2026, 10, 18),
        prayer: PrayerName.fajr,
        bucket: ResponseBucket.selfReported,
        confirmedAt: DateTime.utc(2026, 10, 18, 1),
      ),
      throwsArgumentError,
    );
    expect(requests, isEmpty);
    await history.upsertOutcome(
      date: DateTime(2026, 10, 18),
      prayer: PrayerName.fajr,
      bucket: ResponseBucket.selfReported,
      confirmedAt: null,
    );
    final body = jsonDecode(requests.single.body) as Map;
    expect(body['response_bucket'], 'self_reported');
    expect(body['confirmed_at'], isNull);
    expect(
      requests.single.headers['Prefer'],
      contains('resolution=merge-duplicates'),
    );
  });
  test('an alarm off upload never replaces a saved answer', () async {
    await history.upsertOutcome(
      date: DateTime(2026, 10, 18),
      prayer: PrayerName.fajr,
      bucket: ResponseBucket.alarmOff,
      confirmedAt: null,
    );
    expect(
      requests.single.headers['Prefer'],
      contains('resolution=ignore-duplicates'),
    );
  });
  test('an automatic missed upload never replaces a saved answer', () async {
    // A reinstalled phone marks a passed prayer missed without knowing it was
    // already recorded as prayed.
    await history.upsertOutcome(
      date: DateTime(2026, 10, 18),
      prayer: PrayerName.dhuhr,
      bucket: ResponseBucket.red,
      confirmedAt: null,
    );
    expect(
      requests.single.headers['Prefer'],
      contains('resolution=ignore-duplicates'),
    );
  });
  test('the user answering not prayed replaces the saved outcome', () async {
    await history.upsertOutcome(
      date: DateTime(2026, 10, 18),
      prayer: PrayerName.dhuhr,
      bucket: ResponseBucket.red,
      confirmedAt: null,
      userAnswer: true,
    );
    expect(
      requests.single.headers['Prefer'],
      contains('resolution=merge-duplicates'),
    );
  });
  test('a changed session discards the old account response', () async {
    switchAccount = true;
    await expectLater(
      history.loadPage(DateTime(2026, 10, 1), DateTime(2026, 10, 18)),
      throwsStateError,
    );
  });
  test('missing session prevents both reads and writes', () async {
    await client.auth.signOut();
    requests.clear();
    await expectLater(history.missedCounts(), throwsStateError);
    await expectLater(
      history.upsertOutcome(
        date: DateTime(2026, 10, 18),
        prayer: PrayerName.fajr,
        bucket: ResponseBucket.red,
        confirmedAt: null,
      ),
      throwsStateError,
    );
    expect(requests, isEmpty);
  });
  test(
    'history upload failure returns to the caller without automatic retries',
    () async {
      failRequests = true;
      await expectLater(
        history.upsertOutcome(
          date: DateTime(2026, 10, 18),
          prayer: PrayerName.fajr,
          bucket: ResponseBucket.red,
          confirmedAt: null,
        ),
        throwsA(isA<PostgrestException>()),
      );
      expect(requests, hasLength(1));
    },
  );
}
