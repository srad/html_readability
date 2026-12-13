// Extraction benchmark. Run from the package root:
//   dart run benchmark/extract_benchmark.dart [workload-substring ...]
// Results are medians over timed samples after warmup; they vary by machine.

import 'dart:io';

import 'package:html_readability/html_readability.dart';

const _sentence = 'Readable prose keeps going, with commas, clauses and detail, '
    'so that the scorer has something to count. ';

String _page(String body) =>
    '<html><head><title>Benchmark</title></head><body>$body</body></html>';

String _text({required bool long}) => long
    ? List.filled(12, '<p>${_sentence * 3}</p>').join()
    : '<p>A short article. It has two sentences.</p>';

/// [depth] nested divs around the article text. [indent] puts whitespace
/// between wrappers, as hand-written or pretty-printed markup does.
String nestedDivs({required int depth, required bool long, required bool indent}) {
  final gap = indent ? '\n  ' : '';
  return _page('${'<div>$gap' * depth}${_text(long: long)}${'$gap</div>' * depth}');
}

/// Blocks hidden below inline wrappers, so a div has no direct block child.
String inlineWrappedBlocks({required int count}) => _page(List.generate(count,
    (i) => '<div><span><em><div><p>Item $i. ${_sentence * 2}</p></div></em></span></div>')
    .join('\n'));

/// Many short siblings under one container.
String wideSiblings({required int count}) => _page('<div class="content">'
    '${List.generate(count, (i) => '<p>Paragraph $i. $_sentence</p>').join('\n')}</div>');

/// Textless wrapper chains next to a small article.
String emptyWrappers({required int depth, required int count}) => _page(
    List.filled(count, '${'<div> ' * depth}<br>${' </div>' * depth}').join() +
        _text(long: false));

String _fixture(String name) =>
    File('test/test-pages/$name/source.html').readAsStringSync().replaceAll('\r\n', '\n');

/// Named inputs, shared with comparison scripts.
Map<String, String> workloads() => {
      'fixture-001': _fixture('001'),
      'fixture-yahoo-2': _fixture('yahoo-2'),
      for (final depth in [50, 100, 300, 600])
        for (final long in [false, true])
          for (final indent in [false, true])
            'nested-$depth-${long ? 'long' : 'short'}-${indent ? 'indented' : 'compact'}':
                nestedDivs(depth: depth, long: long, indent: indent),
      'inline-wrapped-200': inlineWrappedBlocks(count: 200),
      'wide-1000': wideSiblings(count: 1000),
      'empty-wrappers-50x20': emptyWrappers(depth: 50, count: 20),
    };

/// Median and interquartile range in microseconds per call.
({double median, double iqr}) measure(void Function() run,
    {int warmups = 5, int samples = 15}) {
  for (var i = 0; i < warmups; i++) {
    run();
  }
  // Batch fast calls so each sample lasts at least about 20 ms.
  final probe = Stopwatch()..start();
  run();
  final batch = (20000 / (probe.elapsedMicroseconds + 1)).ceil().clamp(1, 1000);
  final times = <double>[];
  for (var i = 0; i < samples; i++) {
    final watch = Stopwatch()..start();
    for (var j = 0; j < batch; j++) {
      run();
    }
    times.add(watch.elapsedMicroseconds / batch);
  }
  times.sort();
  double at(double q) => times[((times.length - 1) * q).round()];
  return (median: at(0.5), iqr: at(0.75) - at(0.25));
}

void main(List<String> filters) {
  final inputs = workloads();
  for (final MapEntry(key: name, value: html) in inputs.entries) {
    if (filters.isNotEmpty && !filters.any(name.contains)) continue;
    final result = measure(() => readability(html));
    print('${name.padRight(34)} '
        '${(result.median / 1000).toStringAsFixed(3).padLeft(10)} ms '
        '± ${(result.iqr / 1000).toStringAsFixed(3)} (IQR)');
  }
}
