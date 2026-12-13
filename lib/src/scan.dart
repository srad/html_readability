// Adapted for Dart from Mozilla Readability (ab4027a), Apache-2.0.
// Copyright (c) 2010 Arc90 Inc and 2010-2026 Mozilla and Contributors.
// See NOTICE and LICENSE-APACHE.

// Linear-time equivalents of Mozilla patterns that backtrack quadratically
// on crafted attribute values. Tests compare them with the original patterns.

/// Code units matched by `RegExp(r'\s')`, which follows JavaScript and
/// excludes U+0085 even though `String.trim` removes it.
bool isRegExpSpace(int c) =>
    c == 0x20 || c >= 0x09 && c <= 0x0d ||
    c >= 0xa0 && (c == 0xa0 || c == 0x1680 || c >= 0x2000 && c <= 0x200a ||
        c == 0x2028 || c == 0x2029 || c == 0x202f || c == 0x205f ||
        c == 0x3000 || c == 0xfeff);

final _imageExtension = RegExp(r'\.(jpg|jpeg|png|webp)');

/// Same as `RegExp(r'^\s*\S+\.(jpg|jpeg|png|webp)\S*\s*$').hasMatch(value)`.
bool isImageFile(String value) {
  var start = 0, end = value.length;
  while (start < end && isRegExpSpace(value.codeUnitAt(start))) {
    start++;
  }
  while (end > start && isRegExpSpace(value.codeUnitAt(end - 1))) {
    end--;
  }
  for (var i = start; i < end; i++) {
    if (isRegExpSpace(value.codeUnitAt(i))) return false;
  }
  // At least one non-space character must precede the extension.
  return start + 1 < end &&
      _imageExtension.allMatches(value.substring(start + 1, end)).isNotEmpty;
}

/// Same as replacing every match of
/// `RegExp(r'(\S+)(\s+[\d.]+[xw])?(\s*(?:,|$))')` in [value] with
/// `url(group 1) + (group 2 ?? '') + group 3`.
String mapSrcset(String value, {required String Function(String) url}) {
  final n = value.length;
  bool space(int i) => isRegExpSpace(value.codeUnitAt(i));
  int skipSpaces(int i) {
    while (i < n && space(i)) {
      i++;
    }
    return i;
  }

  final out = StringBuffer();
  var p = 0;
  while (p < n) {
    if (space(p)) {
      out.writeCharCode(value.codeUnitAt(p++));
      continue;
    }
    var e = p;
    while (e < n && !space(e)) {
      e++;
    }
    // Group 2: all of the following spaces, digits and dots, then x or w.
    // Group 3 must then reach a comma or the end.
    final w = skipSpaces(e);
    if (w > e) {
      var d = w;
      while (d < n && (value.codeUnitAt(d) == 0x2e ||
          value.codeUnitAt(d) >= 0x30 && value.codeUnitAt(d) <= 0x39)) {
        d++;
      }
      if (d > w && d < n && (value.codeUnitAt(d) == 0x78 || value.codeUnitAt(d) == 0x77)) {
        final t = skipSpaces(d + 1);
        if (t == n || value.codeUnitAt(t) == 0x2c) {
          final end = t == n ? n : t + 1;
          out..write(url(value.substring(p, e)))..write(value.substring(e, end));
          p = end;
          continue;
        }
      }
    }
    // Group 3 without a descriptor.
    if (w == n || value.codeUnitAt(w) == 0x2c) {
      final end = w == n ? n : w + 1;
      out..write(url(value.substring(p, e)))..write(value.substring(e, end));
      p = end;
      continue;
    }
    // Backtracking ends group 1 before the last comma inside the run.
    final comma = value.lastIndexOf(',', e - 1);
    if (comma > p) {
      out..write(url(value.substring(p, comma)))..write(',');
      p = comma + 1;
      continue;
    }
    // No match can start anywhere in this run.
    out.write(value.substring(p, e));
    p = e;
  }
  return out.toString();
}

/// Meta `property` keys. Mozilla's leading `\s*` only adds whitespace that
/// callers remove, but it makes failed searches quadratic.
final metaProperty = RegExp(
  r'(article|dc|dcterm|og|twitter)\s*:\s*(author|creator|description|published_time|title|site_name)\s*',
  caseSensitive: false,
);
