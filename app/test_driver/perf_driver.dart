import 'dart:convert';
import 'dart:io';

import 'package:flutter_driver/flutter_driver.dart' as driver;
import 'package:integration_test/integration_test_driver.dart';

/// Writes frame-timing summaries for each traced action to ../reports/perf/.
Future<void> main() => integrationDriver(
      responseDataCallback: (data) async {
        if (data == null) return;
        final dir = Directory('../reports/perf')..createSync(recursive: true);
        final out = <String, Object?>{'first_frame_ms': data['first_frame_ms']};
        for (final key in ['tab_navigation', 'ideas_scroll']) {
          final raw = data[key];
          if (raw is! Map<String, dynamic>) continue;
          final timeline = driver.Timeline.fromJson(raw);
          final summary = driver.TimelineSummary.summarize(timeline);
          await summary.writeTimelineToFile(key, destinationDirectory: dir.path, pretty: true, includeSummary: true);
          out[key] = summary.summaryJson;
        }
        File('${dir.path}/summary.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(out));
      },
    );
