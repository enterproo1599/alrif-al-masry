import 'package:alrif_shared/alrif_shared.dart';
import 'package:test/test.dart';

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
      expect(() => parseStation(''), throwsA(isA<StationFormatException>()));
      expect(() => parseStation('abc'), throwsA(isA<StationFormatException>()));
      expect(() => parseStation('-1+000'), throwsA(isA<StationFormatException>()));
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
      expect(formatted.startsWith('\u2068'), isTrue);
      expect(formatted.endsWith('\u2069'), isTrue);
      expect(formatted.contains('1+250.00'), isTrue);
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
      expect(stationInRange(100, 100, 200), isTrue);
      expect(stationInRange(200, 100, 200), isTrue);
      expect(stationInRange(200.01, 100, 200), isFalse);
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
      expect(validateTiling(0, 200, const [StationSegment(0, 199)]), contains('Gap'));
    });

    test('splits an approved range and sorts it', () {
      final split = splitRangeByCodes(0, 100, [
        (from: 40, to: 100, code: 'C'),
        (from: 0, to: 40, code: 'A'),
      ]);
      expect(split.map((s) => s.code), ['A', 'C']);
      expect(split.first.length, 40);
    });
  });
}
