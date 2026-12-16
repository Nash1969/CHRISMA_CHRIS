import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

/// Host side of the screenshot run: writes each PNG to ../reports/screenshots/ (D:\CHRISMA_CHRIS\reports\screenshots).
Future<void> main() => integrationDriver(
      onScreenshot: (String name, List<int> bytes, [Map<String, Object?>? args]) async {
        final file = File('../reports/screenshots/$name.png');
        file.parent.createSync(recursive: true);
        file.writeAsBytesSync(bytes);
        return true;
      },
    );
