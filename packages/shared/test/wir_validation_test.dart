import 'package:alrif_shared/alrif_shared.dart';
import 'package:test/test.dart';

void main() {
  group('station input helpers', () {
    test('parses western and eastern digit stations', () {
      expect(parseStationInput('0+040'), 40);
      expect(parseStationInput('١+٢٥٠'), 1250);
      expect(parseStationInput(' ٢٥٠٫٥ '), 250.5);
      expect(parseStationInput(''), isNull);
      expect(parseStationInput('abc'), isNull);
    });

    test('formats ranges with km+mmm notation', () {
      expect(formatStationRange(40, 1250), '0+040.00 – 1+250.00');
      final bidi = formatStationRangeBidi(40, 1250);
      expect(bidi.startsWith('\u2068'), true);
      expect(bidi.endsWith('\u2069'), true);
    });
  });

  group('validateStationRange', () {
    test('accepts a valid range inside the road length', () {
      final result = validateStationRange(fromM: 0, toM: 250, roadLengthM: 250);
      expect(result.isValid, true);
      expect(result.issues, isEmpty);
    });

    test('rejects reversed and zero-length ranges', () {
      expect(
        validateStationRange(fromM: 100, toM: 100).issues.single.code,
        'station.range.order',
      );
      expect(
        validateStationRange(fromM: 200, toM: 100).firstError?.code,
        'station.range.order',
      );
    });

    test('rejects negative stations', () {
      final result = validateStationRange(fromM: -5, toM: 10);
      expect(result.isValid, false);
      expect(
        result.issues.map((issue) => issue.code),
        contains('station.range.negative'),
      );
    });

    test('rejects a range beyond the road length', () {
      final result =
          validateStationRange(fromM: 0, toM: 260, roadLengthM: 250);
      expect(result.firstError?.code, 'station.range.roadLength');
      expect(result.firstMessage, contains('طول الطريق'));
    });

    test('validates raw fields and eastern digits', () {
      expect(
        validateStationRangeInputs(
          fromText: '٠+٠٤٠',
          toText: '١+٢٥٠',
        ).isValid,
        true,
      );
      expect(
        validateStationRangeInputs(fromText: '', toText: '1+250')
            .firstError
            ?.code,
        'station.range.fromMissing',
      );
      expect(
        validateStationRangeInputs(fromText: 'x', toText: '1+250')
            .firstError
            ?.code,
        'station.range.fromInvalid',
      );
    });
  });

  group('validateSegmentTiling', () {
    test('accepts a full tiling in any order', () {
      final result = validateSegmentTiling(
        rangeFromM: 0,
        rangeToM: 200,
        segments: [
          (fromM: 100, toM: 200),
          (fromM: 0, toM: 40),
          (fromM: 40, toM: 100),
        ],
      );
      expect(result.isValid, true);
      expect(result.issues, isEmpty);
    });

    test('reports empty segment lists', () {
      final result = validateSegmentTiling(
        rangeFromM: 0,
        rangeToM: 100,
        segments: const [],
      );
      expect(result.firstError?.code, 'segment.tiling.empty');
    });

    test('reports gaps', () {
      final result = validateSegmentTiling(
        rangeFromM: 500,
        rangeToM: 600,
        segments: [(fromM: 500, toM: 540), (fromM: 560, toM: 600)],
      );
      expect(result.isValid, false);
      expect(
        result.issues.map((issue) => issue.code),
        contains('segment.tiling.gap'),
      );
      expect(result.firstMessage, contains('فجوة'));
    });

    test('reports overlaps', () {
      final result = validateSegmentTiling(
        rangeFromM: 700,
        rangeToM: 800,
        segments: [(fromM: 700, toM: 760), (fromM: 740, toM: 800)],
      );
      expect(result.isValid, false);
      expect(
        result.issues.map((issue) => issue.code),
        contains('segment.tiling.overlap'),
      );
      expect(result.firstMessage, contains('تداخل'));
    });

    test('reports out-of-range segments', () {
      final result = validateSegmentTiling(
        rangeFromM: 300,
        rangeToM: 400,
        segments: [(fromM: 300, toM: 350), (fromM: 350, toM: 410)],
      );
      expect(result.isValid, false);
      expect(
        result.issues.map((issue) => issue.code),
        contains('segment.tiling.outOfRange'),
      );
    });

    test('reports incomplete full coverage', () {
      final short = validateSegmentTiling(
        rangeFromM: 0,
        rangeToM: 200,
        segments: [(fromM: 0, toM: 199)],
      );
      expect(short.firstError?.code, 'segment.tiling.coverage');

      final long = validateSegmentTiling(
        rangeFromM: 0,
        rangeToM: 200,
        segments: [(fromM: 0, toM: 201)],
      );
      expect(
        long.issues.map((issue) => issue.code),
        contains('segment.tiling.outOfRange'),
      );
    });

    test('reports zero-length segments', () {
      final result = validateSegmentTiling(
        rangeFromM: 0,
        rangeToM: 100,
        segments: [(fromM: 0, toM: 100), (fromM: 50, toM: 50)],
      );
      expect(
        result.issues.map((issue) => issue.code),
        contains('segment.tiling.zeroLength'),
      );
    });
  });

  group('stationRangesCover', () {
    test('accepts unordered, overlapping coverage', () {
      expect(
        stationRangesCover(
          fromM: 0,
          toM: 100,
          ranges: [(fromM: 40, toM: 100), (fromM: 0, toM: 50)],
        ),
        true,
      );
    });

    test('rejects gaps and empty input', () {
      expect(
        stationRangesCover(
          fromM: 0,
          toM: 100,
          ranges: [(fromM: 0, toM: 40), (fromM: 50, toM: 100)],
        ),
        false,
      );
      expect(
        stationRangesCover(fromM: 0, toM: 100, ranges: const []),
        false,
      );
    });
  });

  group('validateOverlap', () {
    test('accepts a free range and touching endpoints', () {
      final result = validateOverlap(
        fromM: 200,
        toM: 300,
        approved: [(fromM: 0, toM: 100), (fromM: 300, toM: 400)],
      );
      expect(result.isValid, true);
      expect(result.issues, isEmpty);
    });

    test('returns every intersecting approved range', () {
      final result = validateOverlap(
        fromM: 90,
        toM: 260,
        approved: [
          (fromM: 0, toM: 100),
          (fromM: 200, toM: 220),
          (fromM: 300, toM: 400),
        ],
      );
      expect(result.isValid, false);
      expect(result.issues.length, 2);
      expect(
        result.affectedRanges.map((range) => range.fromM).toList(),
        [90, 200],
      );
      expect(result.firstMessage, contains('معتمد'));
    });
  });

  group('validatePrerequisite', () {
    test('passes when previous sequence is approved', () {
      expect(
        validatePrerequisite(
          layerSequenceNo: 2,
          approvedSequences: {1},
        ).isValid,
        true,
      );
    });

    test('fails when previous sequence is missing', () {
      final result = validatePrerequisite(
        layerSequenceNo: 3,
        approvedSequences: {1},
      );
      expect(result.isValid, false);
      expect(result.firstError?.code, 'layer.prerequisite.missing');
      expect(result.firstMessage, contains('رقم 2'));
    });

    test('ignores the first layer and disabled prerequisites', () {
      expect(
        validatePrerequisite(
          layerSequenceNo: 1,
          approvedSequences: const {},
        ).isValid,
        true,
      );
      expect(
        validatePrerequisite(
          layerSequenceNo: 4,
          approvedSequences: const {},
          prerequisiteEnabled: false,
        ).isValid,
        true,
      );
    });

    test('requires the immediate previous sequence', () {
      expect(
        validatePrerequisite(
          layerSequenceNo: 3,
          approvedSequences: {1, 3},
        ).isValid,
        false,
      );
    });
  });
}
