import 'dart:math';

import 'package:html_readability/html_readability.dart';
import 'package:html_readability/src/scan.dart';
import 'package:test/test.dart';

// The Mozilla patterns the linear scans replace.
final _imageFile = RegExp(r'^\s*\S+\.(jpg|jpeg|png|webp)\S*\s*$');
final _srcset = RegExp(r'(\S+)(\s+[\d.]+[xw])?(\s*(?:,|$))');
final _property = RegExp(
  r'\s*(article|dc|dcterm|og|twitter)\s*:\s*(author|creator|description|published_time|title|site_name)\s*',
  caseSensitive: false,
);

String _random(Random random, {required List<String> alphabet}) => [
      for (var i = random.nextInt(14); i > 0; i--)
        alphabet[random.nextInt(alphabet.length)],
    ].join();

String? _key(RegExpMatch? match) =>
    match?[0]!.toLowerCase().replaceAll(RegExp(r'\s+'), '');

void main() {
  test('scans match the original patterns', () {
    final random = Random(1);
    const srcsetChars = ['a', '.', ',', ' ', '\t', ' ', '\u0085', '1', '2', 'x', 'w'];
    const imageChars = ['a', '.', 'jpg', 'jpeg', 'png', 'webp', 'j', ' ', ' ', '\u0085', '?'];
    const propertyChars = ['og', 'dc', 'dcterm', ':', ' ', '\t', 'title', 'TITLE', 'x', 'article'];
    for (var i = 0; i < 200000; i++) {
      final srcset = _random(random, alphabet: srcsetChars);
      expect(mapSrcset(srcset, url: (u) => '<$u>'),
          srcset.replaceAllMapped(_srcset, (m) => '<${m[1]}>${m[2] ?? ''}${m[3]}'),
          reason: srcset);
      final image = _random(random, alphabet: imageChars);
      expect(isImageFile(image), _imageFile.hasMatch(image), reason: image);
      final property = _random(random, alphabet: propertyChars);
      expect(_key(metaProperty.firstMatch(property)), _key(_property.firstMatch(property)),
          reason: property);
    }
  });

  test('long crafted attributes are processed in linear time', () {
    final uri = Uri.parse('https://example.org/');
    final prose = '<p>${'Prose, ' * 80}';
    final srcset = readability('$prose<img src="x.jpg" srcset="${'a' * 200000} b"></p>',
        documentUri: uri);
    expect(srcset.htmlContent, contains('srcset'));
    readability('$prose<img data-x="${'a.jpg' * 40000} b"></p>');
    readability('<meta property="${' ' * 200000}x" content="c">$prose</p>');
  }, timeout: const Timeout(Duration(seconds: 30)));
}
