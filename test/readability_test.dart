import 'package:html_readability/html_readability.dart';
import 'package:test/test.dart';

void main() {
  group('readability', () {
    test('extracts article content from a typical page', () {
      final html = '''
      <html>
      <head><title>Test Article - My Blog</title></head>
      <body>
        <nav><a href="/">Home</a> <a href="/about">About</a></nav>
        <div class="sidebar">
          <h3>Popular Posts</h3>
          <ul><li><a href="/1">Post 1</a></li><li><a href="/2">Post 2</a></li></ul>
        </div>
        <article class="post-content">
          <p>This is the first paragraph of a real article. It contains enough text
          to be considered a valid content block by the readability algorithm, which
          requires at least twenty-five characters of content per block.</p>
          <p>The second paragraph continues the main article content. Good articles
          have multiple paragraphs with meaningful text, commas, and proper sentence
          structure that the scoring algorithm recognizes.</p>
          <p>A third paragraph adds even more weight to this content section. The
          readability algorithm scores blocks based on their text length, punctuation,
          and the semantic meaning of their container elements.</p>
          <p>Finally, a fourth paragraph to ensure this content area has enough weight
          to be selected as the top candidate over any sidebar or navigation elements
          that might also contain text on the page.</p>
        </article>
        <footer>Copyright 2025</footer>
      </body>
      </html>
      ''';

      final result = readability(html);
      // Mozilla retains the full title when removing the suffix leaves few words.
      expect(result.title, equals('Test Article - My Blog'));
      expect(result.textContent, contains('first paragraph'));
      expect(result.textContent, contains('second paragraph'));
      expect(result.textContent, isNot(contains('Popular Posts')));
      expect(result.textContent, isNot(contains('<')));
    });

    test('strips script, style, and nav elements', () {
      final html = '''
      <html>
      <head>
        <title>Clean Page</title>
        <style>.red { color: red; }</style>
      </head>
      <body>
        <script>alert("hi")</script>
        <nav><a href="/">Home</a></nav>
        <div class="content">
          <p>This is a clean paragraph with no junk around it, containing enough
          text to meet the minimum threshold for content scoring purposes.</p>
          <p>Another paragraph with real content that helps the algorithm identify
          this as the main article body, with commas, periods, and length.</p>
          <p>Yet another paragraph to make this section clearly the dominant
          content block on the page for readability extraction.</p>
        </div>
      </body>
      </html>
      ''';

      final result = readability(html);
      expect(result.textContent, isNot(contains('alert')));
      expect(result.textContent, isNot(contains('.red')));
      expect(result.textContent, contains('clean paragraph'));
    });

    test('removes unlikely candidates by class/id', () {
      final html = '''
      <html>
      <head><title>Article</title></head>
      <body>
        <div id="sidebar">Sidebar content that should not appear</div>
        <div class="social-share">Share this on twitter</div>
        <div class="advertisement">Buy our product now</div>
        <div class="article-body">
          <p>Real article content lives here in the main body of the page. This is
          the kind of text a human would actually want to read when visiting this
          website, and it has commas, proper grammar, and substance.</p>
          <p>More real content for the article continues in this second paragraph.
          The readability algorithm needs enough text to score this block highly
          relative to the noise around it on the page.</p>
          <p>A third paragraph of main article content with enough length and
          punctuation to be clearly identifiable as the primary content block.</p>
        </div>
        <div class="comments">User comments section below</div>
      </body>
      </html>
      ''';

      final result = readability(html);
      expect(result.textContent, contains('Real article content'));
      expect(result.textContent, isNot(contains('Sidebar content')));
      expect(result.textContent, isNot(contains('Buy our product')));
    });

    test('uses og:title when available', () {
      final html = '''
      <html>
      <head>
        <title>Page Title - Site Name</title>
        <meta property="og:title" content="Better Title" />
      </head>
      <body>
        <p>Content here is long enough to be extracted by the algorithm, with
        multiple commas, good sentence structure, and enough words.</p>
      </body>
      </html>
      ''';

      final result = readability(html);
      expect(result.title, equals('Better Title'));
    });

    test('falls back to body text when no article found', () {
      final html = '<html><body>Simple text</body></html>';
      final result = readability(html);
      expect(result.textContent, contains('Simple text'));
    });

    test('removes empty elements after cleaning', () {
      final html = '''
      <html>
      <head><title>Test</title></head>
      <body>
        <article>
          <div></div>
          <p>Real content that should survive the cleaning process because it
          has enough meaningful text, punctuation, and length.</p>
          <div><span></span></div>
          <p>More valid content in a second paragraph for proper scoring.</p>
          <p>Third paragraph to ensure sufficient article weight.</p>
        </article>
      </body>
      </html>
      ''';

      final result = readability(html);
      expect(result.htmlContent, isNot(contains('<div></div>')));
      expect(result.textContent, contains('Real content'));
    });

    test('produces no HTML tags in textContent', () {
      final html = '''
      <html>
      <head><title>No Tags Test</title></head>
      <body>
        <article class="main-content">
          <p>Paragraph one with <strong>bold</strong> and <em>italic</em> text,
          enough to cross the scoring threshold for content extraction.</p>
          <p>Paragraph two with <a href="/link">a link</a> and more real text
          content that the algorithm will score and include.</p>
          <p>Paragraph three continues with additional meaningful text.</p>
        </article>
      </body>
      </html>
      ''';

      final result = readability(html);
      expect(result.textContent, isNot(contains('<')));
      expect(result.textContent, isNot(contains('>')));
    });
  });
}
