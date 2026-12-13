// Adapted for Dart from Mozilla Readability (ab4027a), Apache-2.0.
// Copyright (c) 2010 Arc90 Inc and 2010-2026 Mozilla and Contributors.
// See NOTICE and LICENSE-APACHE.

import 'dart:convert';
import 'dart:math' as math;

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import 'patterns.dart' as patterns;
import 'scan.dart';

part 'metadata.dart';
part 'extraction.dart';
part 'cleanup.dart';
part 'dom.dart';

/// Controls extraction. A zero element limit allows documents of any size.
class ReadabilityOptions {
  const ReadabilityOptions({
    this.debug = false,
    this.maxElemsToParse = 0,
    this.nbTopCandidates = 5,
    this.charThreshold = 500,
    this.keepClasses = false,
    this.classesToPreserve = const [],
    this.disableJSONLD = false,
    this.allowedVideoRegex,
    this.linkDensityModifier = 0,
  });

  /// Prints a line of diagnostics for each extraction attempt.
  final bool debug;

  /// Throws [StateError] when the parsed document has more elements. Zero disables the limit.
  final int maxElemsToParse;

  /// Number of top-scoring candidates compared when choosing the article container.
  final int nbTopCandidates;

  /// Minimum article length in characters before retrying with relaxed rules.
  final int charThreshold;

  /// Keeps every class attribute instead of removing them.
  final bool keepClasses;

  /// Classes kept, alongside `page`, when [keepClasses] is false.
  final List<String> classesToPreserve;

  /// Ignores JSON-LD metadata.
  final bool disableJSONLD;

  /// Embedded video sources to keep. Defaults to Mozilla's list of known hosts.
  final RegExp? allowedVideoRegex;

  /// Added to the link-density limits used during cleanup.
  final double linkDensityModifier;
}

/// Full article with raw DOM text and content produced by a serializer.
class ReadabilityArticle<T> {
  ReadabilityArticle._({required this.content, required this.textContent,
      required _Metadata metadata})
      : title = metadata.title,
        byline = metadata.byline,
        excerpt = metadata.excerpt,
        siteName = metadata.siteName,
        publishedTime = metadata.publishedTime,
        dir = metadata.dir,
        lang = metadata.lang;

  /// The cleaned article container as returned by the serializer.
  final T content;

  /// Raw text of the article, with its original whitespace.
  final String textContent;

  /// Length of [textContent] in UTF-16 code units.
  int get length => textContent.length;

  /// Article title, or the empty string when none was found.
  final String title;

  /// Author line from metadata or the page.
  final String? byline;

  /// Description from metadata, or the first article paragraph.
  final String? excerpt;

  /// Name of the publishing site.
  final String? siteName;

  /// Publication time exactly as the page states it.
  final String? publishedTime;

  /// Text direction found on the article or its ancestors.
  final String? dir;

  /// Language from the root element's `lang` attribute.
  final String? lang;
}

/// A reusable reader. Every parse owns a fresh DOM and scoring state.
class Readability {
  const Readability(this.html, {
    this.documentUri,
    this.options = const ReadabilityOptions(),
  });

  /// The HTML document to parse.
  final String html;

  /// The page address used to resolve relative links, images and source sets.
  final Uri? documentUri;

  /// Extraction options.
  final ReadabilityOptions options;

  /// Returns null if no article text survived. HTML is not sanitized.
  ReadabilityArticle<String>? parse() =>
      parseWith(serializer: (element) => element.innerHtml);

  /// Serializes the cleaned container once, after text and metadata extraction.
  ReadabilityArticle<T>? parseWith<T>({required T Function(Element) serializer}) =>
      _Reader(this).parse(serializer: serializer);
}

/// The original non-null convenience result.
class ReadabilityResult {
  const ReadabilityResult({
    required this.title,
    required this.textContent,
    required this.htmlContent,
  });

  /// Article title, or the fallback title when none was found.
  final String title;

  /// Article text with spaces, tabs and blank lines normalized.
  final String textContent;

  /// Cleaned article HTML, or the empty string when no article was found.
  final String htmlContent;
}

class _Result extends ReadabilityResult {
  _Result({required this.metadata, required super.title,
      required super.textContent, required super.htmlContent});

  final _Metadata metadata;
}

/// Extension getters keep the original interface implementable by callers.
extension ReadabilityMetadata on ReadabilityResult {
  _Metadata? get _info {
    final result = this;
    return result is _Result ? result.metadata : null;
  }

  /// Author line from metadata or the page.
  String? get byline => _info?.byline;

  /// Description from metadata, or the first article paragraph.
  String? get excerpt => _info?.excerpt;

  /// Name of the publishing site.
  String? get siteName => _info?.siteName;

  /// Publication time exactly as the page states it.
  String? get publishedTime => _info?.publishedTime;

  /// Text direction found on the article or its ancestors.
  String? get dir => _info?.dir;

  /// Language from the root element's `lang` attribute.
  String? get lang => _info?.lang;

  /// Length of [textContent] in UTF-16 code units.
  int get length => textContent.length;
}

final _blankRuns = RegExp(r'\t[ \t]*| [ \t]+');
final _blankLines = RegExp(r'\n{3,}');

/// Extracts normalized text. A rejected document has empty content.
ReadabilityResult readability(String html, {
  String? fallbackTitle,
  Uri? documentUri,
  ReadabilityOptions options = const ReadabilityOptions(),
}) {
  final reader = _Reader(Readability(html, documentUri: documentUri, options: options));
  final article = reader.parse(serializer: (element) => element.innerHtml);
  final title = reader.metadata.title;
  // Same result as replacing every `[ \t]+` run, but single spaces stay as
  // they are instead of being rewritten one match at a time.
  var text = (article?.textContent ?? '').replaceAll(_blankRuns, ' ');
  if (text.contains('\n\n\n')) text = text.replaceAll(_blankLines, '\n\n');
  return _Result(
    metadata: reader.metadata,
    title: title.isEmpty ? fallbackTitle ?? '' : title,
    textContent: text
        .split('\n')
        .map((line) => line.trim())
        .join('\n')
        .trim(),
    htmlContent: article?.content ?? '',
  );
}

/// Quick heuristic only. Short articles can parse even when this returns false.
bool isProbablyReaderable(String html, {
  int minContentLength = 140,
  double minScore = 20,
  bool Function(Element)? visibilityChecker,
}) {
  final doc = html_parser.parse(html);
  final nodes = {
    ...doc.querySelectorAll('p, pre, article'),
    for (final br in doc.querySelectorAll('div > br')) br.parent!,
  };
  var score = 0.0;
  for (final node in nodes) {
    if (!(visibilityChecker?.call(node) ?? _visible(node, quick: true)) ||
        _unlikely(node) ||
        (node.localName == 'p' && _ancestors(node).any((a) => a.localName == 'li'))) {
      continue;
    }
    final length = node.text.trim().length;
    if (length < minContentLength) continue;
    score += math.sqrt(length - minContentLength);
    if (score > minScore) return true;
  }
  return false;
}

class _Reader {
  _Reader(Readability reader)
      : options = reader.options,
        documentUri = reader.documentUri,
        doc = html_parser.parse(reader.html);

  final ReadabilityOptions options;
  final Uri? documentUri;
  final Document doc;
  final metadata = _Metadata();

  ReadabilityArticle<T>? parse<T>({required T Function(Element) serializer}) {
    if (options.maxElemsToParse > 0) {
      final count = doc.getElementsByTagName('*').length;
      if (count > options.maxElemsToParse) {
        throw StateError('Aborting parsing document; $count elements found');
      }
    }
    final body = doc.body;
    if (body == null) return null;
    final pending = <Node>[doc];
    while (pending.isNotEmpty) {
      final node = pending.removeLast();
      if (node is Comment) {
        node.remove();
      } else if (node is! Text) {
        pending.addAll(node.nodes);
      }
    }
    final baseUri = _baseUri(doc, documentUri: documentUri);
    _unwrapImages(doc);
    if (!options.disableJSONLD) metadata.readJsonLd(doc);
    for (final e in doc.getElementsByTagName('*')) {
      if (const {'script', 'noscript', 'style'}.contains(e.localName)) e.remove();
    }
    _replaceBreaks(body);
    for (final font in doc.getElementsByTagName('font')) {
      _retag(font, tag: 'span');
    }
    metadata.readDocument(doc);
    final article = _extract(body);
    if (article == null) return null;
    _postProcess(article, baseUri: baseUri);
    metadata.excerpt ??= article.querySelector('p')?.text.trim();
    final text = article.text;
    return ReadabilityArticle._(content: serializer(article), textContent: text,
        metadata: metadata);
  }
}
