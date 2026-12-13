# html_readability

A pure Dart port of [Mozilla Readability](https://github.com/mozilla/readability).
Extract an article from an HTML string in a Flutter app, on the web or on a Dart
server. The package uses [html](https://pub.dev/packages/html) to parse the
document locally. It does not fetch the page, run scripts or load resources.

This checkout requires Dart 3.6 or later. The examples below use the
unreleased API. To try it from another project, use a local path dependency
on this checkout. `dart pub add html_readability` installs the published release.

## Extract text

```dart
import 'package:html_readability/html_readability.dart';

void main() {
  final result = readability(
    '<article><p>First paragraph.</p></article>',
    fallbackTitle: 'Untitled',
    documentUri: Uri.parse('https://example.org/news/story'),
  );
  print(result.title);
  print(result.textContent);
  print(result.htmlContent);
}
```

`readability()` always returns a `ReadabilityResult`. It normalizes spaces and
line breaks, uses the fallback title only when extraction found no title, and
returns empty content if there is no article. Existing code can still construct
the result with just `title`, `textContent` and `htmlContent`.

**Treat extracted HTML as untrusted.** Readability removes clutter, but markup
can still contain event handlers, embeds and unsafe URLs. Sanitize untrusted
HTML separately before rendering it. See [Mozilla’s security guidance](https://github.com/mozilla/readability#security).

## Use the full parser

```dart
import 'package:html_readability/html_readability.dart';

void extract(String html, Uri url) {
  final reader = Readability(
    html,
    documentUri: url,
    options: const ReadabilityOptions(
      classesToPreserve: ['caption'],
      maxElemsToParse: 50000,
    ),
  );

  final article = reader.parse();
  if (article == null) return;
  print(article.byline);
  print(article.content);
  print(article.textContent);
}
```

`parse()` returns a nullable `ReadabilityArticle<String>` with cleaned HTML in
`content` and raw DOM text in `textContent`. It preserves the DOM's whitespace,
which can include indentation. Adjacent elements do not automatically add
spaces. For a different output type, use a custom serializer.

```dart
final article = Readability(html).parseWith(
  serializer: (root) => root.querySelectorAll('img')
      .map((image) => image.attributes['src'])
      .whereType<String>()
      .toList(),
);
final images = article?.content;
```

Each parse starts with a fresh document. The serializer receives the cleaned
container after metadata and text extraction. Pass the original page URI as
`documentUri` to resolve relative links, images and source sets. The first
`<base href>` can override it. Without a usable base, relative links stay relative.

### Metadata

Both results expose `title`, `length`, `byline`, `excerpt`, `siteName`, `dir`,
`lang` and `publishedTime`. The convenience result provides the additional
fields through the `ReadabilityMetadata` extension. Import the package normally
or include that extension in a selective import.

Length counts UTF-16 code units in the returned text. Missing titles default
to the empty string. Other missing metadata is nullable. Publication time
retains the source string. Structured article metadata from JSON-LD takes
precedence over page metadata. If there is no description, the first article
paragraph supplies the excerpt when available.

### Extraction options

Pass `ReadabilityOptions` to either API.

| Option | Default | Effect |
| --- | --- | --- |
| `maxElemsToParse` | `0` | Unlimited by default. A positive limit throws `StateError` when the parsed DOM has too many elements, including implicit elements. |
| `nbTopCandidates` | `5` | Number of candidates considered during selection. |
| `charThreshold` | `500` | Retry threshold. Short articles can still succeed. |
| `keepClasses` | `false` | Retain all CSS classes. |
| `classesToPreserve` | `[]` | Extra classes retained alongside `page` when removing classes. |
| `disableJSONLD` | `false` | Ignore JSON-LD article metadata. |
| `allowedVideoRegex` | Mozilla's expression | Override which embedded video sources survive cleanup. |
| `linkDensityModifier` | `0` | Add to the link-density thresholds during cleanup. |
| `debug` | `false` | Print attempt diagnostics. |

The element limit applies after HTML parsing. Apply an input size limit
separately if needed.

### Predict whether a page is readable

`isProbablyReaderable(html)` estimates whether the page contains substantial
prose without running article extraction. It accepts `minContentLength`
(default 140), `minScore` (default 20) and an optional `visibilityChecker`
callback that receives an HTML element. A negative prediction can still
correspond to a valid short article. Neither extraction API uses it as a gate.

## Upstream alignment

This port follows [Mozilla revision ab4027a](https://github.com/mozilla/readability/tree/ab4027a8b37669745016869a37a504727992b2ba).
It scores candidate containers, collects related siblings and cleans the
article. Short results trigger successive retries without unlikely-candidate
stripping, then class weighting, then conditional cleaning. The longest
nonempty result survives if none meets the threshold.

Applications upgrading from the initial port can see different titles,
article boundaries, links and HTML wrappers. The original custom list and
candidate fallback rules have been replaced with Mozilla's selection rules.
Dart's HTML parser and URI implementation can differ from a browser on
malformed markup and unusual URLs. Visibility uses document attributes
and inline styles, with no browser layout or external CSS.

## Development

Use Dart 3.11 or later for the test dependencies. From a repository checkout,
run `dart pub get`, `dart analyze` and `dart test`. The tests compare the
[130 Mozilla fixtures](https://github.com/mozilla/readability/tree/ab4027a8b37669745016869a37a504727992b2ba/test/test-pages)
against expected DOM structure, attributes, text, metadata and readerability.
The fixture suite is excluded from publication. A separate comparison against
the pinned Mozilla implementation using jsdom 20.0.2 matched all 130 pages
for raw text, parsed HTML structure and attributes, metadata and readerability.

### Performance

Extraction is synchronous. In local Dart VM comparisons with the initial port,
fixture `001` takes about as long, and the large `yahoo-2` fixture is about 25%
faster. A synthetic page with 300 nested divs takes about 20% longer when it
holds a full article. It takes about 2.3 times as long when the article is short,
because short articles are retried with relaxed rules, as in Mozilla's
implementation. Results depend on page structure. If latency matters, run
`dart run benchmark/extract_benchmark.dart` from a source checkout and
benchmark a representative set of pages before upgrading.

## Attribution

The original Dart contributions are MIT licensed. The Mozilla-derived code
and fixtures retain the upstream [Apache 2.0 license](https://github.com/mozilla/readability/blob/main/LICENSE.md)
and [copyright notice](https://github.com/mozilla/readability/blob/main/NOTICE).
