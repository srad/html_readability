import 'package:html_readability/html_readability.dart';

const _page = '''
<html lang="en">
<head><title>Example story</title></head>
<body>
  <nav><a href="/">Home</a></nav>
  <article>
    <h1>Example story</h1>
    <p>First paragraph of the story, with enough words to read as prose.</p>
    <p>Second paragraph, linking to <a href="related">a related page</a>.</p>
  </article>
</body>
</html>
''';

void main() {
  // Convenience API: always returns a result with normalized text.
  final result = readability(
    _page,
    fallbackTitle: 'Untitled',
    documentUri: Uri.parse('https://example.org/news/story'),
  );
  print(result.title);
  print(result.textContent);

  // Full parser: returns null when no article is found.
  final article = Readability(
    _page,
    documentUri: Uri.parse('https://example.org/news/story'),
    options: const ReadabilityOptions(classesToPreserve: ['caption']),
  ).parse();
  if (article == null) return;
  print(article.lang);
  print(article.content);
}
