/// Dart-only test runner for packages/shared.
///
/// pub.dev unreachable on this host, so `package:test` cannot be fetched.
/// This runner executes the same assertions as test/*.dart using plain Dart
/// and reports a real RESULT line. It imports the library sources directly
/// via relative file imports (no package resolution required).
import '../lib/src/station.dart';
import '../lib/src/arabic.dart';
import '../lib/src/outbox.dart';
import '../lib/src/wir_lifecycle.dart';
import 'dart:io';

int passed = 0;
int failed = 0;

void test(String name, void Function() fn) {
  try {
    fn();
    passed++;
    print('PASS $name');
  } catch (e, st) {
    failed++;
    print('FAIL $name\n$e\n$st');
  }
}

void expect(dynamic actual, dynamic expected, [String? message]) {
  bool ok;
  if (expected is _Matcher) {
    ok = expected.matches(actual);
  } else if (expected is List && actual is List) {
    ok = _listsEqual(actual as List, expected as List);
  } else {
    ok = identical(actual, expected) ||
        (actual != null && actual == expected) ||
        (expected != null && expected == actual);
  }
  if (!ok) {
    throw AssertionError(
        'expected: $expected\nactual:   $actual${message == null ? '' : '\n$message'}');
  }
}

bool _listsEqual(List a, List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

void expectBool(bool actual, [String? message]) {
  if (!actual) {
    throw AssertionError(
        'expected true, got false${message == null ? '' : '\n$message'}');
  }
}

void expectThrows(Type expectedType, void Function() fn, [String? message]) {
  try {
    fn();
    throw AssertionError(
        'expected $expectedType but no exception was thrown${message == null ? '' : '\n$message'}');
  } catch (e) {
    if (e.runtimeType != expectedType) {
      throw AssertionError(
          'expected $expectedType, got ${e.runtimeType}: $e${message == null ? '' : '\n$message'}');
    }
  }
}

void expectArgumentError(void Function() fn, [String? message]) {
  expectThrows(ArgumentError, fn, message);
}

void main() {
  group('parseStation', () {
    test('parses km+metre notation', () {
      expect(parseStation('1+250'), 1250);
      expect(parseStation('0+075.5'), 75.5);
      expect(parseStation('12+000'), 12000);
    });

    test('accepts Arabic-Indic digits and Arabic decimal separator', () {
      expect(parseStation('١+٢٥٠'), 1250);
      expect(parseStation('٠+٧٥٫٥'), 75.5);
    });

    test('parses plain metres and grouped metres', () {
      expect(parseStation('1250'), 1250);
      expect(parseStation('1,250'), 1250);
    });

    test('rejects invalid input', () {
      expectThrows(StationFormatException, () => parseStation(''));
      expectThrows(StationFormatException, () => parseStation('abc'));
      expectThrows(StationFormatException, () => parseStation('-1+000'));
      expect(tryParseStation('x'), isNull);
    });
  });

  group('formatStation', () {
    test('pads metres to three digits', () {
      expect(formatStation(1250), '1+250.00');
      expect(formatStation(75.5), '0+075.50');
      expect(formatStation(0), '0+000.00');
    });

    test('honours decimals including zero', () {
      expect(formatStation(1250.456, decimals: 1), '1+250.5');
      expect(formatStation(1250.456, decimals: 0), '1+250');
      expect(formatStation(1250.456, decimals: 3), '1+250.456');
    });

    test('carries rounded metres into the next kilometre', () {
      expect(formatStation(999.999), '1+000.00');
    });

    test('handles negative stations and optional km padding', () {
      expect(formatStation(-1250), '-1+250.00');
      expect(formatStation(1250, padKm: true), '01+250.00');
    });

    test('round-trips through parseStation', () {
      for (final metres in <double>[0, 1, 999.99, 1000, 1250.25, 123456.78]) {
        expect(parseStation(formatStation(metres)), closeTo(metres, 0.005));
      }
    });

    test('wraps bidi-sensitive output in an isolate', () {
      final formatted = formatStationBidi(1250);
      expect(formatted.startsWith('\u2068'), true);
      expect(formatted.endsWith('\u2069'), true);
      expect(formatted.contains('1+250.00'), true);
    });
  });

  group('roundHalfUp', () {
    test('rounds half away from zero', () {
      expect(roundHalfUp(2.345, 2), 2.35);
      expect(roundHalfUp(-2.345, 2), -2.35);
      expect(roundHalfUp(95.645, 2), 95.65);
      expect(roundHalfUp(1.5, 0), 2);
    });
  });

  group('station ranges', () {
    test('inclusive membership', () {
      expect(stationInRange(100, 100, 200), true);
      expect(stationInRange(200, 100, 200), true);
      expect(stationInRange(200.01, 100, 200), false);
    });

    test('validates an exact tiling in any order', () {
      const segments = [
        StationSegment(100, 200, code: 'C'),
        StationSegment(0, 40, code: 'A'),
        StationSegment(40, 100, code: 'A'),
      ];
      expect(validateTiling(0, 200, segments), isNull);
    });

    test('reports gaps and overlaps', () {
      expect(
        validateTiling(0, 200, const [
          StationSegment(0, 40, code: 'A'),
          StationSegment(50, 200, code: 'A'),
        ]),
        contains('Gap'),
      );
      expect(
        validateTiling(0, 200, const [
          StationSegment(0, 60, code: 'A'),
          StationSegment(40, 200, code: 'A'),
        ]),
        contains('Overlap'),
      );
      expect(validateTiling(0, 200, const [StationSegment(0, 199)]),
          contains('Gap'));
    });

    test('splits an approved range and sorts it', () {
      final split = splitRangeByCodes(0, 100, [
        (from: 40, to: 100, code: 'C'),
        (from: 0, to: 40, code: 'A'),
      ]);
      expect(split.map((s) => s.code).toList(), ['A', 'C']);
      expect(split.first.length, 40);
    });
  });

  group('digits', () {
    test('converts Arabic-Indic and Persian digits to western', () {
      expect(toWesternDigits('١٢٣٤٥٦٧٨٩٠'), '1234567890');
      expect(toWesternDigits('۱۲۳۴۵۶۷۸۹۰'), '1234567890');
      expect(toWesternDigits('س ١٢'), 'س 12');
    });

    test('converts western digits to Arabic-Indic', () {
      expect(toArabicIndicDigits('2026-12-04'), '٢٠٢٦-١٢-٠٤');
      expect(toArabicIndicDigits('abc'), 'abc');
    });
  });

  group('normalizeArabic', () {
    test('strips tashkeel and tatweel', () {
      expect(normalizeArabic('مُحَمَّـــد'), 'محمد');
    });

    test('unifies alef, ya and ta marbuta', () {
      expect(normalizeArabic('الإستشاريّة'), 'الاستشاريه');
      expect(normalizeArabic('مصطفى'), 'مصطفي');
    });

    test('normalizes digits, whitespace and Latin case', () {
      expect(normalizeArabic('  SR  ١٢٣  '), 'sr 123');
    });

    test('keeps ta marbuta when requested', () {
      expect(normalizeArabic('دائرة', unifyTaMarbuta: false), 'دائرة');
    });
  });

  group('display helpers', () {
    test('detects Arabic letters', () {
      expect(containsArabic('الريف'), true);
      expect(containsArabic('Al-Rif 123'), false);
      expect(containsArabic('شركة NILE'), true);
    });

    test('isolates bidi content and removes nested isolates', () {
      final wrapped = bidiIsolate('1+250 / الاتجاه');
      expect(wrapped.startsWith('\u2068'), true);
      expect(wrapped.endsWith('\u2069'), true);
      expect(bidiIsolate(wrapped).split('\u2068').length, 2);
    });

    test('formatNumber groups thousands', () {
      expect(formatNumber(1234567.5), '1,234,567.50');
      expect(formatNumber(-42, decimals: 0), '-42');
      expect(formatNumber(999), '999.00');
    });

    test('arabicCount selects the right plural form', () {
      expect(
          arabicCount(0, 'زيارة', 'زيارتان', 'زيارات', 'زيارة'), 'لا زيارات');
      expect(arabicCount(1, 'زيارة', 'زيارتان', 'زيارات', 'زيارة'), 'زيارة');
      expect(arabicCount(2, 'زيارة', 'زيارتان', 'زيارات', 'زيارة'), 'زيارتان');
      expect(arabicCount(5, 'زيارة', 'زيارتان', 'زيارات', 'زيارة'), '5 زيارات');
      expect(
          arabicCount(11, 'زيارة', 'زيارتان', 'زيارات', 'زيارة'), '11 زيارة');
    });
  });

  group('idempotency key', () {
    test('is stable across retries', () {
      final first = buildIdempotencyKey('device-1', 'local-1');
      final second = buildIdempotencyKey('device-1', 'local-1');
      expect(first, second);
    });

    test('is URL-safe and device-scoped', () {
      final key = buildIdempotencyKey('dev 1/ع', 'local/1');
      expect(key, 'dev-1-_local-1');
      expect(buildIdempotencyKey('other', 'local/1'), isNot(key));
    });

    test('rejects empty parts', () {
      expectArgumentError(() => buildIdempotencyKey('', 'x'));
      expectArgumentError(() => buildIdempotencyKey('d', '  '));
    });
  });

  group('backoff', () {
    const policy = OutboxPolicy();

    test('doubles from two seconds with no jitter', () {
      expect(policy.delayFor(0, jitterFraction: 0), const Duration(seconds: 2));
      expect(policy.delayFor(1, jitterFraction: 0), const Duration(seconds: 4));
      expect(policy.delayFor(2, jitterFraction: 0), const Duration(seconds: 8));
      expect(
          policy.delayFor(3, jitterFraction: 0), const Duration(seconds: 16));
    });

    test('caps at fifteen minutes', () {
      expect(
          policy.delayFor(30, jitterFraction: 0), const Duration(minutes: 15));
    });

    test('applies a bounded jitter band', () {
      expect(policy.delayFor(0, jitterFraction: 0.5),
          const Duration(milliseconds: 2200));
      expect(policy.delayFor(0, jitterFraction: -0.5),
          const Duration(milliseconds: 1800));
    });
  });

  group('failure handling', () {
    const policy = OutboxPolicy(maxAttempts: 2);
    final now = DateTime.utc(2026, 12, 4, 12);

    test('retries with a future attempt time', () {
      final updated = policy.onFailure(entry(), 'offline',
          conflict: false, now: now, jitterFraction: 0);
      expect(updated.attempts, 1);
      expect(updated.status, OutboxStatus.pending);
      expect(updated.nextAttemptAt, now.add(const Duration(seconds: 2)));
    });

    test('stops after max attempts and needs attention', () {
      final updated = policy.onFailure(entry(attempts: 1), 'offline',
          conflict: false, now: now, jitterFraction: 0);
      expect(updated.attempts, 2);
      expect(updated.status, OutboxStatus.needsAttention);
    });

    test('conflicts always need attention, never silent overwrite', () {
      final updated = policy.onFailure(entry(), 'version mismatch',
          conflict: true, now: now);
      expect(updated.status, OutboxStatus.needsAttention);
      expect(updated.nextAttemptAt, now);
    });
  });

  group('server-authoritative responses', () {
    test('classifies success, retryable and conflict responses', () {
      expect(classifySyncResponse(const SyncResponse(statusCode: 201)),
          SyncDecision.synced);
      expect(classifySyncResponse(const SyncResponse(statusCode: 503)),
          SyncDecision.retry);
      expect(classifySyncResponse(const SyncResponse(statusCode: 429)),
          SyncDecision.retry);
      expect(classifySyncResponse(const SyncResponse(statusCode: 400)),
          SyncDecision.attention);
      expect(
          classifySyncResponse(
              const SyncResponse(statusCode: 200, conflict: true)),
          SyncDecision.attention);
    });

    test('decision requires the expected server version', () {
      expect(canApplyDecision(baseVersion: 3, serverVersion: 3), true);
      expect(canApplyDecision(baseVersion: 3, serverVersion: 4), false);
    });
  });

  group('WIR lifecycle outbox builders', () {
    final now = DateTime.utc(2026, 12, 5, 9);

    test('create entry wraps the draft payload with a stable key', () {
      final entry = buildWirCreateEntry(
        localId: 'local-create',
        deviceId: 'device-1',
        wir: <String, dynamic>{
          'project_id': 'p1',
          'road_id': 'r1',
          'layer_id': 'l1',
          'from_station_m': 500,
          'to_station_m': 560,
        },
        now: now,
      );
      expect(entry.operation, 'create_wir');
      expect(entry.entity, 'wirs');
      expect(entry.idempotencyKey, 'device-1_local-create');
      expect(entry.baseVersion, isNull);
      expect(entry.createdAt, now);
      final wir = entry.payload['wir'] as Map;
      expect(wir['project_id'], 'p1');
      expect(wir['from_station_m'], 500);
    });

    test('create rejects missing project id, client status and unknown fields',
        () {
      expectArgumentError(() => buildWirCreateEntry(
            localId: 'l1',
            deviceId: 'd1',
            wir: <String, dynamic>{},
          ));
      expectArgumentError(() => buildWirCreateEntry(
            localId: 'l1',
            deviceId: 'd1',
            wir: <String, dynamic>{
              'project_id': 'p1',
              'status': 'SUBMITTED',
            },
          ));
      expectArgumentError(() => buildWirCreateEntry(
            localId: 'l1',
            deviceId: 'd1',
            wir: <String, dynamic>{'project_id': 'p1', 'bogus': 1},
          ));
      expectArgumentError(() => buildWirCreateEntry(
            localId: 'l1',
            deviceId: 'd1',
            wir: <String, dynamic>{'project_id': 'p1', 'id': '  '},
          ));
    });

    test('submit entry carries the base version and final field edits', () {
      final entry = buildWirSubmitEntry(
        localId: 'local-submit',
        deviceId: 'device-1',
        wirId: 'w1',
        baseVersion: 3,
        fields: <String, dynamic>{'qc_name': 'م. أحمد'},
        now: now,
      );
      expect(entry.operation, 'submit_wir');
      expect(entry.entity, 'wirs');
      expect(entry.baseVersion, 3);
      expect(entry.payload['wir_id'], 'w1');
      expect(entry.payload['expected_version'], 3);
      final fields = entry.payload['fields'] as Map;
      expect(fields['qc_name'], 'م. أحمد');
    });

    test('submit rejects empty ids, non-positive versions and bad fields', () {
      expectArgumentError(() => buildWirSubmitEntry(
            localId: 'l1',
            deviceId: 'd1',
            wirId: '',
            baseVersion: 1,
          ));
      expectArgumentError(() => buildWirSubmitEntry(
            localId: 'l1',
            deviceId: 'd1',
            wirId: 'w1',
            baseVersion: 0,
          ));
      expectArgumentError(() => buildWirSubmitEntry(
            localId: 'l1',
            deviceId: 'd1',
            wirId: 'w1',
            baseVersion: 1,
            fields: <String, dynamic>{'status': 'APPROVED'},
          ));
    });

    test('decide entry keeps every segment and its reason', () {
      final entry = buildWirDecideEntry(
        localId: 'local-decide',
        deviceId: 'device-1',
        wirId: 'w1',
        baseVersion: 4,
        segments: <Map<String, dynamic>>[
          <String, dynamic>{'from_m': 0, 'to_m': 40, 'outcome_code': 'A'},
          <String, dynamic>{
            'from_m': 40,
            'to_m': 100,
            'outcome_code': 'C',
            'reason': 'المنسوب أقل من التصميم',
          },
        ],
        fields: <String, dynamic>{'consultant_comments': 'اعتماد جزئي'},
        now: now,
      );
      expect(entry.operation, 'decide_wir');
      expect(entry.baseVersion, 4);
      expect(entry.payload['expected_version'], 4);
      final segments = entry.payload['segments'] as List;
      expect(segments.length, 2);
      expect((segments[1] as Map)['outcome_code'], 'C');
      expect((segments[1] as Map)['reason'], 'المنسوب أقل من التصميم');
      final fields = entry.payload['fields'] as Map;
      expect(fields['consultant_comments'], 'اعتماد جزئي');
    });

    test('decide rejects empty/gapped/malformed segments and bad fields', () {
      expectArgumentError(() => buildWirDecideEntry(
            localId: 'l1',
            deviceId: 'd1',
            wirId: 'w1',
            baseVersion: 1,
            segments: <Map<String, dynamic>>[],
          ));
      expectArgumentError(() => buildWirDecideEntry(
            localId: 'l1',
            deviceId: 'd1',
            wirId: 'w1',
            baseVersion: 1,
            segments: <Map<String, dynamic>>[
              <String, dynamic>{'from_m': 40, 'to_m': 40, 'outcome_code': 'A'},
            ],
          ));
      expectArgumentError(() => buildWirDecideEntry(
            localId: 'l1',
            deviceId: 'd1',
            wirId: 'w1',
            baseVersion: 1,
            segments: <Map<String, dynamic>>[
              <String, dynamic>{'from_m': 0, 'to_m': 40, 'outcome_code': 'D'},
            ],
          ));
      expectArgumentError(() => buildWirDecideEntry(
            localId: 'l1',
            deviceId: 'd1',
            wirId: 'w1',
            baseVersion: 1,
            segments: <Map<String, dynamic>>[
              <String, dynamic>{
                'from_m': 0,
                'to_m': 40,
                'outcome_code': 'A',
                'decided_by': 'b0000000-0000-0000-0000-000000000002',
              },
            ],
          ));
      expectArgumentError(() => buildWirDecideEntry(
            localId: 'l1',
            deviceId: 'd1',
            wirId: 'w1',
            baseVersion: 1,
            segments: <Map<String, dynamic>>[
              <String, dynamic>{'from_m': 0, 'to_m': 40, 'outcome_code': 'A'},
            ],
            fields: <String, dynamic>{'width_m': 7},
          ));
    });
  });

  print('----------------------------------------');
  print('RESULT: $passed passed, $failed failed');
  if (failed > 0) {
    exit(1);
  }
}

OutboxEntry entry({int attempts = 0}) => OutboxEntry(
      localId: 'local-1',
      idempotencyKey: buildIdempotencyKey('dev 1', 'local/1'),
      operation: 'submitWir',
      entity: 'wirs',
      payload: const {'id': 'w1'},
      createdAt: DateTime.utc(2026, 12, 4),
      nextAttemptAt: DateTime.utc(2026, 12, 4),
      attempts: attempts,
      baseVersion: 3,
    );

// Small matchers to keep the test DSL close to the original package:test.
class _Matcher {
  final bool Function(dynamic) matches;
  final String description;
  _Matcher(this.matches, this.description);
  bool operator ==(dynamic actual) => matches(actual);
  int get hashCode => description.hashCode;
}

dynamic get isNull => _Matcher((v) => v == null, 'isNull');
dynamic isNot(dynamic other) => _Matcher((v) => v != other, 'isNot($other)');
dynamic contains(String substring) => _Matcher(
    (v) => v is String && v.contains(substring), 'contains($substring)');
dynamic closeTo(num value, num delta) => _Matcher(
    (v) => v is num && (v - value).abs() <= delta, 'closeTo($value, $delta)');

void group(String name, void Function() body) {
  print('== $name ==');
  body();
}
