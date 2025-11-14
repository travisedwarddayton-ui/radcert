// Basic widget test for RadCert DICOM Viewer

import 'package:flutter_test/flutter_test.dart';

import 'package:radcert_dicom_viewer/main.dart';

void main() {
  testWidgets('RadCert app smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const RadCertApp());

    // Verify that the app title is present
    expect(find.text('RadCert DICOM Viewer'), findsOneWidget);

    // Verify that the upload button is present
    expect(find.text('Select DICOM File'), findsOneWidget);
  });
}
