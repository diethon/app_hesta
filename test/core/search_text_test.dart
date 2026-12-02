import 'package:flutter_test/flutter_test.dart';
import 'package:syna/core/utils/search_text.dart';

void main() {
  test('foldForSearch ignores case, accents and decomposed marks', () {
    expect(foldForSearch('Chào buổi sáng'), 'chao buoi sang');
    expect(foldForSearch('  Đèn   PHÒNG khách '), 'den phong khach');
    // "chào" typed as base letters + combining grave accent (NFD).
    expect(foldForSearch('chào'), 'chao');
    expect(
      foldForSearch('Chào buổi sáng').contains(foldForSearch('buổi')),
      isTrue,
    );
  });
}
