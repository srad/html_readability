// Adapted for Dart from Mozilla Readability (ab4027a), Apache-2.0.
// Copyright (c) 2010 Arc90 Inc and 2010-2026 Mozilla and Contributors.
// See NOTICE and LICENSE-APACHE.

part of 'readability.dart';

const _scoreTags = {'section', 'h2', 'h3', 'h4', 'h5', 'h6', 'p', 'td', 'pre'};
const _headings = {'h1', 'h2', 'h3', 'h4', 'h5', 'h6'};
const _roles = {'menu', 'menubar', 'complementary', 'navigation', 'alert', 'alertdialog', 'dialog'};
const _keepSibling = {'div', 'article', 'section', 'p', 'ol', 'ul'};
final _sentence = RegExp(r'\.( |$)');

/// [text] must be `_inner(node)` when given; callers pass it to avoid a rescan.
double _linkDensity(Element node, {String? text}) {
  final length = (text ?? _inner(node)).length;
  if (length == 0) return 0;
  var linked = 0.0;
  for (final link in node.getElementsByTagName('a')) {
    final href = link.attributes['href'] ?? '';
    linked += _inner(link).length * (href.startsWith('#') && href.length > 1 ? 0.3 : 1);
  }
  return linked / length;
}

extension _Extraction on _Reader {
  Element? _extract(Element body) {
    // Restore the prepared body for each retry. Never score a previous attempt's DOM.
    // Retries see the prepared body after one serialization round trip. A clone
    // serializes identically, and a clone of the reparsed body equals another
    // parse, so the string is built and parsed only once, and only if needed.
    final prepared = body.clone(true);
    Element? reparsed;
    Element? best;
    var longest = 0;
    for (var pass = 0; pass < 4; pass++) {
      if (pass == 1) {
        body.innerHtml = prepared.innerHtml;
        reparsed = body.clone(true);
      } else if (reparsed != null) {
        body.nodes.clear();
        for (final node in reparsed.nodes) {
          body.append(node.clone(true));
        }
      }
      final attempt = _Attempt(reader: this, pass: pass);
      final article = attempt.grab(body);
      final length = _inner(article).length;
      if (options.debug) {
        print('Readability pass $pass, $length characters, '
            + attempt.scores.length.toString() + ' candidates');
      }
      if (length > longest) {
        longest = length;
        best = article;
      }
      if (length >= (options.charThreshold > 0 ? options.charThreshold : 500)) break;
    }
    return best;
  }
}

/// One scoring pass, with heuristics disabled cumulatively on each retry.
class _Attempt {
  _Attempt({required this.reader, required this.pass});

  final _Reader reader;
  final int pass;
  final scores = <Element, double>{};
  final dataTables = <Element>{};
  bool get strip => pass == 0;
  bool get weightClasses => pass < 2;
  bool get conditional => pass < 3;
  ReadabilityOptions get options => reader.options;

  Element grab(Element body) {
    final candidates = _prepare(body);
    final top = _rank(candidates);
    final synthetic = top.isEmpty || top.first == body;
    final Element selected;
    if (synthetic) {
      selected = Element.tag('div');
      body.reparentChildren(selected);
      body.append(selected);
    } else {
      selected = _promote(top);
    }
    final score = scores.putIfAbsent(selected, () => _initial(selected));
    final parent = selected.parent!;
    final direction = [parent, selected, ..._ancestors(parent)]
        .map((a) => a.attributes['dir']).whereType<String>()
        .where((s) => s.isNotEmpty).firstOrNull;
    final article = Element.tag('div');
    for (final sibling in parent.nodes.whereType<Element>().toList()) {
      if (sibling == selected || _include(sibling, top: selected, score: score)) {
        article.append(_keepSibling.contains(sibling.localName)
            ? sibling : _retag(sibling, tag: 'div'));
      }
    }
    _clean(article);
    final page = synthetic ? selected : Element.tag('div');
    page.id = 'readability-page-1';
    page.className = 'page';
    if (!synthetic) {
      article.reparentChildren(page);
      article.append(page);
    }
    reader.metadata.dir = direction;
    return article;
  }

  List<Element> _prepare(Element body) {
    final elements = <Element>[];
    final pending = [body];
    final content = _ContentCheck();
    final metadata = reader.metadata;
    var checkTitle = true;
    while (pending.isNotEmpty) {
      var node = pending.removeLast();
      final tag = node.localName;
      final attrs = node.attributes;
      final role = attrs['role'];
      if (!_visible(node) || role == 'dialog' && attrs['aria-modal'] == 'true') {
        if (node == body) {
          body.nodes.clear();
        } else {
          node.remove();
        }
        continue;
      }
      if (node != body && metadata.byline == null &&
          (attrs['rel'] == 'author' || (attrs['itemprop'] ?? '').contains('author') ||
              patterns.byline.hasMatch(node.className + ' ' + node.id))) {
        final author = node.text.trim();
        if (author.isNotEmpty && author.length < 100) {
          metadata.byline = node.querySelector('[itemprop*="name"]')?.text.trim() ?? author;
          node.remove();
          continue;
        }
      }
      if (checkTitle && (tag == 'h1' || tag == 'h2') &&
          _similar(metadata.title, to: node.text.trim())) {
        checkTitle = false;
        node.remove();
        continue;
      }
      if (strip && node != body && (_roles.contains(role) ||
          (tag != 'a' && _unlikely(node) && !_inside(node, tag: 'table') &&
              !_inside(node, tag: 'code')))) {
        node.remove();
        continue;
      }
      if ((tag == 'div' || tag == 'section' || tag == 'header' ||
          _headings.contains(tag)) && content.empty(node)) {
        node.remove();
        continue;
      }
      if (tag == 'div') node = _paragraphs(node);
      if (_scoreTags.contains(node.localName)) elements.add(node);
      pending.addAll(node.nodes.reversed.whereType<Element>());
    }
    return elements;
  }

  double _weight(Element node) {
    if (!weightClasses) return 0;
    var weight = 0.0;
    for (final value in [node.className, node.id]) {
      if (value.isEmpty) continue;
      if (patterns.negative.hasMatch(value)) weight -= 25;
      if (patterns.positive.hasMatch(value)) weight += 25;
    }
    return weight;
  }

  double _initial(Element node) => _weight(node) + switch (node.localName) {
    'div' => 5,
    'pre' || 'td' || 'blockquote' => 3,
    'address' || 'ol' || 'ul' || 'dl' || 'dd' || 'dt' || 'li' || 'form' => -3,
    'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6' || 'th' => -5,
    _ => 0,
  };

  List<Element> _rank(List<Element> elements) {
    for (final node in elements) {
      final text = _inner(node);
      if (text.length < 25) continue;
      // Mozilla adds the number of segments, including the first one.
      final points = 2 + patterns.commas.allMatches(text).length +
          math.min(text.length ~/ 100, 3);
      var level = 0;
      for (final ancestor in _ancestors(node).take(5)) {
        if (ancestor.parent == null) break;
        final divisor = level < 2 ? level + 1 : level * 3;
        scores[ancestor] = (scores[ancestor] ?? _initial(ancestor)) + points / divisor;
        level++;
      }
    }
    // Insert after ties to preserve document order even on unstable sort backends.
    final top = <Element>[];
    final limit = options.nbTopCandidates > 0 ? options.nbTopCandidates : 5;
    for (final e in scores.keys) {
      final score = scores[e]! * (1 - _linkDensity(e));
      scores[e] = score;
      final index = top.indexWhere((candidate) => score > scores[candidate]!);
      top.insert(index < 0 ? top.length : index, e);
      if (top.length > limit) top.removeLast();
    }
    return top;
  }

  Element _promote(List<Element> top) {
    var selected = top.first;
    final bestScore = scores[selected]!;
    final alternatives = top.skip(1)
        .where((e) => scores[e]! / bestScore >= 0.75)
        .map((e) => _ancestors(e).toSet()).toList();
    if (alternatives.length >= 3) {
      for (final parent in _ancestors(selected)) {
        if (parent.localName == 'body') break;
        if (alternatives.where((set) => set.contains(parent)).length >= 3) {
          selected = parent;
          break;
        }
      }
    }
    var last = scores.putIfAbsent(selected, () => _initial(selected));
    final threshold = last / 3;
    for (final parent in _ancestors(selected)) {
      if (parent.localName == 'body') break;
      final score = scores[parent];
      if (score == null) continue;
      if (score < threshold) break;
      if (score > last) {
        selected = parent;
        break;
      }
      last = score;
    }
    while (selected.parent?.localName != 'body' && selected.parent?.children.length == 1) {
      selected = selected.parent!;
    }
    return selected;
  }

  bool _include(Element sibling, {required Element top, required double score}) {
    final bonus = top.className.isNotEmpty && sibling.className == top.className
        ? score * 0.2 : 0;
    final points = scores[sibling];
    if (points != null && points + bonus >= math.max(10, score * 0.2)) return true;
    if (sibling.localName != 'p') return false;
    final text = _inner(sibling);
    final density = _linkDensity(sibling, text: text);
    return text.length > 80 && density < 0.25 ||
        text.length < 80 && density == 0 && _sentence.hasMatch(text);
  }
}
