import 'dart:convert';
import 'dart:io';

import 'package:html/parser.dart' as html_parser;
import 'package:html_readability/html_readability.dart';
import 'package:test/test.dart';

void main() {
  final fixturesDir = Directory('test/test-pages');
  if (!fixturesDir.existsSync()) {
    print('No test-pages directory found — skipping fixture tests');
    return;
  }

  final testDirs = fixturesDir
      .listSync()
      .whereType<Directory>()
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  group('Mozilla Readability fixtures', () {
    for (final dir in testDirs) {
      final name =
          dir.uri.pathSegments.where((s) => s.isNotEmpty).last;
      final sourceFile = File('${dir.path}/source.html');
      final metadataFile = File('${dir.path}/expected-metadata.json');
      final expectedFile = File('${dir.path}/expected.html');

      if (!sourceFile.existsSync()) continue;

      test(name, () {
        final sourceHtml = sourceFile.readAsStringSync();
        final result = readability(sourceHtml);

        // 1. Must not throw
        expect(result, isNotNull);
        expect(result.textContent, isA<String>());

        // 2. If expected metadata exists, verify title extraction
        if (metadataFile.existsSync()) {
          final metadata = jsonDecode(metadataFile.readAsStringSync())
              as Map<String, dynamic>;
          final expectedTitle = metadata['title'] as String?;
          if (expectedTitle != null && expectedTitle.isNotEmpty) {
            expect(
              result.title,
              isNotEmpty,
              reason: '$name: title should not be empty',
            );
          }
        }

        // 3. If expected output exists, verify we capture the key content
        if (expectedFile.existsSync()) {
          final expectedHtml = expectedFile.readAsStringSync();
          final expectedDoc = html_parser.parse(expectedHtml);
          final expectedText = expectedDoc.body?.text
                  .replaceAll(RegExp(r'\s+'), ' ')
                  .trim() ??
              '';

          if (expectedText.length >= 100) {
            final expectedWords = expectedText
                .split(RegExp(r'\s+'))
                .where((w) => w.length > 5)
                .where((w) => !w.contains(RegExp(r'[<>{};=()]')))
                .take(30)
                .toList();

            final found = expectedWords
                .where((w) => result.textContent.contains(w))
                .length;
            final ratio =
                expectedWords.isEmpty ? 1.0 : found / expectedWords.length;

            expect(
              ratio,
              greaterThanOrEqualTo(0.25),
              reason:
                  '$name: only $found/${expectedWords.length} key words found '
                  '(${(ratio * 100).toStringAsFixed(0)}%). '
                  'Expected at least 25% overlap with Mozilla expected output.',
            );
          }
        }

        // 4. Result should have non-trivial content for readable pages
        if (metadataFile.existsSync()) {
          final metadata = jsonDecode(metadataFile.readAsStringSync())
              as Map<String, dynamic>;
          final readable = metadata['readerable'] as bool? ?? true;
          if (readable) {
            expect(
              result.textContent.trim().length,
              greaterThan(50),
              reason: '$name: readable page produced too little text',
            );
          }
        }
      });
    }
  });
}
