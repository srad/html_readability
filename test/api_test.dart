import 'dart:async';

import 'package:html/dom.dart';
import 'package:html_readability/html_readability.dart';
import 'package:test/test.dart';

void main() {
  test('convenience API normalizes text and exposes metadata', () {
    const html = '<html lang="fr"><head><meta name="author" content="Ada">'
        '</head><body dir="rtl"><p> A   B </p></body></html>';
    final result = readability(html, fallbackTitle: 'Fallback');
    expect(result.title, 'Fallback');
    expect(result.textContent, 'A B');
    expect(result.length, 3);
    expect(result.byline, 'Ada');
    expect(result.dir, 'rtl');
    expect(result.lang, 'fr');
    expect(result.excerpt, 'A   B');
    final raw = Readability(html).parse()!;
    expect(raw.textContent, ' A   B ');
    expect(raw.length, 7);
  });

  test('no article is distinct from a short article', () {
    for (final html in ['', '<script>x</script>', '<p hidden>hidden</p>']) {
      expect(Readability(html).parse(), isNull);
      final result = readability(html, fallbackTitle: 'Unavailable');
      expect(result.title, 'Unavailable');
      expect(result.htmlContent, isEmpty);
      expect(result.textContent, isEmpty);
    }
    expect(Readability('x').parse()!.textContent, 'x');
    expect(isProbablyReaderable('x'), isFalse);
  });

  test('repeated parses isolate serializer mutations and retain raw text', () {
    const reader = Readability('<p>Before</p>');
    final article = reader.parseWith<Element>(serializer: (root) {
      root.text = 'Mutated';
      return root;
    })!;
    expect(article.content.text, 'Mutated');
    expect(article.textContent, 'Before');
    expect(reader.parse()!.textContent, 'Before');
    expect(Readability('').parseWith<int>(serializer: (_) => fail('no content')), isNull);
  });

  test('document limit includes implicit document elements', () {
    const options = ReadabilityOptions(maxElemsToParse: 3);
    expect(() => Readability('<p>x</p>', options: options).parse(), throwsStateError);
    expect(() => readability('<p>x</p>', options: options), throwsStateError);
    expect(Readability('x', options: options).parse(), isNotNull);
  });

  test('threshold and candidate options control retries and emit debug diagnostics', () {
    final log = <String>[];
    runZoned(() {
      readability('<p>Text</p>', options: const ReadabilityOptions(
          debug: true, nbTopCandidates: 1, charThreshold: 4));
    }, zoneSpecification: ZoneSpecification(print: (_, parent, zone, value) => log.add(value)));
    expect(log, hasLength(1));
    expect(log.single, contains('4 characters'));
  });

  test('JSON-LD graph, multiple authors and opt-out', () {
    const html = '<meta name="author" content="Editor">'
        '<script type="application/ld+json">{bad}</script>'
        '<script type="application/ld+json">{"@context":"https://schema.org",'
        '"@graph":[null,{"@type":"Article","author":[{"name":"A"},'
        'null,{"name":"B"}],"publisher":{"name":"News"},'
        '"datePublished":"2020-05-01"}]}</script><p>News.</p>';
    final result = readability(html);
    expect(result.byline, 'A, B');
    expect(result.siteName, 'News');
    expect(result.publishedTime, '2020-05-01');
    expect(readability(html, options: const ReadabilityOptions(disableJSONLD: true))
        .byline, 'Editor');
  });

  test('class preservation and video allowlist', () {
    const html = '<p class="caption other">Text</p><iframe src="https://video.test/embed"></iframe>';
    final clean = readability(html);
    expect(clean.htmlContent, isNot(contains('iframe')));
    expect(clean.htmlContent, isNot(contains('caption')));
    final kept = readability(html, options: ReadabilityOptions(
        classesToPreserve: const ['caption'], allowedVideoRegex: RegExp(r'//video\.test/')));
    expect(kept.htmlContent, contains('class="caption"'));
    expect(kept.htmlContent, contains('iframe'));
    expect(readability(html, options: const ReadabilityOptions(keepClasses: true))
        .htmlContent, contains('class="caption other"'));
  });

  test('link density modifier can retain a link-heavy container', () {
    final html = '<section><p>' + 'Prose, ' * 120 +
        '</p><div><p><a href="/news">Some linked story with many words.</a></p>'
        '<p>More.</p></div></section>';
    expect(readability(html).textContent, isNot(contains('linked story')));
    expect(readability(html, options: const ReadabilityOptions(linkDensityModifier: 1))
        .textContent, contains('linked story'));
  });

  test('URL resolution respects base, fragments, escapes and relative paths', () {
    const html = '<p><a href="#here">Here</a><a href="%20news:today">Next</a>'
        '<img src="photo.jpg" srcset="a.jpg 1x, b.jpg 2x"></p>';
    final uri = Uri.parse('https://example.org/news/page');
    expect(readability(html).htmlContent, contains('src="photo.jpg"'));
    final local = readability(html, documentUri: uri).htmlContent;
    expect(local, contains('href="#here"'));
    expect(local, contains('https://example.org/news/%20news:today'));
    final based = readability('<base href="/images/">$html', documentUri: uri).htmlContent;
    expect(based, contains('https://example.org/images/#here'));
    expect(based, contains('https://example.org/images/b.jpg 2x'));
  });

  test('quick prediction has its own visibility and score boundaries', () {
    const html = '<p hidden>123456789</p>';
    expect(isProbablyReaderable(html, minScore: 0, minContentLength: 0), isFalse);
    expect(isProbablyReaderable(html, minContentLength: 0, minScore: 3,
        visibilityChecker: (_) => true), isFalse);
    expect(isProbablyReaderable(html, minContentLength: 0, minScore: 2.9,
        visibilityChecker: (_) => true), isTrue);
    expect(isProbablyReaderable('<li><p>12345</p></li>',
        minScore: 0, minContentLength: 0), isFalse);
    expect(isProbablyReaderable('<div>12345<br><br></div>',
        minScore: 0, minContentLength: 0), isTrue);
  });

  test('URL path traversal decodes only complete dot segments', () {
    final html = readability(
      '<p><a href="%2E%2e/news?raw=%2E">Parent</a>'
      '<a href="part%2Ehtml">File</a><a href="http://[bad/">Bad</a></p>',
      documentUri: Uri.parse('https://example.org/a/page'),
    ).htmlContent;
    expect(html, contains('https://example.org/news?raw=%2E'));
    expect(html, contains('https://example.org/a/part%2Ehtml'));
    expect(html, contains('href="http://[bad/"'));
  });

  test('an absolute base with a fragment works without a page URI', () {
    final result = readability('<base href="https://example.org/path/#top">'
        '<p><a href="story">Read</a></p>');
    expect(result.htmlContent, contains('https://example.org/path/story'));
  });

  test('handles nested markup, Unicode and malformed HTML', () {
    final html = '<div>' * 300 + '<p>中文，العربية، 😭' + '</div>' * 300;
    expect(readability(html).textContent, '中文，العربية، 😭');
  });
}
