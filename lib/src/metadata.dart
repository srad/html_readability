// Adapted for Dart from Mozilla Readability (ab4027a), Apache-2.0.
// Copyright (c) 2010 Arc90 Inc and 2010-2026 Mozilla and Contributors.
// See NOTICE and LICENSE-APACHE.

part of 'readability.dart';

final _tokens = RegExp(r'\W+');
final _separator = RegExp(r'\s[|\-–—\\/>»]\s');
final _hierarchical = RegExp(r'\s[\\/>»]\s');
final _whitespace = RegExp(r'\s+');
final _property = RegExp(
  r'\s*(article|dc|dcterm|og|twitter)\s*:\s*(author|creator|description|published_time|title|site_name)\s*',
  caseSensitive: false,
);
final _name = RegExp(
  r'^\s*(?:(dc|dcterm|og|twitter|parsely|weibo:(article|webpage))\s*[-.:]\s*)?(author|creator|pub-date|description|title|site_name)\s*$',
  caseSensitive: false,
);
const _xhtml = 'http://www.w3.org/1999/xhtml';
final _schema = RegExp(r'^https?://schema\.org/?$');
final _entities = RegExp(r'&(quot|amp|apos|lt|gt);');
final _numeric = RegExp(r'&#(?:x([0-9a-f]+)|([0-9]+));', caseSensitive: false);

bool _similar(String text, {required String to}) {
  final known = text.toLowerCase().split(_tokens).where((s) => s.isNotEmpty).toSet();
  final words = to.toLowerCase().split(_tokens).where((s) => s.isNotEmpty);
  if (known.isEmpty || words.isEmpty) return false;
  return words.where((s) => !known.contains(s)).join(' ').length <
      words.join(' ').length * 0.25;
}

String _title(Document doc) {
  final original = _innerTitle(doc);
  var title = original;
  int words(String s) => s.split(_whitespace).length;
  final separators = _separator.allMatches(title);
  if (separators.isNotEmpty) {
    title = title.substring(0, separators.last.start);
    if (words(title) < 3) {
      title = original.replaceFirst(RegExp(r'^[^|\-–—\\/>»]*[|\-–—\\/>»]'), '');
    }
  } else if (title.contains(': ')) {
    if (!doc.querySelectorAll('h1,h2').any((h) => h.text.trim() == original)) {
      title = original.substring(original.lastIndexOf(':') + 1);
      if (words(title) < 3) {
        title = original.substring(original.indexOf(':') + 1);
      } else if (words(original.split(':').first) > 5) {
        title = original;
      }
    }
  } else if (title.length < 15 || title.length > 150) {
    final headings = doc.getElementsByTagName('h1');
    if (headings.length == 1) title = _inner(headings.first);
  }
  title = title.trim().replaceAll(_spaces, ' ');
  if (words(title) <= 4 && (!_hierarchical.hasMatch(original) ||
      words(title) != words(original.replaceAll(_separator, '')) - 1)) {
    return original;
  }
  return title;
}

// Like document.title, ignore SVG and MathML title elements.
String _innerTitle(Document doc) => doc.getElementsByTagName('title')
    .where((e) => e.namespaceUri == null || e.namespaceUri == _xhtml)
    .firstOrNull?.text.trim()
    .replaceAll(RegExp(r'[\t\n\f\r ]+'), ' ') ?? '';

String? _unescape(String? value) {
  const named = {'amp': '&', 'quot': '"', 'lt': '<', 'gt': '>', 'apos': "'"};
  return value?.replaceAllMapped(_entities, (m) => named[m[1]]!)
      .replaceAllMapped(_numeric, (m) {
    final code = int.tryParse(m[1] ?? m[2]!, radix: m[1] == null ? 10 : 16);
    if (code == null || code <= 0 || code > 0x10ffff ||
        (code >= 0xd800 && code <= 0xdfff)) return '\uFFFD';
    return String.fromCharCode(code);
  });
}

String? _string(Object? value) => value is String ? value.trim() : null;

bool _articleType(Object? value) => value is Map &&
    value['@type'] is String && patterns.articleTypes.hasMatch(value['@type']);

class _Metadata {
  String title = '';
  String? byline, excerpt, siteName, publishedTime, lang, dir;

  void readJsonLd(Document doc) {
    for (final script in doc.getElementsByTagName('script')) {
      if (script.attributes['type'] != 'application/ld+json') continue;
      Object? data;
      try {
        data = jsonDecode(script.text.replaceAll(RegExp(r'^\s*<!\[CDATA\[|\]\]>\s*$'), ''));
      } on FormatException {
        continue;
      }
      if (data is List) data = data.where(_articleType).firstOrNull;
      if (data is! Map) continue;
      final context = data['@context'];
      final vocab = context is Map ? context['@vocab'] : context;
      if (vocab is! String || !_schema.hasMatch(vocab)) continue;
      final graph = data['@graph'];
      if (data['@type'] == null && graph is List) {
        data = graph.where(_articleType).firstOrNull;
      }
      if (data is! Map || !_articleType(data)) continue;
      final name = data['name'];
      final headline = data['headline'];
      if (name is String && headline is String && name != headline) {
        final pageTitle = _title(doc);
        title = _similar(headline, to: pageTitle) && !_similar(name, to: pageTitle)
            ? headline : name;
      } else {
        title = _string(name) ?? _string(headline) ?? '';
      }
      final author = data['author'];
      if (author is Map) {
        byline = _string(author['name']);
      } else if (author is List && author.isNotEmpty &&
          author.first is Map && author.first['name'] is String) {
        byline = author.whereType<Map>().map((a) => _string(a['name']))
            .whereType<String>().join(', ');
      }
      excerpt = _string(data['description']);
      final publisher = data['publisher'];
      if (publisher is Map) siteName = _string(publisher['name']);
      publishedTime = _string(data['datePublished']);
      return;
    }
  }

  void readDocument(Document doc) {
    lang = doc.documentElement?.attributes['lang'];
    final values = <String, String>{};
    for (final meta in doc.getElementsByTagName('meta')) {
      final content = meta.attributes['content'];
      if (content == null || content.isEmpty) continue;
      final key = _property.firstMatch(meta.attributes['property'] ?? '')?[0] ??
          _name.firstMatch(meta.attributes['name'] ?? '')?[0];
      if (key == null) continue;
      values[key.toLowerCase().replaceAll(_whitespace, '').replaceAll('.', ':')] =
          content.trim();
    }
    String? pick(String? json, {required List<String> keys}) => _unescape(
        [json, ...keys.map((key) => values[key])].whereType<String>()
            .where((s) => s.isNotEmpty).firstOrNull);

    title = pick(title, keys: ['dc:title', 'dcterm:title', 'og:title',
        'weibo:article:title', 'weibo:webpage:title', 'title', 'twitter:title',
        'parsely-title']) ?? _unescape(_title(doc))!;
    final author = values['article:author'];
    if (author != null && Uri.tryParse(author)?.hasScheme == true) {
      values.remove('article:author');
    }
    byline = pick(byline, keys: ['dc:creator', 'dcterm:creator', 'author',
        'parsely-author', 'article:author']);
    excerpt = pick(excerpt, keys: ['dc:description', 'dcterm:description',
        'og:description', 'weibo:article:description', 'weibo:webpage:description',
        'description', 'twitter:description']);
    siteName = pick(siteName, keys: ['og:site_name']);
    publishedTime = pick(publishedTime, keys: ['article:published_time', 'parsely-pub-date']);
  }
}
