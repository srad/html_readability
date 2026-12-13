// Adapted for Dart from Mozilla Readability (ab4027a), Apache-2.0.
// Copyright (c) 2010 Arc90 Inc and 2010-2026 Mozilla and Contributors.
// See NOTICE and LICENSE-APACHE.

part of 'readability.dart';

const _presentation = {
  'align', 'background', 'bgcolor', 'border', 'cellpadding', 'cellspacing',
  'frame', 'hspace', 'rules', 'style', 'valign', 'vspace',
};
const _dropSize = {'table', 'th', 'td', 'hr', 'pre'};
final _leadingInt = RegExp(r'^\s*([+-]?\d+)');
final _base64 = RegExp(r'^data:\s*([^\s;,]+)\s*;\s*base64\s*,', caseSensitive: false);
final _imageSet = RegExp(r'\.(jpg|jpeg|png|webp)\s+\d');
final _imageFile = RegExp(r'^\s*\S+\.(jpg|jpeg|png|webp)\S*\s*$');
final _srcset = RegExp(r'(\S+)(\s+[\d.]+[xw])?(\s*(?:,|$))');
final _urlControls = RegExp(r'[\t\n\r]');
final _scheme = RegExp(r'^[a-zA-Z][a-zA-Z\d+.-]*:');
final _colonInPath = RegExp(r'^[^/?#]*:');
final _fileDrive = RegExp(r'^(file:/+[a-zA-Z])\|', caseSensitive: false);
final _escape = RegExp(r'%([a-fA-F0-9]{2})');
final _escapedPercent = RegExp(r'%25([a-fA-F0-9]{2})');
final _encodedDot = RegExp(r'%2e', caseSensitive: false);
final _pathEnd = RegExp(r'[?#]');
final _dotSegment = RegExp(r'(^|/)((?:\.|%2[eE]){1,2})(?=/|$)');

void _removeStyles(Element root) {
  final pending = [root];
  while (pending.isNotEmpty) {
    final node = pending.removeLast();
    if (node.localName == 'svg') continue;
    final size = _dropSize.contains(node.localName);
    node.attributes.removeWhere((key, _) => _presentation.contains(key) ||
        size && (key == 'width' || key == 'height'));
    pending.addAll(node.nodes.whereType<Element>());
  }
}

bool _dataTable(Element table) {
  final attrs = table.attributes;
  if (attrs['role'] == 'presentation' || attrs['datatable'] == '0') return false;
  if ((attrs['summary'] ?? '').isNotEmpty ||
      table.querySelector('caption')?.nodes.isNotEmpty == true ||
      table.querySelector('col, colgroup, tfoot, thead, th') != null) return true;
  if (table.querySelector('table') != null) return false;
  int span(String? value) {
    // Like parseInt, read leading digits and ignore what follows.
    final digits = _leadingInt.firstMatch(value ?? '')?[1];
    final n = digits == null ? null : int.tryParse(digits);
    return n == null || n == 0 ? 1 : n;
  }
  var rows = 0, columns = 0;
  for (final row in table.getElementsByTagName('tr')) {
    rows += span(row.attributes['rowspan']);
    var width = 0;
    for (final cell in row.getElementsByTagName('td')) {
      width += span(cell.attributes['colspan']);
    }
    columns = math.max(columns, width);
  }
  return rows != 1 && columns != 1 &&
      (rows >= 10 || columns > 4 || rows * columns > 10);
}

void _lazyImages(Element root) {
  for (final node in _tags(root, names: const {'img', 'picture', 'figure'})) {
    final attrs = node.attributes;
    final src = attrs['src'] ?? '';
    final match = _base64.firstMatch(src);
    if (match != null) {
      if (match[1] == 'image/svg+xml') continue;
      if (src.length - match.end < 133 && attrs.entries.any((a) =>
          a.key != 'src' && _imageUrl.hasMatch(a.value))) attrs.remove('src');
    }
    final set = attrs['srcset'];
    if (((attrs['src'] ?? '').isNotEmpty ||
        set != null && set.isNotEmpty && set != 'null') &&
        !node.className.toLowerCase().contains('lazy')) continue;
    for (final attr in attrs.entries.toList()) {
      if (const {'src', 'srcset', 'alt'}.contains(attr.key)) continue;
      final value = attr.value;
      final key = _imageSet.hasMatch(value) ? 'srcset' :
          _imageFile.hasMatch(value) ? 'src' : null;
      if (key == null) continue;
      if (node.localName != 'figure') {
        attrs[key] = value;
      } else if (node.querySelector('img, picture') == null) {
        node.append(Element.tag('img')..attributes[key] = value);
      }
    }
  }
}

extension _Cleaning on _Attempt {
  bool _video(Element e) {
    final allowed = options.allowedVideoRegex ?? patterns.videos;
    return e.attributes.values.any(allowed.hasMatch) ||
        e.localName == 'object' && allowed.hasMatch(e.innerHtml);
  }

  void _clean(Element root) {
    _removeStyles(root);
    dataTables.addAll(root.getElementsByTagName('table').where(_dataTable));
    _cleanMediaAndForms(root);
    for (final e in _tags(root, names: const {'h1', 'h2'})) {
      if (_weight(e) < 0) e.remove();
    }
    for (final tag in ['table', 'ul', 'div']) {
      _prune(root, tag: tag);
    }
    for (final h in root.getElementsByTagName('h1')) {
      _retag(h, tag: 'h2');
    }
    for (final p in root.getElementsByTagName('p')) {
      if (p.text.trim().isEmpty && p.querySelector('img,embed,object,iframe') == null) {
        p.remove();
      }
    }
    for (final br in root.getElementsByTagName('br')) {
      final next = _next(br, skipSpaces: true);
      if (next is Element && next.localName == 'p') br.remove();
    }
    for (final table in root.getElementsByTagName('table')) {
      final rows = _single(table, tag: 'tbody') ? table.children.first : table;
      if (!_single(rows, tag: 'tr')) continue;
      final row = rows.children.first;
      if (!_single(row, tag: 'td')) continue;
      final cell = row.children.first;
      table.replaceWith(_retag(cell, tag: cell.nodes.every(_phrasing) ? 'p' : 'div'));
    }
  }

  void _cleanMediaAndForms(Element root) {
    _lazyImages(root);
    _prune(root, tag: 'form');
    _prune(root, tag: 'fieldset');
    for (final e in _tags(root, names: const {'object', 'embed', 'footer', 'link', 'aside'})) {
      if ((e.localName == 'object' || e.localName == 'embed') && _video(e)) continue;
      e.remove();
    }
    for (final child in root.nodes.whereType<Element>()) {
      for (final e in child.getElementsByTagName('*')) {
        if ((e.className.isNotEmpty || e.id.isNotEmpty) &&
            patterns.shareElements.hasMatch(e.className + ' ' + e.id) &&
            e.text.length < 500) e.remove();
      }
    }
    for (final e in _tags(root, names: const {'iframe', 'input', 'textarea', 'select', 'button'})) {
      if (e.localName != 'iframe' || !_video(e)) e.remove();
    }
  }

  void _prune(Element root, {required String tag}) {
    if (!conditional) return;
    final contents = <Element, Element>{};
    // Descendants are visited first, so a subtree's text cannot change once
    // an ancestor has read it. A wrapper whose other nodes are whitespace has
    // the same trimmed, collapsed text as its only element child.
    final sources = <Element, Element>{};
    final texts = <Element, String>{};
    String text(Element e) {
      final source = sources[e] ?? e;
      return texts[source] ??= _inner(source);
    }
    for (final e in root.getElementsByTagName(tag).reversed) {
      final children = e.children;
      if (children.length == 1 &&
          e.nodes.every((n) => n is Element || n is Text && n.text.trim().isEmpty)) {
        sources[e] = sources[children.first] ?? children.first;
      }
      if (dataTables.contains(e) || _inside(e, tag: 'code') ||
          dataTables.isNotEmpty && (_ancestors(e).any(dataTables.contains) ||
              e.getElementsByTagName('table').any(dataTables.contains))) continue;
      // Transparent wrappers share all descendant counts and text. Keep the
      // actual wrapper for its class weight and figure/list context.
      final only = e.nodes.length == 1 ? e.nodes.first : null;
      final content = only is Element && only.localName == 'div'
          ? contents[only] ?? only : e;
      if (content != e) contents[e] = content;
      final weight = _weight(e);
      if (weight < 0 || _suspicious(e, content: content, weight: weight, textOf: text)) {
        e.remove();
      }
    }
  }

  bool _suspicious(Element e, {required Element content, required double weight,
      required String Function(Element) textOf}) {
    final text = textOf(content);
    // Stop at the tenth comma instead of counting every one at each level.
    var commas = 0;
    for (var i = text.indexOf(','); i >= 0 && commas < 10; i = text.indexOf(',', i + 1)) {
      commas++;
    }
    if (commas >= 10) return false;
    // Scan descendants once. The text-density check only distinguishes zero
    // from nonzero, so avoid summing the same prose at every nesting level.
    var images = 0, items = 0, paragraphs = 0, inputs = 0, embeds = 0;
    var listLength = 0, headingLength = 0;
    var hasProse = content != e && text.isNotEmpty;
    for (final child in content.getElementsByTagName('*')) {
      final tag = child.localName;
      switch (tag) {
        case 'p': paragraphs++;
        case 'img': images++;
        case 'li': items++;
        case 'input': inputs++;
        case 'ul':
        case 'ol':
          listLength += _inner(child).length;
        case 'object':
        case 'embed':
        case 'iframe':
          if (_video(child)) return false;
          embeds++;
      }
      if (_headings.contains(tag)) headingLength += _inner(child).length;
      if (!hasProse && text.isNotEmpty &&
          (patterns.blocks.contains(tag) || const {'span', 'li', 'td'}.contains(tag))) {
        hasProse = textOf(child).isNotEmpty;
      }
    }
    if (patterns.adOrLoading.hasMatch(text)) return true;
    final list = e.localName == 'ul' || listLength > 0.9 * text.length;
    final figure = _inside(e, tag: 'figure');
    final links = _linkDensity(content, text: text);
    final remove = !figure && images > 1 && paragraphs / images < 0.5 ||
        !list && items - 100 > paragraphs ||
        inputs > paragraphs ~/ 3 ||
        !list && !figure && text.length < 25 && (images == 0 || images > 2) &&
            links > 0 && headingLength < 0.9 * text.length ||
        !list && weight < 25 && links > 0.2 + options.linkDensityModifier ||
        weight >= 25 && links > 0.5 + options.linkDensityModifier ||
        embeds == 1 && text.length < 75 || embeds > 1 ||
        images == 0 && !hasProse;
    if (list && remove && images == items &&
        e.nodes.whereType<Element>().every((child) => child.children.length <= 1)) return false;
    return remove;
  }
}

extension _Output on _Reader {
  void _postProcess(Element root, {required Uri? baseUri}) {
    String resolve(String url) {
      if (url.startsWith('#') && baseUri == documentUri) return url;
      var value = url.trim().replaceAll(_urlControls, '');
      value = value.replaceFirstMapped(_fileDrive, (m) => m[1]! + ':');
      // A colon after an invalid scheme prefix belongs to the relative path.
      if (_colonInPath.hasMatch(value) && !_scheme.hasMatch(value)) value = './$value';
      if (_encodedDot.hasMatch(value)) {
        final end = _pathEnd.firstMatch(value)?.start ?? value.length;
        final path = value.substring(0, end).replaceAllMapped(_dotSegment,
            (m) => m[0]!.replaceAll(_encodedDot, '.'));
        value = path + value.substring(end);
      }
      // Uri canonicalizes percent-encoded unreserved characters. Browser URLs
      // retain these escapes, including their original case.
      value = value.replaceAllMapped(_escape, (m) => '%25' + m[1]!);
      final uri = Uri.tryParse(value);
      if (uri == null) return url;
      if (baseUri == null && !uri.hasScheme) return url;
      try {
        var target = baseUri?.resolveUri(uri) ?? uri;
        if (target.path.isEmpty && target.hasAuthority &&
            (target.isScheme('http') || target.isScheme('https'))) {
          target = target.replace(path: '/');
        }
        return target.toString().replaceAllMapped(_escapedPercent, (m) => '%' + m[1]!);
      } on FormatException {
        return url;
      }
    }

    for (final a in root.getElementsByTagName('a')) {
      final href = a.attributes['href'];
      if (href == null || href.isEmpty) continue;
      if (href.startsWith('javascript:')) {
        if (a.nodes.length == 1 && a.nodes.first is Text) {
          a.replaceWith(a.nodes.first);
        } else {
          final span = Element.tag('span');
          a.reparentChildren(span);
          a.replaceWith(span);
        }
      } else {
        a.attributes['href'] = resolve(href);
      }
    }
    for (final media in _tags(root, names: const {'img', 'picture', 'figure', 'video', 'audio', 'source'})) {
      for (final key in ['src', 'poster', 'srcset']) {
        final value = media.attributes[key];
        if (value == null || value.isEmpty) continue;
        media.attributes[key] = key != 'srcset' ? resolve(value) :
            value.replaceAllMapped(_srcset, (m) => resolve(m[1]!) + (m[2] ?? '') + m[3]!);
      }
    }
    final preserve = {'page', ...options.classesToPreserve};
    final content = _ContentCheck();
    final stack = root.nodes.reversed.whereType<Element>().toList();
    while (stack.isNotEmpty) {
      final e = stack.removeLast();
      if ((e.localName == 'div' || e.localName == 'section') &&
          !e.id.startsWith('readability')) {
        if (content.empty(e)) {
          e.remove();
          continue;
        }
        if (_single(e, tag: 'div') || _single(e, tag: 'section')) {
          final child = e.children.first..attributes.addAll(e.attributes);
          e.replaceWith(child);
          stack.add(child);
          continue;
        }
      }
      if (!options.keepClasses && e.attributes.containsKey('class')) {
        final kept = e.className.split(_whitespace).where(preserve.contains).join(' ');
        if (kept.isEmpty) {
          e.attributes.remove('class');
        } else {
          e.className = kept;
        }
      }
      stack.addAll(e.nodes.reversed.whereType<Element>());
    }
  }
}
