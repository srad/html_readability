import 'dart:convert';
import 'dart:io';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:html_readability/html_readability.dart';
import 'package:test/test.dart';

// Mozilla ab4027a, test-readability.js and test-isProbablyReaderable.js.
// Their expected HTML is pretty-printed. Compare parsed nodes, ignoring only
// formatting whitespace and attribute order, with verbatim preformatted text.
final _space = RegExp(r'\s+');

String _read(Directory dir, {required String file}) =>
    File.fromUri(dir.uri.resolve(file)).readAsStringSync()
        .replaceAll('\r\n', '\n').trim();

Iterable<Object> _tree(Node node, {bool verbatim = false}) sync* {
  if (node is Text) {
    final text = verbatim ? node.text : node.text.replaceAll(_space, ' ').trim();
    if (text.isNotEmpty) yield text;
  } else if (node is Element) {
    yield [node.localName, node.namespaceUri, {
      for (final attr in node.attributes.entries) attr.key.toString(): attr.value,
    }];
    for (final child in node.nodes) {
      yield* _tree(child, verbatim: verbatim || node.localName == 'pre');
    }
    yield ['/end', node.localName];
  }
}

void _compare(Element actual, {required Element expected}) {
  final left = _tree(actual).iterator;
  final right = _tree(expected).iterator;
  var index = 0;
  while (left.moveNext()) {
    if (!right.moveNext()) fail('Unexpected node $index: ' + left.current.toString());
    expect(left.current, equals(right.current), reason: 'DOM node $index');
    index++;
  }
  if (right.moveNext()) fail('Missing node $index: ' + right.current.toString());
}

void main() {
  final pages = Directory('test/test-pages').listSync().whereType<Directory>().toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  test('pinned Mozilla corpus is complete', () => expect(pages, hasLength(130)));

  for (final dir in pages) {
    final name = dir.uri.pathSegments.reversed.skip(1).first;
    test('Mozilla $name', () {
      final html = _read(dir, file: 'source.html');
      final meta = jsonDecode(_read(dir, file: 'expected-metadata.json')) as Map;
      final expected = html_parser.parse(_read(dir, file: 'expected.html')).body!;

      // A negative prediction is not a failed extraction.
      expect(isProbablyReaderable(html), meta['readerable']);
      final result = Readability(
        html,
        documentUri: Uri.parse('http://fakehost/test/page.html'),
        options: const ReadabilityOptions(classesToPreserve: ['caption']),
      ).parse();
      expect(result, isNotNull);
      expect(result!.title, meta['title']);
      expect(result.byline, meta['byline']);
      expect(result.dir, meta['dir']);
      expect(result.lang, meta['lang']);
      expect(result.siteName, meta['siteName']);
      expect(result.publishedTime, meta['publishedTime']);
      expect(result.excerpt, meta['excerpt']);
      expect(result.length, result.textContent.length);
      final actual = html_parser.parse(result.content).body!;
      expect(result.textContent, actual.text);
      _compare(actual, expected: expected);
    });
  }
}
