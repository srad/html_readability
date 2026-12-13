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

  test('every retry starts from the prepared document', () {
    const html = '<div class="comment">Unlikely, but restored on retry.</div>'
        '<div>First<br><br>Second <b>bold</b> text, with a comma.</div>'
        '<svg><title>Chart</title></svg><table><tr><td>Cell, one</td></tr></table>';
    final reader = Readability(html,
        options: const ReadabilityOptions(charThreshold: 100000));
    final first = reader.parse()!;
    final second = reader.parse()!;
    expect(first.textContent, contains('Unlikely, but restored on retry.'));
    expect(first.textContent, contains('Second bold text, with a comma.'));
    expect(second.content, first.content);
    expect(second.textContent, first.textContent);
  });

  test('deeply nested wrappers keep their text', () {
    final html = '${'<div>\n' * 600}<p>Deep text.</p>${'\n</div>' * 600}';
    expect(readability(html).textContent, 'Deep text.');
  });

  test('convenience text collapses spaces, tabs and blank lines only', () {
    final result = readability('<pre>a \t b  c\n\n\n\nd  e</pre>');
    expect(result.textContent, 'a b c\n\nd  e');
  });

  test('an SVG title is not the page title', () {
    final result = readability('<svg><title>Icon</title></svg><p>Text</p>',
        fallbackTitle: 'Fallback');
    expect(result.title, 'Fallback');
  });

  test('table spans are read like parseInt', () {
    final row = '<tr><td colspan="5px"><a href="/a">Link</a></td></tr>';
    final result = readability('<article><p>${'Prose, ' * 80}</p>'
        '<table>$row$row</table></article>');
    expect(result.htmlContent, contains('href="/a"'));
  });

  test('metadata entities handle invalid Unicode scalar values', () {
    expect(readability('<meta property="og:title" content="&amp;#xD800;">'
        '<p>Body</p>').title, '\uFFFD');
  });
}
