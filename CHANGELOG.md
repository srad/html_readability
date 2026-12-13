## 0.2.1

- Fix slow extraction on crafted pages. Long `srcset`, lazy-image or meta `property` attributes could make parsing take quadratic time, about a minute for a 40 KB attribute. They are now processed in linear time with unchanged results.

## 0.2.0

- Align article scoring, cleanup, titles, media and retries with Mozilla Readability ab4027a. Short articles now keep the longest cleaned attempt.
- Ignore SVG titles when choosing the page title, and read table spans the way browsers do.
- Add nullable parsing, typed custom serialization, metadata, document URL resolution, extraction options and a quick readerability check.
- Keep the non-null convenience API. Article boundaries, titles and HTML structure can change. The convenience API returns empty content only when extraction finds no article.
- Short articles take longer to parse than in 0.1.0, because extraction retries them with relaxed rules. Other pages parse in about the same time or faster.
- Require Dart 3.6 and html 0.15.8 or later within the supported ranges. Development requires Dart 3.11 and test 1.34.0 or later.
- Check all 130 upstream examples against expected markup, metadata and readerability.

## 0.1.0

- Initial release.
- Pure Dart port of Mozilla's Readability algorithm.
- Tested against 130 real-world fixtures from the Mozilla Readability test suite.
