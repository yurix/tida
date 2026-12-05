import 'package:flutter_test/flutter_test.dart';
import 'package:tida/features/scanner/analysis.dart';

void main() {
  test('identifica capturas e GIFs', () {
    expect(classify('Screenshot_1.png', '', ''), 'Screenshots');
    expect(classify('a', '', 'image/gif'), 'GIFs');
  });
  test('distância de Hamming', () => expect(distance('0001', '0002'), 2));
  test('prioriza cópia protegida', () {
    final g = groups([
      {'sha': 'abc', 'protected': false, 'pixels': 200, 'size': 20},
      {'sha': 'abc', 'protected': true, 'pixels': 100, 'size': 10},
    ]).single;
    expect(g.first['protected'], true);
    expect(sizeOf(g.skip(1)), 20);
  });
}
