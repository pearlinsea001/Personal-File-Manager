import 'package:flutter_test/flutter_test.dart';
import 'package:personal_file_manager/main.dart';
import 'package:personal_file_manager/types.dart';

void main() {
  test('sizes and types', () {
    expect(sizeText(2048), '2.0 KB');
    expect(typeOf('a.PDF'), 'Documents');
    expect(typeOf('a.xyz'), 'Other');
  });
}
