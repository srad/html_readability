// Adapted for Dart from Mozilla Readability (ab4027a), Apache-2.0.
// Copyright (c) 2010 Arc90 Inc and 2010-2026 Mozilla and Contributors.
// See NOTICE and LICENSE-APACHE.

part of 'readability.dart';

final _spaces = RegExp(r'\s{2,}');
final _endsInText = RegExp(r'\S$');
final _hiddenStyle = RegExp(
  r'(?:^|;)\s*(display|visibility)\s*:\s*([\w-]+)\s*(?:!important\s*)?(?=;|$)',
  caseSensitive: false,
);

String _inner(Element e) => _collapse(e.text.trim());

// Code units matched by RegExp(r'\s'), which follows JavaScript and excludes
// U+0085 even though String.trim removes it.
bool _regExpSpace(int c) =>
    c == 0x20 || c >= 0x09 && c <= 0x0d ||
    c >= 0xa0 && (c == 0xa0 || c == 0x1680 || c >= 0x2000 && c <= 0x200a ||
        c == 0x2028 || c == 0x2029 || c == 0x202f || c == 0x205f ||
        c == 0x3000 || c == 0xfeff);

/// Same result as `text.replaceAll(_spaces, ' ')` without a regex scan.
String _collapse(String text) {
  StringBuffer? out;
  var copied = 0;
  for (var i = 0; i < text.length; i++) {
    if (!_regExpSpace(text.codeUnitAt(i))) continue;
    var end = i + 1;
    while (end < text.length && _regExpSpace(text.codeUnitAt(end))) {
      end++;
    }
    if (end - i >= 2) {
      (out ??= StringBuffer())
        ..write(text.substring(copied, i))
        ..write(' ');
      copied = end;
    }
    i = end - 1;
  }
  if (out == null) return text;
  return (out..write(text.substring(copied))).toString();
}

// package:html parses a CSS selector on every query. Most cleaning passes
// only need a snapshot of tags in document order.
Iterable<Element> _tags(Element root, {required Set<String> names}) =>
    root.getElementsByTagName('*').where((e) => names.contains(e.localName));

Iterable<Element> _ancestors(Element node) sync* {
  for (var parent = node.parent; parent != null; parent = parent.parent) {
    yield parent;
  }
}

bool _inside(Element e, {required String tag}) =>
    _ancestors(e).take(4).any((a) => a.localName == tag);

bool _visible(Element node, {bool quick = false}) {
  final attrs = node.attributes;
  if (attrs.containsKey('hidden') ||
      (attrs['aria-hidden'] == 'true' && !node.className.contains('fallback-image'))) {
    return false;
  }
  final style = attrs['style'];
  if (style == null) return true;
  String? display, visibility;
  for (final m in _hiddenStyle.allMatches(style.toLowerCase())) {
    if (m[1] == 'display') {
      display = m[2];
    } else {
      visibility = m[2];
    }
  }
  return display != 'none' && (quick || visibility != 'hidden');
}

bool _unlikely(Element e) {
  final value = e.className + ' ' + e.id;
  return patterns.unlikelyCandidates.hasMatch(value) &&
      !patterns.okMaybeItsACandidate.hasMatch(value);
}

bool _single(Element e, {required String tag}) =>
    e.children.length == 1 && e.children.first.localName == tag &&
    !e.nodes.whereType<Text>().any((n) => _endsInText.hasMatch(n.text));

// Both traversal passes inspect parents before children. Once a text node
// establishes that an ancestor has content, its whole path is nonempty.
class _ContentCheck {
  final _withText = <Element>{};

  bool empty(Element e) {
    if (_withText.contains(e)) return false;
    final pending = <Node>[e];
    var breaks = 0;
    while (pending.isNotEmpty) {
      final node = pending.removeLast();
      if (node is Text && node.text.trim().isNotEmpty) {
        for (var p = node.parent; p != null && _withText.add(p); p = p.parent) {
          if (p == e) break;
        }
        return false;
      }
      if (node is Element) {
        if (node.localName == 'br' || node.localName == 'hr') breaks++;
        pending.addAll(node.nodes.reversed);
      }
    }
    return e.children.isEmpty || e.children.length == breaks;
  }
}

Element _retag(Element e, {required String tag}) {
  final replacement = Element.tag(tag)..attributes.addAll(e.attributes);
  e.reparentChildren(replacement);
  if (e.parentNode != null) e.replaceWith(replacement);
  return replacement;
}

bool _phrasing(Node node) {
  if (node is Text) return true;
  if (node is! Element) return false;
  return patterns.phrasing.contains(node.localName) ||
      (const {'a', 'del', 'ins'}.contains(node.localName) &&
          node.nodes.every(_phrasing));
}

bool _space(Node n) => n is Text && n.text.trim().isEmpty ||
    n is Element && n.localName == 'br';

Node? _next(Node node, {bool skipSpaces = false}) {
  final siblings = node.parentNode?.nodes;
  if (siblings == null) return null;
  for (var i = siblings.indexOf(node) + 1; i < siblings.length; i++) {
    final n = siblings[i];
    if (!skipSpaces || n is Element || (n.text ?? '').trim().isNotEmpty) return n;
  }
  return null;
}

void _replaceBreaks(Element body) {
  for (final br in body.getElementsByTagName('br')) {
    if (br.parent == null) continue;
    var replaced = false;
    while (true) {
      final next = _next(br, skipSpaces: true);
      if (next is! Element || next.localName != 'br') break;
      next.remove();
      replaced = true;
    }
    if (!replaced) continue;
    final p = Element.tag('p');
    br.replaceWith(p);
    for (var n = _next(p); n != null && _phrasing(n); n = _next(p)) {
      if (n is Element && n.localName == 'br') {
        final next = _next(n, skipSpaces: true);
        if (next is Element && next.localName == 'br') break;
      }
      p.append(n);
    }
    while (p.nodes.isNotEmpty && _space(p.nodes.last)) {
      p.nodes.last.remove();
    }
    if (p.parent?.localName == 'p') _retag(p.parent!, tag: 'div');
  }
}

// Convert consecutive inline runs together so links and emphasis stay in context.
Element _paragraphs(Element div) {
  final children = div.nodes.toList();
  for (var i = 0; i < children.length;) {
    if (!_phrasing(children[i])) {
      i++;
      continue;
    }
    var start = i;
    while (i < children.length && _phrasing(children[i])) {
      i++;
    }
    var end = i;
    while (start < end && _space(children[start])) {
      children[start++].remove();
    }
    while (end > start && _space(children[end - 1])) {
      children[--end].remove();
    }
    if (end > start) {
      final p = Element.tag('p')..nodes.addAll(children.sublist(start, end));
      div.insertBefore(p, i < children.length ? children[i] : null);
    }
  }
  if (_single(div, tag: 'p') && _linkDensity(div) < 0.25) {
    final p = div.children.first;
    div.replaceWith(p);
    return p;
  }
  if (!div.nodes.whereType<Element>().any((c) => patterns.blocks.contains(c.localName)) &&
      !div.getElementsByTagName('*').any((c) => patterns.blocks.contains(c.localName))) {
    return _retag(div, tag: 'p');
  }
  return div;
}

final _imageUrl = RegExp(r'\.(jpg|jpeg|png|webp)', caseSensitive: false);
const _sources = {'src', 'srcset', 'data-src', 'data-srcset'};

Element? _singleImage(Element? e) {
  while (e != null && e.localName != 'img') {
    if (e.children.length != 1 || e.text.trim().isNotEmpty) return null;
    e = e.children.first;
  }
  return e;
}

void _unwrapImages(Document doc) {
  for (final image in doc.getElementsByTagName('img')) {
    if (!image.attributes.entries.any((a) =>
        _sources.contains(a.key) || _imageUrl.hasMatch(a.value))) {
      image.remove();
    }
  }
  for (final noscript in doc.getElementsByTagName('noscript')) {
    final previous = noscript.previousElementSibling;
    final old = _singleImage(previous);
    if (old == null) continue;
    // package:html parses noscript as raw text even without a scripting engine.
    if (noscript.children.isEmpty && noscript.text.contains('<')) {
      final fragment = html_parser.parseFragment(noscript.text);
      noscript.nodes.clear();
      fragment.reparentChildren(noscript);
    }
    final image = _singleImage(noscript);
    if (image == null) continue;
    for (final attr in old.attributes.entries) {
      final name = attr.key;
      final value = attr.value;
      if (value.isEmpty || image.attributes[name] == value) continue;
      if (name == 'src' || name == 'srcset' || _imageUrl.hasMatch(value)) {
        image.attributes[image.attributes.containsKey(name) ? 'data-old-$name' : name] = value;
      }
    }
    previous!.replaceWith(noscript.children.first);
  }
}

Uri? _baseUri(Document doc, {required Uri? documentUri}) {
  final href = doc.querySelector('base[href]')?.attributes['href'];
  if (href == null) return documentUri;
  final base = Uri.tryParse(href.trim());
  if (base == null || base.isScheme('data') || base.isScheme('javascript')) {
    return documentUri;
  }
  return documentUri?.resolveUri(base) ?? (base.hasScheme ? base : null);
}
