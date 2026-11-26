import 'dart:convert';
import 'dart:typed_data';

import '../../domain/domain.dart';
import '../networking/http_client.dart';

enum ICSFeedErrorKind {
  invalidHTTPSURL,
  emptyFeed,
}

class ICSFeedError implements Exception {
  const ICSFeedError._(this.kind);

  const ICSFeedError.invalidHTTPSURL() : this._(ICSFeedErrorKind.invalidHTTPSURL);
  const ICSFeedError.emptyFeed() : this._(ICSFeedErrorKind.emptyFeed);

  final ICSFeedErrorKind kind;

  String get errorDescription {
    switch (kind) {
      case ICSFeedErrorKind.invalidHTTPSURL:
        return 'Please enter a valid HTTPS timetable feed URL (.ics).';
      case ICSFeedErrorKind.emptyFeed:
        return 'The timetable feed returned no readable calendar data.';
    }
  }

  @override
  String toString() => errorDescription;
}

/// Fetches and parses an optional student-configured `.ics` timetable feed (e.g. from school/Gibb/Outlook).
class ICSFeedService {
  ICSFeedService({required HttpClient httpClient}) : _httpClient = httpClient;

  final HttpClient _httpClient;

  Future<List<ICSEvent>> fetchEvents(String rawURLString) async {
    final trimmed = rawURLString.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        uri.scheme.toLowerCase() != 'https' ||
        uri.host.isEmpty) {
      throw const ICSFeedError.invalidHTTPSURL();
    }

    final bytes = await _httpClient.getData(
      uri,
      headers: const {'Accept': 'text/calendar, text/plain, */*'},
      defaultAccept: 'text/calendar, text/plain, */*',
    );

    final rawContent = _decodeICSBytes(bytes);
    if (rawContent == null) {
      throw const ICSFeedError.emptyFeed();
    }

    final content =
        rawContent.startsWith('\uFEFF') ? rawContent.substring(1) : rawContent;
    if (!content.contains('BEGIN:VCALENDAR')) {
      throw const ICSFeedError.emptyFeed();
    }

    return ICSParser.parseEvents(content);
  }

  static String? _decodeICSBytes(Uint8List bytes) {
    try {
      final utf8Text = utf8.decode(bytes, allowMalformed: false);
      if (utf8Text.contains('BEGIN:VCALENDAR')) return utf8Text;
    } catch (_) {}

    try {
      final latin1Text = latin1.decode(bytes);
      if (latin1Text.contains('BEGIN:VCALENDAR')) return latin1Text;
    } catch (_) {}

    final malformedUtf8 = utf8.decode(bytes, allowMalformed: true);
    if (malformedUtf8.contains('BEGIN:VCALENDAR')) return malformedUtf8;
    return null;
  }
}
