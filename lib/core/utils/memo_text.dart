/// 구글 캘린더 메모를 화면에 보일 글로 바꾼다.
/// 캘린더에서 서식을 넣거나 붙여 넣은 메모는 HTML 로 내려오므로, 태그는 걷어내고 줄바꿈·목록·링크 주소는 살린다.
String memoToPlainText(String raw) {
  RegExp tag(String pattern) => RegExp(pattern, caseSensitive: false, dotAll: true);

  var s = raw.replaceAll('\r\n', '\n');
  s = s.replaceAll(tag(r'<(style|script)\b[^>]*>.*?</\1\s*>|<!--.*?-->'), '');
  // 링크 글자와 주소가 다르면 주소도 함께 적는다
  s = s.replaceAllMapped(tag(r'''<a\b[^>]*?href\s*=\s*(["'])(.*?)\1[^>]*>(.*?)</a\s*>'''), (m) {
    final url = m[2]!.trim();
    final label = m[3]!.replaceAll(_anyTag, '').trim();
    if (label.isEmpty || label == url) return url;
    return '$label ($url)';
  });
  s = s.replaceAll(tag(r'<br\s*/?>|</(p|div|li|tr|h[1-6]|ul|ol|table|blockquote)\s*>'), '\n');
  // 여는 블록 태그 앞에 글이 있으면 줄을 바꾼다
  s = s.replaceAllMapped(tag(r'([^\n])<(p|div|ul|ol|table|h[1-6]|blockquote)\b[^>]*>'), (m) => '${m[1]}\n');
  s = s.replaceAll(tag(r'<li\b[^>]*>'), '• ');
  s = s.replaceAll(_anyTag, '');
  s = s.replaceAllMapped(tag(r'&(#x[0-9a-f]+|#\d+|[a-z]+);'), (m) => _entity(m[1]!) ?? m[0]!);
  return s
      .split('\n')
      .map((line) => line.replaceAll('\u00A0', ' ').trimRight())
      .join('\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

/// 영문자로 시작하는 것만 태그로 본다. "3 < 5"나 "<회사명>" 같은 글은 그대로 둔다
final _anyTag = RegExp(r'</?[a-zA-Z][^<>]*>');

String? _entity(String name) {
  if (name.startsWith('#')) {
    final hex = name[1].toLowerCase() == 'x';
    final code = int.tryParse(name.substring(hex ? 2 : 1), radix: hex ? 16 : 10);
    return code == null || code == 0 || code > 0x10FFFF ? null : String.fromCharCode(code);
  }
  return const {
    'nbsp': ' ', 'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'",
    'middot': '·', 'bull': '•', 'hellip': '…', 'ndash': '–', 'mdash': '—',
    'lsquo': '‘', 'rsquo': '’', 'ldquo': '“', 'rdquo': '”',
  }[name.toLowerCase()];
}
