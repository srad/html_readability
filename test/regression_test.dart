import 'package:html_readability/html_readability.dart';
import 'package:test/test.dart';

void main() {
  test('short article uses the cleaned attempt', () {
    final result = readability('<article><p>Short article.</p></article>'
        '<footer>Copyright information</footer>');
    expect(result.textContent, 'Short article.');
    expect(result.htmlContent, isNot(contains('<footer')));
  });

  test('hidden and modal content cannot resurface during retries', () {
    final result = readability('<div hidden>Hidden</div>'
        '<div style="visibility: hidden">Invisible</div>'
        '<div role="dialog" aria-modal="true">Subscribe</div>'
        '<p>Visible.</p>');
    expect(result.textContent, 'Visible.');
  });

  test('JSON-LD takes precedence over Open Graph', () {
    final result = readability('<meta property="og:title" content="Social">'
        '<script type="application/ld+json">{"@context":"https://schema.org",'
        '"@type":"Article","headline":"Original"}</script><p>Text</p>');
    expect(result.title, 'Original');
  });

  test('double line breaks stop before block elements', () {
    final result = readability('First<br><br>Second<section>Third</section>');
    expect(result.htmlContent, contains('<p>Second</p>'));
  });

  test('metadata entities handle invalid Unicode scalar values', () {
    expect(readability('<meta property="og:title" content="&amp;#xD800;">'
        '<p>Body</p>').title, '\uFFFD');
  });
}
