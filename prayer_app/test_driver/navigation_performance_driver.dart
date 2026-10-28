import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  writeResponseOnFailure: true,
  responseDataCallback: (data) => writeResponseData(
    data,
    testOutputFilename:
        Platform.environment['NAVIGATION_REPORT_NAME'] ??
        'navigation_performance',
    destinationDirectory: 'build/navigation-performance',
  ),
);
