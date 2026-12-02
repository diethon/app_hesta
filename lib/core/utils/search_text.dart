const _withMarks =
    'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
const _withoutMarks =
    'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
// Android keyboards may send decomposed text: a base letter plus combining marks.
final _combiningMarks = RegExp(r'[\u0300-\u036f]');
final _spaces = RegExp(r'\s+');

/// Lowercase, accent-free form of [text] so "chao" and "Chào" match.
String foldForSearch(String text) {
  final buffer = StringBuffer();
  for (final ch
      in text.toLowerCase().replaceAll(_combiningMarks, '').split('')) {
    final i = _withMarks.indexOf(ch);
    buffer.write(i < 0 ? ch : _withoutMarks[i]);
  }
  return buffer.toString().trim().replaceAll(_spaces, ' ');
}
