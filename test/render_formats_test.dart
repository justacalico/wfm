import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wfm/api.dart';
import 'package:wfm/l10n/app_localizations_en.dart';
import 'package:wfm/render_formats.dart';
import 'helpers.dart';

RenderFormat format(Map<String, dynamic> json) {
  return RenderFormat.fromJson({
    'id': 'x',
    'label': 'Format',
    'extension': 'x',
    ...json,
  });
}

Future<void> openDialog(WidgetTester t, RenderFormatsDialog dialog) async {
  await t.pumpWidget(testApp(Scaffold(
    body: Builder(
      builder: (context) => TextButton(
        onPressed: () => showDialog(
          context: context,
          builder: (_) => dialog,
        ),
        child: const Text('open'),
      ),
    ),
  )));
  await settle(t);
  await t.tap(find.text('open'));
  await settle(t);
}

void main() {
  test('format kinds and availability count', () {
    final l10n = AppLocalizationsEn();
    expect(
      renderFormatKind(l10n, format({'video': true, 'audio': true})),
      'Video and audio',
    );
    expect(renderFormatKind(l10n, format({'video': true})), 'Video');
    expect(renderFormatKind(l10n, format({'audio': true})), 'Audio');
    expect(
      renderFormatKind(l10n, format({'imageSequence': true, 'video': true})),
      'Image sequence',
    );
    expect(
      availableRenderFormats([
        format({'available': true}),
        format({'available': false}),
      ]),
      1,
    );
  });

  testWidgets('dialog lists available and unavailable formats', (t) async {
    await openDialog(
      t,
      RenderFormatsDialog(
        title: 'Node formats',
        formats: [
          format({
            'id': 'h264',
            'label': 'H.264',
            'extension': 'mp4',
            'video': true,
            'audio': true,
            'available': true,
          }),
          format({
            'id': 'hevc',
            'label': 'H.265 (HEVC)',
            'extension': 'mp4',
            'video': true,
            'audio': true,
          }),
        ],
      ),
    );
    expect(find.text('Node formats'), findsOneWidget);
    expect(find.text('1 of 2 export formats available'), findsOneWidget);
    expect(find.text('Available'), findsOneWidget);
    expect(find.text('Unavailable'), findsOneWidget);
    expect(find.text('H.264'), findsOneWidget);
    expect(find.text('H.265 (HEVC)'), findsOneWidget);
    expect(find.text('mp4 · Video and audio'), findsNWidgets(2));
    await t.tap(find.text('Close'));
    await settle(t);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('dialog shows probe errors', (t) async {
    await openDialog(
      t,
      const RenderFormatsDialog(
        title: 'Node formats',
        formats: [],
        error: 'filmcraft-cli missing',
      ),
    );
    expect(
      find.text('Could not probe export formats: filmcraft-cli missing'),
      findsOneWidget,
    );
  });

  testWidgets('dialog explains missing reports', (t) async {
    await openDialog(
      t,
      const RenderFormatsDialog(title: 'Node formats', formats: []),
    );
    expect(
      find.text('No export format report is available yet.'),
      findsOneWidget,
    );
  });
}
