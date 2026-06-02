import 'dart:math' as math;

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import 'patterns.dart' as patterns;

class ReadabilityResult {
  const ReadabilityResult({
    required this.title,
    required this.textContent,
    required this.htmlContent,
  });

  final String title;
  final String textContent;
  final String htmlContent;
}

ReadabilityResult readability(String html, {String? fallbackTitle}) {
  final document = html_parser.parse(html);
  return _Readability(document, fallbackTitle: fallbackTitle).parse();
}

const _charThreshold = 500;
const _minScore = 20.0;
const _nbTopCandidates = 5;

class _Readability {
  _Readability(this._document, {String? fallbackTitle})
      : _fallbackTitle = fallbackTitle ?? '';

  final Document _document;
  final String _fallbackTitle;
  Map<Element, double> _scores = {};

  bool _flagStripUnlikelys = true;
  bool _flagWeightClasses = true;
  bool _flagCleanConditionally = true;

  ReadabilityResult parse() {
    final title = _extractTitle();
    _removeScriptsAndStyles();
    _replaceBrs();
    _replaceFonts();

    final article = _grabArticleWithRetries();
    final text = _normalizeText(article?.text ?? _document.body?.text ?? '');
    return ReadabilityResult(
      title: title,
      textContent: text,
      htmlContent: article?.innerHtml ?? _document.body?.innerHtml ?? '',
    );
  }

  String _extractTitle() {
    final ogTitle = _document
        .querySelector('meta[property="og:title"]')
        ?.attributes['content']
        ?.trim();
    if (ogTitle != null && ogTitle.isNotEmpty) return ogTitle;

    final titleEl = _document.querySelector('title');
    if (titleEl != null) {
      var title = titleEl.text.trim();
      final sep = RegExp(r'\s+[\|\-–—/»]\s+');
      if (sep.hasMatch(title)) {
        final parts = title.split(sep);
        title = parts.reduce((a, b) => a.length >= b.length ? a : b).trim();
      }
      if (title.isNotEmpty) return title;
    }

    final h1 = _document.querySelector('h1');
    if (h1 != null && h1.text.trim().isNotEmpty) return h1.text.trim();

    return _fallbackTitle;
  }

  void _removeScriptsAndStyles() {
    _document
        .querySelectorAll('script, style, noscript, link[rel="stylesheet"]')
        .forEach((e) => e.remove());
  }

  void _replaceBrs() {
    final brs = _document.querySelectorAll('br').toList();
    final removed = <Element>{};

    for (final br in brs) {
      if (removed.contains(br) || br.parent == null) continue;

      final extra = <Element>[];
      var sibling = _nextSiblingNode(br);
      while (sibling != null) {
        if (sibling is Element && sibling.localName == 'br') {
          extra.add(sibling);
          sibling = _nextSiblingNode(sibling);
        } else if (sibling is Text && sibling.text.trim().isEmpty) {
          sibling = _nextSiblingNode(sibling);
        } else {
          break;
        }
      }

      if (extra.isEmpty) continue;

      final p = Element.tag('p');
      br.replaceWith(p);
      for (final e in extra) {
        removed.add(e);
        if (e.parent != null) e.remove();
      }

      sibling = _nextSiblingNode(p);
      while (sibling != null) {
        if (sibling is Element && sibling.localName == 'p') break;
        if (sibling is Element && sibling.localName == 'br') {
          final afterBr = _nextSiblingNode(sibling);
          if (afterBr is Element && afterBr.localName == 'br') break;
        }
        final next = _nextSiblingNode(sibling);
        p.append(sibling.clone(true));
        sibling.remove();
        sibling = next;
      }
    }
  }

  Node? _nextSiblingNode(Node node) {
    final parent = node.parentNode;
    if (parent == null) return null;
    final siblings = parent.nodes;
    final idx = siblings.indexOf(node);
    if (idx < 0 || idx + 1 >= siblings.length) return null;
    return siblings[idx + 1];
  }

  void _replaceFonts() {
    for (final font in _document.querySelectorAll('font').toList()) {
      final span = Element.tag('span');
      for (final child in font.nodes.toList()) {
        span.append(child);
      }
      font.replaceWith(span);
    }
  }

  Element? _grabArticleWithRetries() {
    final bodyClone = _document.body?.clone(true);
    if (bodyClone == null) return null;

    for (var attempt = 0; attempt < 4; attempt++) {
      _scores = {};

      if (attempt > 0) {
        _document.body!.nodes.clear();
        for (final child in bodyClone.nodes.toList()) {
          _document.body!.append(child.clone(true));
        }
        _removeScriptsAndStyles();
      }

      switch (attempt) {
        case 1:
          _flagStripUnlikelys = false;
        case 2:
          _flagStripUnlikelys = true;
          _flagWeightClasses = false;
        case 3:
          _flagStripUnlikelys = false;
          _flagWeightClasses = false;
          _flagCleanConditionally = false;
      }

      final article = _grabArticle();
      if (article != null) {
        final text = article.text.trim();
        if (text.length >= _charThreshold) {
          return article;
        }
      }
    }

    return null;
  }

  Element? _grabArticle() {
    _stripUnlikelyCandidates();
    _convertDivsToPs();
    _scoreCandidates();

    if (_scores.isEmpty) return null;

    final sorted = _scores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final topCandidates = sorted.take(_nbTopCandidates).toList();

    for (final candidateEntry in topCandidates) {
      var topCandidate = candidateEntry.key;
      var topScore = candidateEntry.value;

      if (topScore < _minScore) continue;

      var neededToCreateTopCandidate = false;

      if (topCandidate.localName == 'body') {
        neededToCreateTopCandidate = true;
        topCandidate =
            _document.querySelector('article') ?? _document.body ?? topCandidate;
        _initializeScore(topCandidate);
        topScore = _scores[topCandidate] ?? 0;
      }

      final article = _extractCandidate(topCandidate, topScore, neededToCreateTopCandidate);

      _cleanArticle(article);
      final cleanedLen = article.text.trim().length;

      if (cleanedLen >= _charThreshold) {
        // Check if there's a significantly better candidate we're skipping
        if (topCandidates.length > 1) {
          final nextBetter = topCandidates
              .skip(topCandidates.indexOf(candidateEntry) + 1)
              .where((e) => e.key.text.trim().length > cleanedLen * 3)
              .firstOrNull;
          if (nextBetter != null && cleanedLen < 1000) {
            continue;
          }
        }
        return article;
      }
    }

    // Fallback: try common ancestor of top candidates, then semantic elements
    if (topCandidates.length >= 2) {
      final ancestor = _commonAncestor(
        topCandidates[0].key,
        topCandidates[math.min(1, topCandidates.length - 1)].key,
      );
      if (ancestor != null &&
          ancestor.localName != 'body' &&
          ancestor.localName != 'html') {
        final article = Element.tag('div');
        for (final child in ancestor.nodes.toList()) {
          article.append(child.clone(true));
        }
        _cleanArticle(article);
        if (article.text.trim().length >= _charThreshold) {
          return article;
        }
      }
    }

    for (final selector in [
      'main[id]',
      'main[role="main"]',
      'main',
      '[role="main"]',
      'article',
    ]) {
      final fallback = _document.querySelector(selector);
      if (fallback == null) continue;
      final article = Element.tag('div');
      for (final child in fallback.nodes.toList()) {
        article.append(child.clone(true));
      }
      _cleanArticle(article);
      if (article.text.trim().length >= _charThreshold) {
        return article;
      }
    }

    return null;
  }

  Element? _commonAncestor(Element a, Element b) {
    final aAncestors = <Element>{};
    Element? current = a;
    while (current != null) {
      aAncestors.add(current);
      current = current.parent;
    }
    current = b;
    while (current != null) {
      if (aAncestors.contains(current)) return current;
      current = current.parent;
    }
    return null;
  }

  Element _extractCandidate(Element topCandidate, double topScore, bool neededToCreateTopCandidate) {
    final article = Element.tag('div');

    final parent = topCandidate.parent;
    if (parent == null || neededToCreateTopCandidate) {
      for (final child in topCandidate.nodes.toList()) {
        article.append(child.clone(true));
      }
    } else {
      final siblingThreshold = math.max(10.0, topScore * 0.2);
      final topClass = topCandidate.className;

      for (final sibling in parent.children.toList()) {
        var append = false;

        if (sibling == topCandidate) {
          append = true;
        } else {
          final siblingScore = _scores[sibling] ?? 0;
          if (siblingScore >= siblingThreshold) {
            append = true;
          } else if (sibling.localName == 'p') {
            final linkDensity = _linkDensity(sibling);
            final text = sibling.text.trim();
            if (text.length > 80 && linkDensity < 0.25) {
              append = true;
            } else if (text.length < 80 &&
                text.isNotEmpty &&
                linkDensity == 0 &&
                RegExp(r'\.( |$)').hasMatch(text)) {
              append = true;
            }
          }
        }

        if (!append &&
            topClass.isNotEmpty &&
            sibling.className == topClass) {
          if (_linkDensity(sibling) < 0.25) {
            append = true;
          }
        }

        if (append) {
          if (!{'div', 'article', 'section', 'p'}
              .contains(sibling.localName)) {
            final wrapper = Element.tag('div');
            for (final child in sibling.nodes.toList()) {
              wrapper.append(child.clone(true));
            }
            article.append(wrapper);
          } else {
            article.append(sibling.clone(true));
          }
        }
      }
    }

    return article;
  }

  void _stripUnlikelyCandidates() {
    if (!_flagStripUnlikelys) return;

    final toRemove = <Element>[];
    for (final element in _document.querySelectorAll('*')) {
      final matchString = '${element.className} ${element.id}';
      if (matchString.trim().isEmpty) continue;

      final tag = element.localName ?? '';
      if (tag == 'html' || tag == 'body') continue;
      const preserveTags = {'article', 'main', 'section'};
      if (preserveTags.contains(tag)) continue;

      if (patterns.unlikelyCandidates.hasMatch(matchString) &&
          !patterns.okMaybeItsACandidate.hasMatch(matchString)) {
        toRemove.add(element);
      }
    }
    for (final element in toRemove) {
      element.remove();
    }
  }

  void _convertDivsToPs() {
    for (final div in _document.querySelectorAll('div').toList()) {
      if (_hasSingleTagInsideElement(div, 'p')) {
        final p = div.children.first;
        div.replaceWith(p);
        continue;
      }

      if (!_hasChildBlockElement(div)) {
        _replaceNodeTag(div, 'p');
        continue;
      }

      for (final child in div.nodes.toList()) {
        if (child is Text && child.text.trim().isNotEmpty) {
          final p = Element.tag('p');
          p.text = child.text;
          child.replaceWith(p);
        }
      }
    }
  }

  bool _hasSingleTagInsideElement(Element element, String tag) {
    final children = element.children;
    if (children.length != 1 || children[0].localName != tag) return false;
    return !element.nodes.any(
      (node) => node is Text && node.text.trim().isNotEmpty,
    );
  }

  bool _hasChildBlockElement(Element element) {
    return element.children.any(
      (child) => patterns.blockElements.contains(child.localName),
    );
  }

  void _replaceNodeTag(Element element, String tag) {
    final replacement = Element.tag(tag);
    for (final attr in element.attributes.entries) {
      replacement.attributes[attr.key] = attr.value;
    }
    while (element.nodes.isNotEmpty) {
      replacement.append(element.nodes.first);
    }
    element.replaceWith(replacement);
  }

  void _scoreCandidates() {
    final candidates = _document.querySelectorAll('p, td, pre, li');
    for (final candidate in candidates) {
      final innerText = candidate.text.trim();
      if (innerText.length < 25) continue;

      if (candidate.localName == 'li') {
        if (candidate.querySelectorAll('p').isNotEmpty) continue;
        if (innerText.length < 80) continue;
      }

      final ancestors = _getAncestors(candidate, 5);
      if (ancestors.isEmpty) continue;

      var contentScore = 1.0;
      contentScore += patterns.commas.allMatches(innerText).length;
      contentScore += math.min(3, (innerText.length / 100).floor());

      for (var level = 0; level < ancestors.length; level++) {
        final ancestor = ancestors[level];
        _initializeScore(ancestor);

        double scoreDivider;
        if (level == 0) {
          scoreDivider = 1;
        } else if (level == 1) {
          scoreDivider = 2;
        } else {
          scoreDivider = level * 3.0;
        }

        _scores[ancestor] =
            (_scores[ancestor] ?? 0) + contentScore / scoreDivider;
      }
    }

    for (final entry in _scores.entries.toList()) {
      _scores[entry.key] =
          entry.value * (1 - _linkDensity(entry.key));
    }
  }

  List<Element> _getAncestors(Element element, int maxDepth) {
    final ancestors = <Element>[];
    var current = element.parent;
    var depth = 0;
    while (current != null && depth < maxDepth) {
      ancestors.add(current);
      current = current.parent;
      depth++;
    }
    return ancestors;
  }

  void _initializeScore(Element element) {
    if (_scores.containsKey(element)) return;

    var score = _flagWeightClasses ? _classWeight(element) : 0.0;
    switch (element.localName) {
      case 'div':
        score += 5;
      case 'pre':
      case 'td':
      case 'blockquote':
        score += 3;
      case 'article':
        score += 10;
      case 'section':
        score += 5;
      case 'address':
      case 'ol':
      case 'ul':
      case 'dl':
      case 'dd':
      case 'dt':
      case 'li':
      case 'form':
        score -= 3;
      case 'h1':
      case 'h2':
      case 'h3':
      case 'h4':
      case 'h5':
      case 'h6':
      case 'th':
        score -= 5;
    }
    _scores[element] = score.toDouble();
  }

  double _classWeight(Element element) {
    if (!_flagWeightClasses) return 0;

    var weight = 0.0;
    final className = element.className;
    final id = element.id;

    if (className.isNotEmpty) {
      if (patterns.negative.hasMatch(className)) weight -= 25;
      if (patterns.positive.hasMatch(className)) weight += 25;
    }
    if (id.isNotEmpty) {
      if (patterns.negative.hasMatch(id)) weight -= 25;
      if (patterns.positive.hasMatch(id)) weight += 25;
    }
    return weight;
  }

  double _linkDensity(Element element) {
    final textLength = element.text.trim().length;
    if (textLength == 0) return 1.0;
    var linkLength = 0.0;
    for (final a in element.querySelectorAll('a')) {
      final href = a.attributes['href'] ?? '';
      final coeff = href.startsWith('#') ? 0.3 : 1.0;
      linkLength += a.text.trim().length * coeff;
    }
    return linkLength / textLength;
  }

  void _cleanArticle(Element article) {
    _cleanHeaders(article);

    for (final tag in patterns.removableTags) {
      article.querySelectorAll(tag).forEach((e) => e.remove());
    }
    article.querySelectorAll('nav').forEach((e) => e.remove());

    for (final el in article.querySelectorAll('*').toList()) {
      final classId = '${el.className} ${el.id}';
      if (patterns.shareElements.hasMatch(classId)) {
        if (el.text.trim().length > 500) continue;
        el.remove();
      }
    }

    if (_flagCleanConditionally) {
      _cleanConditionally(article, 'table');
      _cleanConditionally(article, 'div');
      _cleanConditionally(article, 'section');
      _cleanConditionally(article, 'ul');
    }

    _removeEmptyElements(article);
  }

  void _cleanHeaders(Element article) {
    for (final h in article
        .querySelectorAll('h1, h2, h3, h4, h5, h6')
        .toList()) {
      if (_classWeight(h) < 0) h.remove();
    }
  }

  void _cleanConditionally(Element article, String tag) {
    final isList = tag == 'ul' || tag == 'ol';
    final elements = article.querySelectorAll(tag).toList();

    for (final element in elements.reversed) {
      if (_isAncestorOf(element, article) == false) continue;

      final text = element.text.trim();
      final commaCount = patterns.commas.allMatches(text).length;

      if (commaCount >= 10) continue;

      final p = element.querySelectorAll('p').length;
      final img = element.querySelectorAll('img').length;
      final li = element.querySelectorAll('li').length - 100;
      final input = element.querySelectorAll('input').length;
      final headingDensity = _getTextDensity(element, 'h1, h2, h3, h4, h5, h6');
      final embedCount =
          element.querySelectorAll('object, embed, iframe').length;

      final linkDensity = _linkDensity(element);
      final contentLength = text.length;
      final weight = _classWeight(element);

      var remove = false;

      if (img > 1 && p / math.max(1, img) < 0.5 && !_hasAncestorTag(element, 'figure')) {
        remove = true;
      } else if (!isList && li > p) {
        remove = true;
      } else if (input > (p / 3).floor()) {
        remove = true;
      } else if (!isList &&
          headingDensity < 0.9 &&
          contentLength < 25 &&
          (img == 0 || img > 2) &&
          !_hasAncestorTag(element, 'figure')) {
        remove = true;
      } else if (!isList && weight < 25 && linkDensity > 0.2) {
        remove = true;
      } else if (weight >= 25 && linkDensity > 0.5) {
        remove = true;
      } else if ((embedCount == 1 && contentLength < 75) || embedCount > 1) {
        remove = true;
      }

      if (remove) {
        element.remove();
      }
    }
  }

  double _getTextDensity(Element element, String selector) {
    final textLength = element.text.trim().length;
    if (textLength == 0) return 0;
    var matchedLength = 0;
    for (final el in element.querySelectorAll(selector)) {
      matchedLength += el.text.trim().length;
    }
    return matchedLength / textLength;
  }

  bool _hasAncestorTag(Element element, String tag, {int maxDepth = 3}) {
    var current = element.parent;
    var depth = 0;
    while (current != null && depth < maxDepth) {
      if (current.localName == tag) return true;
      current = current.parent;
      depth++;
    }
    return false;
  }

  bool _isAncestorOf(Element element, Element root) {
    var current = element.parent;
    while (current != null) {
      if (current == root) return true;
      current = current.parent;
    }
    return element == root;
  }

  void _removeEmptyElements(Element root) {
    bool changed;
    do {
      changed = false;
      for (final element in root.querySelectorAll('*').toList()) {
        final tag = element.localName;
        if (tag == 'br' || tag == 'hr' || tag == 'img' ||
            tag == 'video' || tag == 'audio' || tag == 'picture') continue;
        if (element.text.trim().isEmpty &&
            element.querySelectorAll('img, video, picture, audio, br, hr').isEmpty) {
          element.remove();
          changed = true;
        }
      }
    } while (changed);
  }

  String _normalizeText(String text) {
    return text
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .split('\n')
        .map((l) => l.trim())
        .join('\n')
        .trim();
  }
}
