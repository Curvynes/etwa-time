/// Converts HTML fragments from Moodle course descriptions and announcements into readable plain text.
abstract final class HTMLTextCleaner {
  static final List<(RegExp, String)> _blockReplacements = [
    (RegExp(r'<br\s*/?>', caseSensitive: false), '\n'),
    (RegExp(r'</p>', caseSensitive: false), '\n\n'),
    (RegExp(r'</div>', caseSensitive: false), '\n'),
    (RegExp(r'</li>', caseSensitive: false), '\n'),
    (RegExp(r'<li[^>]*>', caseSensitive: false), '• '),
    (RegExp(r'</h[1-6]>', caseSensitive: false), '\n\n'),
  ];

  static final RegExp _tagRegex = RegExp(r'<[^>]+>');
  static final RegExp _numericEntityRegex = RegExp(r'&#(x?[0-9A-Fa-f]+);');

  static const Map<String, String> _namedEntities = {
    '&nbsp;': ' ',
    '&amp;': '&',
    '&lt;': '<',
    '&gt;': '>',
    '&quot;': '"',
    '&#39;': "'",
    '&apos;': "'",
    '&auml;': 'ä',
    '&ouml;': 'ö',
    '&uuml;': 'ü',
    '&Auml;': 'Ä',
    '&Ouml;': 'Ö',
    '&Uuml;': 'Ü',
    '&szlig;': 'ß',
    '&ndash;': '–',
    '&mdash;': '—',
    '&hellip;': '…',
  };

  static String plainText(String? html) {
    if (html == null || html.isEmpty) return '';

    var text = html;
    for (final (pattern, replacement) in _blockReplacements) {
      text = text.replaceAll(pattern, replacement);
    }

    // Strip remaining HTML tags cleanly.
    text = text.replaceAll(_tagRegex, '');

    // Decode common named and numeric HTML entities.
    _namedEntities.forEach((entity, decoded) {
      text = text.replaceAll(entity, decoded);
    });

    text = _decodeNumericEntities(text);

    // Collapse excessive blank lines and trailing whitespace.
    final lines = text
        .split(RegExp(r'\r\n|\r|\n'))
        .map((line) => line.trim())
        .toList();

    final collapsed = <String>[];
    var previousWasBlank = false;
    for (final line in lines) {
      if (line.isEmpty) {
        if (!previousWasBlank && collapsed.isNotEmpty) {
          collapsed.add('');
        }
        previousWasBlank = true;
      } else {
        collapsed.add(line);
        previousWasBlank = false;
      }
    }

    return collapsed.join('\n').trim();
  }

  static String _decodeNumericEntities(String text) {
    return text.replaceAllMapped(_numericEntityRegex, (match) {
      final code = match.group(1);
      if (code == null || code.isEmpty) return match.group(0)!;
      final int? scalarValue;
      if (code.toLowerCase().startsWith('x')) {
        scalarValue = int.tryParse(code.substring(1), radix: 16);
      } else {
        scalarValue = int.tryParse(code, radix: 10);
      }
      if (scalarValue != null &&
          scalarValue >= 0 &&
          scalarValue <= 0x10FFFF &&
          (scalarValue < 0xD800 || scalarValue > 0xDFFF)) {
        return String.fromCharCode(scalarValue);
      }
      return match.group(0)!;
    });
  }
}
