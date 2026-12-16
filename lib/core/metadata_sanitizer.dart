class MetadataSanitizer {
  const MetadataSanitizer._();

  static String plainText(String input) {
    var value = input
        .replaceAllMapped(
          RegExp(
            r'''<a\b[^>]*\bhref\s*=\s*["']([^"']+)["'][^>]*>([\s\S]*?)</a>''',
            caseSensitive: false,
          ),
          (match) {
            final label = match.group(2)!.replaceAll(RegExp(r'<[^>]*>'), ' ');
            final url = safeHttpUrl(match.group(1)!);
            if (url.isEmpty || label.contains(url)) return label;
            return '$label ($url)';
          },
        )
        .replaceAll(
          RegExp(r'<(script|style)[^>]*>[\s\S]*?</\1>', caseSensitive: false),
          ' ',
        )
        .replaceAll(RegExp(r'<\s*br\s*/?\s*>', caseSensitive: false), '\n')
        .replaceAll(
          RegExp(r'</\s*(p|div|li|h[1-6])\s*>', caseSensitive: false),
          '\n',
        )
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll(RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F]'), '');
    value = decodeEntities(value);
    return value
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
        .where((line) => line.isNotEmpty)
        .join('\n')
        .trim();
  }

  static const _namedEntities = {
    'amp': '&',
    'lt': '<',
    'gt': '>',
    'quot': '"',
    'apos': "'",
    'nbsp': ' ',
    'rsquo': '\u2019',
    'lsquo': '\u2018',
    'rdquo': '\u201D',
    'ldquo': '\u201C',
    'mdash': '\u2014',
    'ndash': '\u2013',
    'hellip': '\u2026',
    'bull': '\u2022',
    'middot': '\u00B7',
    'copy': '\u00A9',
    'reg': '\u00AE',
    'trade': '\u2122',
    'deg': '\u00B0',
    'times': '\u00D7',
    'eacute': '\u00E9',
    'egrave': '\u00E8',
    'aacute': '\u00E1',
    'iacute': '\u00ED',
    'oacute': '\u00F3',
    'uacute': '\u00FA',
    'ntilde': '\u00F1',
    'uuml': '\u00FC',
    'ouml': '\u00F6',
    'auml': '\u00E4',
    'ccedil': '\u00E7',
    'euro': '\u20AC',
    'pound': '\u00A3',
  };

  /// Decodes HTML entities in one pass, so "&amp;lt;" becomes "&lt;" (as
  /// written) rather than "<". Unknown names are left as they are.
  static String decodeEntities(String value) => value.replaceAllMapped(
    RegExp(r'&(#[xX][0-9a-fA-F]+|#[0-9]+|[a-zA-Z][a-zA-Z0-9]*);'),
    (match) {
      final body = match.group(1)!;
      if (body.startsWith('#')) {
        final hex = body.length > 1 && (body[1] == 'x' || body[1] == 'X');
        final code = int.tryParse(
          body.substring(hex ? 2 : 1),
          radix: hex ? 16 : 10,
        );
        return code == null || code == 0 || code > 0x10ffff
            ? ''
            : String.fromCharCode(code);
      }
      return _namedEntities[body.toLowerCase()] ?? match.group(0)!;
    },
  );

  static Uri? safeHttpUri(String input) {
    final uri = Uri.tryParse(input.trim());
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        (uri.scheme != 'https' && uri.scheme != 'http')) {
      return null;
    }
    return uri;
  }

  static String safeHttpUrl(String input) =>
      safeHttpUri(input)?.toString() ?? '';
}
