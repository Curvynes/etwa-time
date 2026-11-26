import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/core.dart';
import '../../domain/domain.dart';
import '../networking/http_client.dart';
import 'ics_feed_service.dart';

enum TAMWebSection {
  home,
  stundenplan,
  grades,
}

class WebFallbackDestination {
  WebFallbackDestination({
    String? id,
    required this.title,
    required this.sourceLabel,
    required this.url,
  }) : id = id ?? 'web-${++_idCounter}';

  static int _idCounter = 0;

  final String id;
  final String title;
  final String sourceLabel;
  final Uri url;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WebFallbackDestination &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          title == other.title &&
          sourceLabel == other.sourceLabel &&
          url == other.url;

  @override
  int get hashCode => Object.hash(id, title, sourceLabel, url);
}

class TAMSyncPayload {
  const TAMSyncPayload({
    this.events = const [],
    this.grades = const [],
    this.discoveredICSURL,
    this.discoveredGradePageURL,
    this.schoolSlug,
  });

  final List<ICSEvent> events;
  final List<ExtranetGrade> grades;
  final String? discoveredICSURL;
  final String? discoveredGradePageURL;
  final String? schoolSlug;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TAMSyncPayload &&
          runtimeType == other.runtimeType &&
          discoveredICSURL == other.discoveredICSURL &&
          discoveredGradePageURL == other.discoveredGradePageURL &&
          schoolSlug == other.schoolSlug &&
          _listEquals(events, other.events) &&
          _listEquals(grades, other.grades);

  @override
  int get hashCode => Object.hash(
        Object.hashAll(events),
        Object.hashAll(grades),
        discoveredICSURL,
        discoveredGradePageURL,
        schoolSlug,
      );
}

/// JavaScript payload executed in the authenticated TAM Intranet WebView
/// to discover `.ics` links, fetch AJAX timetable entries, and extract Kendo/HTML grades.
abstract final class TAMPageExtractor {
  static const String javaScript = r'''
const slugFromPath = (() => {
    const parts = (location.pathname || "").split("/").filter(Boolean);
    if (location.hostname.endsWith("intranet.tam.ch") && parts.length > 0) {
        const candidate = parts[0].toLowerCase();
        if (!["login", "rest", "api", "assets", "static", "css", "js"].includes(candidate)) {
            return candidate;
        }
    }
    return (schoolSlug || "bmz").toLowerCase();
})();

const isTamHost = location.hostname.endsWith("intranet.tam.ch");
const baseOrigin = isTamHost ? location.origin : "";

const result = {
    detectedSlug: slugFromPath,
    discoveredICSURL: null,
    timetableJSON: null,
    gradesJSON: null,
    gradePageURL: null
};

const findICSInString = (text) => {
    if (!text) return null;
    const match = text.match(/https?:\/\/[^\s"'<>]+\/rest\/ics\/[^\s"'<>]+?\.ics(?:\?[^\s"'<>]*)?/i);
    if (match) return match[0];
    const relMatch = text.match(/\/[a-z0-9_-]+\/rest\/ics\/[^\s"'<>]+?\.ics(?:\?[^\s"'<>]*)?/i);
    if (relMatch && baseOrigin) return baseOrigin + relMatch[0];
    return null;
};

const findICSInDoc = (doc) => {
    if (!doc) return null;
    const links = doc.querySelectorAll('a[href*="rest/ics"], input[value*="rest/ics"], textarea');
    for (const el of links) {
        const candidate = el.getAttribute("href") || el.value || el.textContent || "";
        const found = findICSInString(candidate);
        if (found) return found;
    }
    return findICSInString(doc.documentElement ? doc.documentElement.innerHTML : "");
};

const extractGradesFromDoc = (doc) => {
    if (!doc) return [];
    const rows = [];
    const seenKeys = new Set();

    const clean = (s) => (s || "").replace(/\s+/g, " ").trim();
    const parseGradeToken = (txt) => {
        const t = clean(txt).replace(",", ".");
        const m = t.match(/^([1-6](?:\.\d{1,3})?)(?:\s*[*])?$/);
        if (!m) return null;
        const n = parseFloat(m[1]);
        return (!Number.isNaN(n) && n >= 1.0 && n <= 6.0) ? n : null;
    };

    const headingForTable = (tbl) => {
        const detail = tbl.closest("tr.k-detail-row");
        if (detail) {
            const master = detail.previousElementSibling;
            const cells = master ? Array.from(master.cells || []).filter(cell => !cell.classList.contains("k-hierarchy-cell")) : [];
            const label = clean(cells.map(cell => cell.textContent).join(" "));
            if (label) return label;
        }
        let prev = tbl.previousElementSibling;
        while (prev) {
            if (/^H[1-5]$/.test(prev.tagName) || prev.classList.contains("card-title") || prev.classList.contains("subject-title")) {
                const txt = clean(prev.textContent);
                if (txt.length > 0 && txt.length < 80) return txt;
            }
            prev = prev.previousElementSibling;
        }
        for (let parent = tbl.parentElement; parent && parent !== doc.body; parent = parent.parentElement) {
            for (const sibling of Array.from(parent.children)) {
                if (sibling === tbl || sibling.contains(tbl) || sibling.querySelector("table")) continue;
                const label = clean(sibling.textContent);
                if (label && label.length < 80 && /^(H[1-6]|LEGEND)$/.test(sibling.tagName)) return label;
            }
            if (parent.tagName === "TD") {
                const row = parent.closest("tr");
                if (row) {
                    const labelCell = Array.from(row.cells).find(cell => cell !== parent && !cell.querySelector("table"));
                    const label = clean(labelCell?.textContent);
                    if (label && label.length < 80 && !/^\d/.test(label)) return label;
                }
            }
        }
        const card = tbl.closest("section, article, .card, .panel, .box");
        if (card) {
            const h = card.querySelector("h1, h2, h3, h4, .card-title, .panel-title, .box-title");
            if (h) {
                const txt = clean(h.textContent);
                if (txt.length > 0 && txt.length < 80) return txt;
            }
        }
        const section = tbl.closest("fieldset, [data-subject], .subject, .accordion-item");
        if (section) {
            const label = section.getAttribute("data-subject") || section.querySelector("legend, .accordion-header, .subject-title")?.textContent;
            if (label) return clean(label);
        }
        return "";
    };

    const tables = doc.querySelectorAll("table");
    for (const table of tables) {
        if (table.querySelector("table")) continue;
        if (table.closest(".k-grid-header")) continue;
        const grid = table.closest(".k-grid");
        const headerTable = grid ? Array.from(grid.querySelectorAll(".k-grid-header table")).find(el => el.closest(".k-grid") === grid) : null;
        const headerRow = Array.from((headerTable || table).rows).find(row => Array.from(row.cells).some(cell => /^(note|notenwert|wert|grade|bewertung|prüfungsnote)$/i.test(clean(cell.textContent))));
        if (!headerRow) continue;
        const headerCells = Array.from(headerRow.cells);
        const headers = headerCells.map(th => clean(th.textContent).toLowerCase());

        const idxSubject = headers.findIndex(h => /fach|subject|modul|kurs|course/.test(h));
        const idxTitle = headers.findIndex(h => /titel|title|prüfung|pruefung|beschreibung|thema|exam|name|kommentar/.test(h));
        const idxGrade = headers.findIndex(h => /^(note|notenwert|wert|grade|bewertung|prüfungsnote)$/.test(h));
        if (idxGrade < 0) continue;
        const idxWeight = headers.findIndex(h => /gewicht|weight|faktor|factor/.test(h));
        const idxDate = headers.findIndex(h => /datum|date/.test(h));

        const tableHeading = headingForTable(table);
        const bodyRows = Array.from(table.rows).filter(tr => tr.closest("table") === table);
        for (const tr of bodyRows) {
            if (tr.querySelectorAll("th").length > 0 && tr.querySelectorAll("td").length === 0) continue;
            const cells = Array.from(tr.cells);
            if (cells.length === 0) continue;
            const texts = cells.map(td => clean(td.textContent));

            let gradeVal = null;
            let resolvedGradeIdx = idxGrade;
            if (resolvedGradeIdx >= 0 && resolvedGradeIdx < texts.length) {
                gradeVal = parseGradeToken(texts[resolvedGradeIdx]);
            }
            if (gradeVal === null) continue;

            const rowJoined = texts.join(" ").toLowerCase();
            if (/^\s*(durchschnitt|schnitt|average|total)\b/.test(rowJoined)) continue;

            let subject = (idxSubject >= 0 && idxSubject < texts.length) ? texts[idxSubject] : "";
            let title = (idxTitle >= 0 && idxTitle < texts.length) ? texts[idxTitle] : "";
            let weight = (idxWeight >= 0 && idxWeight < texts.length) ? texts[idxWeight] : "";
            let date = (idxDate >= 0 && idxDate < texts.length) ? texts[idxDate] : "";

            if (!date) {
                date = texts.find(t => /^\d{1,2}\.\d{1,2}\.\d{2,4}$/.test(t) || /^\d{4}-\d{2}-\d{2}$/.test(t)) || "";
            }

            if (!subject) {
                if (tableHeading && !/noten|grades|übersicht|overview/i.test(tableHeading)) {
                    subject = tableHeading;
                } else {
                    subject = clean(table.getAttribute("data-subject") || "");
                }
            }
            if (!title) {
                const textCols = texts.filter((t, i) => i !== resolvedGradeIdx && t !== subject && t !== date && t !== weight && t.length > 0);
                title = textCols[0] || "";
            }

            if (!subject) subject = "Nicht zugeordnet";
            const key = `${subject.toLowerCase()}|${title.toLowerCase()}|${gradeVal}|${date}|${weight}`;
            if (seenKeys.has(key)) continue;
            seenKeys.add(key);

            rows.push({
                subject,
                title,
                grade: gradeVal,
                weight: weight || null,
                date
            });
        }
    }
    return rows;
};

const extractVisibleTimetableFromDoc = (doc) => {
    if (!doc) return [];
    const items = [];
    const clean = (s) => (s || "").replace(/\s+/g, " ").trim();
    const nodes = doc.querySelectorAll("[data-timetable-event], .fc-event, .timetable-entry, .timetable-lesson, .lesson-item");
    for (const el of nodes) {
        const title = clean(el.getAttribute("data-subject") || el.getAttribute("data-title") || el.textContent);
        if (!title) continue;
        const start = el.getAttribute("data-start") || el.getAttribute("data-date") || "";
        const end = el.getAttribute("data-end") || "";
        const room = clean(el.getAttribute("data-room") || el.getAttribute("data-location") || "");
        const className = typeof el.className === "string" ? el.className : "";
        if (start) {
            items.push({ title, start, end, room, className });
        }
    }
    return items;
};

const wait = ms => new Promise(resolve => setTimeout(resolve, ms));
if (isTamHost && /grade|mark|noten/i.test(location.pathname)) {
    for (let attempt = 0; attempt < 40 && !document.querySelector(".k-master-row"); attempt++) await wait(150);
    const masters = Array.from(document.querySelectorAll(".k-master-row"));
    for (const row of masters) {
        const gridElement = row.closest(".k-grid");
        const grid = window.jQuery && gridElement ? window.jQuery(gridElement).data("kendoGrid") : null;
        if (grid && typeof grid.expandRow === "function") grid.expandRow(row);
    }
    let previous = "";
    let stable = 0;
    for (let attempt = 0; attempt < 60; attempt++) {
        const details = document.querySelectorAll(".k-detail-row .k-grid-content tbody");
        const fingerprint = Array.from(details).map(el => el.textContent).join("|");
        stable = fingerprint && fingerprint === previous ? stable + 1 : 0;
        previous = fingerprint;
        const busy = document.querySelector('.k-loading-mask:not([style*="display: none"])');
        if (details.length >= masters.length && stable >= 3 && !busy) break;
        await wait(150);
    }
}
result.discoveredICSURL = findICSInDoc(document);
let extractedGrades = extractGradesFromDoc(document);
const visibleLessons = extractVisibleTimetableFromDoc(document);
if (isTamHost && /grade|mark|noten/i.test(location.pathname)) {
    result.gradePageURL = location.href;
}

if (isTamHost && includeRemoteFetches) {
    const pad = (n) => String(n).padStart(2, "0");
    const fmtDate = (d) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
    const now = new Date();
    const startDt = new Date(now.getTime() - 7 * 86400000);
    const endDt = new Date(now.getTime() + 42 * 86400000);
    const params = new URLSearchParams({
        startDate: fmtDate(startDt),
        endDate: fmtDate(endDt),
        start: String(Math.floor(startDt.getTime() / 1000)),
        end: String(Math.floor(endDt.getTime() / 1000))
    });

    try {
        const ttRes = await fetch(`/${slugFromPath}/timetable/ajax-get-timetable`, {
            method: "POST",
            credentials: "include",
            headers: {
                "Content-Type": "application/x-www-form-urlencoded; charset=UTF-8",
                "X-Requested-With": "XMLHttpRequest",
                "Accept": "application/json, text/javascript, */*; q=0.01"
            },
            body: params.toString()
        });
        if (ttRes.ok) {
            const ttText = await ttRes.text();
            if (ttText && (ttText.trim().startsWith("[") || ttText.trim().startsWith("{"))) {
                result.timetableJSON = ttText;
            }
        }
    } catch (_) {}

    if (!result.discoveredICSURL) {
        try {
            const ttPageRes = await fetch(`/${slugFromPath}/timetable`, { credentials: "include" });
            if (ttPageRes.ok) {
                const html = await ttPageRes.text();
                result.discoveredICSURL = findICSInString(html);
            }
        } catch (_) {}
    }

    const candidateURLs = [];
    const links = document.querySelectorAll('a[href]');
    for (const a of links) {
        const href = a.getAttribute("href") || "";
        const txt = (a.textContent || "").toLowerCase();
        if (/noten|grade|gradebook|zeugnis|marks/i.test(href) || /noten|grade|zeugnis|marks/i.test(txt)) {
            try {
                const resolved = new URL(href, location.href);
                if (resolved.origin === location.origin && resolved.protocol === "https:"
                    && (resolved.pathname !== location.pathname || resolved.search !== location.search)
                    && !candidateURLs.includes(resolved.href)) {
                    candidateURLs.push(resolved.href);
                    if (!result.gradePageURL) result.gradePageURL = resolved.href;
                }
            } catch (_) {}
        }
    }

    if (extractedGrades.length === 0) {
        for (const url of candidateURLs.slice(0, 3)) {
            try {
                const res = await fetch(url, { credentials: "include" });
                if (!res.ok) continue;
                const html = await res.text();
                const doc = new DOMParser().parseFromString(html, "text/html");
                const found = extractGradesFromDoc(doc);
                if (found.length > 0) {
                    extractedGrades = extractedGrades.concat(found);
                    result.gradePageURL = url;
                }
                if (!result.discoveredICSURL) {
                    result.discoveredICSURL = findICSInDoc(doc);
                }
            } catch (_) {}
        }
    }
}

if (!result.timetableJSON && visibleLessons.length > 0) {
    result.timetableJSON = JSON.stringify(visibleLessons);
}
if (extractedGrades.length > 0) {
    result.gradesJSON = JSON.stringify(extractedGrades);
}

return result;
''';
}

/// Manages TAM Sek II school portal URLs (`https://intranet.tam.ch/<slug>/`), personal `.ics` timetable feeds,
/// authenticated WebView post-login timetable/grade extraction, and dual-school (`bmz` + `tbz`) scoping.
class TAMIntranetService {
  TAMIntranetService({
    required ICSFeedService icsFeedService,
    HttpClient? httpClient,
  })  : _icsFeedService = icsFeedService,
        _httpClient = httpClient ?? HttpClient();

  static const bool supportsPublicGradesAPI = false;
  static const String bmsWebProfileName = 'tam_bms';
  static const String vocationalWebProfileName = 'tam_vocational';

  static String webProfileName({required bool vocational}) =>
      vocational ? vocationalWebProfileName : bmsWebProfileName;

  static const List<String> _cancellationKeywords = [
    'ausfall',
    'entfällt',
    'entfaellt',
    'fällt aus',
    'faellt aus',
    'abgesagt',
    'storniert',
    'cancelled',
    'canceled',
  ];

  final ICSFeedService _icsFeedService;
  final HttpClient _httpClient;

  static String normalizeSlug(String rawSlug) =>
      TAMSchoolCatalog.normalizedSlug(rawSlug);

  static TAMSchool schoolForSlug(String slug) =>
      TAMSchoolCatalog.schoolForSlug(slug);

  static Uri? portalURL(
    String schoolSlug, {
    TAMWebSection section = TAMWebSection.home,
  }) {
    final normalized = normalizeSlug(schoolSlug);
    switch (section) {
      case TAMWebSection.home:
      case TAMWebSection.stundenplan:
      case TAMWebSection.grades:
        return Uri.tryParse('https://intranet.tam.ch/$normalized/');
    }
  }

  static String exampleICSFeedURLString(String schoolSlug) {
    final normalized = normalizeSlug(schoolSlug);
    return 'https://intranet.tam.ch/$normalized/rest/ics/.../calendar.ics';
  }

  static String apiCapabilitySummary(AppLanguage language) =>
      L10n(language).tamApiInfoNote;

  WebFallbackDestination? webDestination(
    String schoolSlug, {
    TAMWebSection section = TAMWebSection.home,
    AppLanguage language = AppLanguage.german,
  }) {
    final school = schoolForSlug(schoolSlug);
    final url = portalURL(school.slug, section: section);
    if (url == null) return null;

    final code = school.slug.upperCase;
    final String title;
    switch (section) {
      case TAMWebSection.home:
        title = 'TAM Intranet ($code)';
      case TAMWebSection.stundenplan:
        title = language == AppLanguage.german
            ? 'TAM Stundenplan ($code)'
            : 'TAM Timetable ($code)';
      case TAMWebSection.grades:
        title = language == AppLanguage.german
            ? 'TAM Noten ($code)'
            : 'TAM Grades ($code)';
    }

    return WebFallbackDestination(
      title: title,
      sourceLabel: 'TAM Intranet',
      url: url,
    );
  }

  Future<List<ICSEvent>> fetchStundenplan(String icsURL) async {
    final trimmed = icsURL.trim();
    if (trimmed.isEmpty) return const [];
    return _icsFeedService.fetchEvents(trimmed);
  }

  /// Fetches timetable lessons (via ICS or AJAX) and HTML grades directly over HTTPS
  /// using persisted WebView session cookies for headless background sync.
  Future<TAMSyncPayload> fetchBackgroundGradesAndTimetable({
    required String schoolSlug,
    required bool vocational,
    required String cookieHeader,
    String? gradePageUrl,
    String? icsUrl,
    bool includeTimetable = true,
    DateTime? now,
  }) async {
    final slug = normalizeSlug(schoolSlug);
    final cleanCookie = cookieHeader.trim();
    if (cleanCookie.isEmpty) {
      return TAMSyncPayload(schoolSlug: slug);
    }

    final authHeaders = <String, String>{
      'Cookie': cleanCookie,
      'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/131.0.0.0 Mobile Safari/537.36',
    };

    var events = <ICSEvent>[];
    String? discoveredICS = (icsUrl != null && icsUrl.trim().isNotEmpty)
        ? icsUrl.trim()
        : null;

    if (includeTimetable && discoveredICS != null) {
      try {
        final feedEvents = await fetchStundenplan(discoveredICS);
        if (feedEvents.isNotEmpty) {
          events = feedEvents
              .map((item) => item.copyWith(id: 'tam-$slug-${item.id}'))
              .toList();
        }
      } on HttpError catch (e) {
        if (e.kind == HttpErrorKind.rateLimited) rethrow;
      } catch (_) {}
    }

    if (includeTimetable && events.isEmpty) {
      final referenceNow = (now ?? DateTime.now()).toUtc();
      final startDt = referenceNow.subtract(const Duration(days: 7));
      final endDt = referenceNow.add(const Duration(days: 42));
      String fmtDate(DateTime dt) =>
          '${dt.year.toString().padLeft(4, '0')}-'
          '${dt.month.toString().padLeft(2, '0')}-'
          '${dt.day.toString().padLeft(2, '0')}';

      final ttUri = Uri.parse('https://intranet.tam.ch/$slug/timetable/ajax-get-timetable');
      try {
        final ttBytes = await _httpClient.postForm(
          ttUri,
          parameters: [
            ('startDate', fmtDate(startDt)),
            ('endDate', fmtDate(endDt)),
            ('start', '${startDt.millisecondsSinceEpoch ~/ 1000}'),
            ('end', '${endDt.millisecondsSinceEpoch ~/ 1000}'),
          ],
          headers: {
            ...authHeaders,
            'X-Requested-With': 'XMLHttpRequest',
            'Accept': 'application/json, text/javascript, */*; q=0.01',
          },
        );
        final ttText = utf8.decode(ttBytes, allowMalformed: true).trim();
        if (ttText.startsWith('[') || ttText.startsWith('{')) {
          events = parseAjaxTimetableResponse(ttText, schoolSlug: slug);
        }
      } on HttpError catch (e) {
        if (e.kind == HttpErrorKind.rateLimited) rethrow;
      } catch (_) {}
    }

    final candidateGradeUrls = <String>[];
    final cleanSavedGradeUrl = gradePageUrl?.trim();
    if (cleanSavedGradeUrl != null &&
        _isValidTamHttpsUrl(cleanSavedGradeUrl)) {
      candidateGradeUrls.add(cleanSavedGradeUrl);
    }

    // Discover grade and ICS links only if missing so repeated polls hit only the known grade page.
    final needsDiscovery =
        candidateGradeUrls.isEmpty || (includeTimetable && discoveredICS == null);
    if (needsDiscovery) {
      for (final probePath in ['/$slug/', '/$slug/timetable']) {
        if (candidateGradeUrls.isNotEmpty &&
            (!includeTimetable || discoveredICS != null)) {
          break;
        }
        try {
          final probeUri = Uri.parse('https://intranet.tam.ch$probePath');
          final bytes = await _httpClient.getData(
            probeUri,
            headers: authHeaders,
            defaultAccept: 'text/html,application/xhtml+xml,*/*',
          );
          final html = utf8.decode(bytes, allowMalformed: true);
          discoveredICS ??= _discoverICSInHtml(html);
          for (final link in _discoverGradeLinksInHtml(html, schoolSlug: slug)) {
            if (!candidateGradeUrls.contains(link)) {
              candidateGradeUrls.add(link);
            }
          }
        } on HttpError catch (e) {
          if (e.kind == HttpErrorKind.rateLimited) rethrow;
        } catch (_) {}
      }
    }

    if (includeTimetable && events.isEmpty && discoveredICS != null) {
      try {
        final feedEvents = await fetchStundenplan(discoveredICS);
        if (feedEvents.isNotEmpty) {
          events = feedEvents
              .map((item) => item.copyWith(id: 'tam-$slug-${item.id}'))
              .toList();
        }
      } on HttpError catch (e) {
        if (e.kind == HttpErrorKind.rateLimited) rethrow;
      } catch (_) {}
    }

    var grades = <ExtranetGrade>[];
    String? resolvedGradeUrl = cleanSavedGradeUrl;
    for (final candidate in candidateGradeUrls.take(3)) {
      try {
        final uri = Uri.parse(candidate);
        final bytes = await _httpClient.getData(
          uri,
          headers: authHeaders,
          defaultAccept: 'text/html,application/xhtml+xml,*/*',
        );
        final html = utf8.decode(bytes, allowMalformed: true);
        discoveredICS ??= _discoverICSInHtml(html);
        final parsed = parseHtmlGradesDocument(html, schoolSlug: slug);
        if (parsed.isNotEmpty) {
          grades = [...grades, ...parsed];
          resolvedGradeUrl = candidate;
          break;
        }
      } on HttpError catch (e) {
        if (e.kind == HttpErrorKind.rateLimited) rethrow;
      } catch (_) {}
    }

    return TAMSyncPayload(
      events: events,
      grades: grades,
      discoveredICSURL: discoveredICS,
      discoveredGradePageURL: resolvedGradeUrl,
      schoolSlug: slug,
    );
  }

  /// Pure-Dart HTML parser extracting TAM grade tables (including Kendo detail tables)
  /// from fetched HTML pages.
  static List<ExtranetGrade> parseHtmlGradesDocument(
    String html, {
    required String schoolSlug,
  }) {
    if (html.trim().isEmpty) return const [];
    final lowerHtml = html.toLowerCase();
    // Skip login forms so unauthenticated redirects never yield spurious rows.
    if (lowerHtml.contains('type="password"') ||
        lowerHtml.contains("type='password'")) {
      return const [];
    }

    final tables = _extractInnermostTables(html);
    if (tables.isEmpty) return const [];

    final rows = <Map<String, dynamic>>[];
    final seenKeys = <String>{};

    for (final table in tables) {
      final rawRows = _extractTableRows(table.content);
      if (rawRows.isEmpty) continue;

      int headerIdx = -1;
      List<String> headers = const [];
      for (var i = 0; i < rawRows.length; i++) {
        final cells = rawRows[i].map((c) => c.toLowerCase()).toList();
        if (cells.any((c) => _gradeHeaderRegex.hasMatch(c))) {
          headerIdx = i;
          headers = cells;
          break;
        }
      }
      if (headerIdx < 0) continue;

      final idxSubject = headers.indexWhere(
        (h) => RegExp(r'fach|subject|modul|kurs|course').hasMatch(h),
      );
      final idxTitle = headers.indexWhere(
        (h) => RegExp(r'titel|title|prüfung|pruefung|beschreibung|thema|exam|name|kommentar')
            .hasMatch(h),
      );
      final idxGrade = headers.indexWhere((h) => _gradeHeaderRegex.hasMatch(h));
      if (idxGrade < 0) continue;
      final idxWeight = headers.indexWhere(
        (h) => RegExp(r'gewicht|weight|faktor|factor').hasMatch(h),
      );
      final idxDate = headers.indexWhere(
        (h) => RegExp(r'datum|date').hasMatch(h),
      );

      final tableHeading = _inferHeadingBeforeTable(html, table.startOffset);

      for (var r = headerIdx + 1; r < rawRows.length; r++) {
        final texts = rawRows[r];
        if (idxGrade >= texts.length) continue;
        final gradeVal = parseSwissGrade(texts[idxGrade]);
        if (gradeVal == null) continue;

        final joined = texts.join(' ').toLowerCase();
        if (RegExp(r'^\s*(durchschnitt|schnitt|average|total)\b').hasMatch(joined)) {
          continue;
        }

        var subject = (idxSubject >= 0 && idxSubject < texts.length)
            ? texts[idxSubject]
            : '';
        var title = (idxTitle >= 0 && idxTitle < texts.length)
            ? texts[idxTitle]
            : '';
        final weight = (idxWeight >= 0 && idxWeight < texts.length)
            ? texts[idxWeight]
            : '';
        var date = (idxDate >= 0 && idxDate < texts.length)
            ? texts[idxDate]
            : '';

        if (date.isEmpty) {
          for (final t in texts) {
            if (RegExp(r'^\d{1,2}\.\d{1,2}\.\d{2,4}$').hasMatch(t) ||
                RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(t)) {
              date = t;
              break;
            }
          }
        }

        if (subject.isEmpty) {
          if (tableHeading.isNotEmpty &&
              !RegExp(r'noten|grades|übersicht|overview', caseSensitive: false)
                  .hasMatch(tableHeading)) {
            subject = tableHeading;
          }
        }
        if (title.isEmpty) {
          for (var i = 0; i < texts.length; i++) {
            final t = texts[i];
            if (i != idxGrade &&
                t != subject &&
                t != date &&
                t != weight &&
                t.isNotEmpty) {
              title = t;
              break;
            }
          }
        }
        if (subject.isEmpty) subject = 'Nicht zugeordnet';

        final key =
            '${subject.toLowerCase()}|${title.toLowerCase()}|$gradeVal|$date|$weight';
        if (!seenKeys.add(key)) continue;

        rows.add({
          'subject': subject,
          'title': title,
          'grade': gradeVal,
          'weight': weight.isEmpty ? null : weight,
          'date': date,
        });
      }
    }

    if (rows.isEmpty) return const [];
    return parseExtractedGradesJSON(
      jsonEncode(rows),
      schoolSlug: schoolSlug,
    );
  }

  static final RegExp _gradeHeaderRegex = RegExp(
    r'^(note|notenwert|wert|grade|bewertung|prüfungsnote)$',
  );

  static bool _isValidTamHttpsUrl(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.scheme.toLowerCase() != 'https') return false;
    final host = uri.host.toLowerCase();
    return host == 'intranet.tam.ch' || host.endsWith('.intranet.tam.ch');
  }

  static String? _discoverICSInHtml(String html) {
    final abs = RegExp(
      r'https?://[^\s"<>]+/rest/ics/[^\s"<>]+?\.ics(?:\?[^\s"<>]*)?',
      caseSensitive: false,
    ).firstMatch(html);
    if (abs != null) return abs.group(0);
    final rel = RegExp(
      r'/[a-z0-9_-]+/rest/ics/[^\s"<>]+?\.ics(?:\?[^\s"<>]*)?',
      caseSensitive: false,
    ).firstMatch(html);
    if (rel != null) return 'https://intranet.tam.ch${rel.group(0)}';
    return null;
  }

  static List<String> _discoverGradeLinksInHtml(
    String html, {
    required String schoolSlug,
  }) {
    final links = <String>[];
    final anchorRegex = RegExp(
      r'<a\b[^>]*href=["\x27]([^"\x27]+)["\x27][^>]*>([\s\S]*?)</a>',
      caseSensitive: false,
    );
    final keyword = RegExp(r'noten|grade|gradebook|zeugnis|marks', caseSensitive: false);
    final baseUri = Uri.parse('https://intranet.tam.ch/$schoolSlug/');

    for (final match in anchorRegex.allMatches(html)) {
      final href = _decodeHtmlEntities(match.group(1) ?? '').trim();
      final text = _stripHtmlTags(match.group(2) ?? '');
      if (href.isEmpty || (!keyword.hasMatch(href) && !keyword.hasMatch(text))) {
        continue;
      }
      final resolved = baseUri.resolve(href);
      if (_isValidTamHttpsUrl(resolved.toString()) &&
          resolved.path.startsWith('/$schoolSlug/') &&
          !links.contains(resolved.toString())) {
        links.add(resolved.toString());
      }
    }
    return links;
  }

  static List<({int startOffset, String content})> _extractInnermostTables(
    String html,
  ) {
    final results = <({int startOffset, String content})>[];
    final tagRegex = RegExp(r'</?table\b[^>]*>', caseSensitive: false);
    final stack = <int>[];
    var hasChildTable = <bool>[];

    for (final match in tagRegex.allMatches(html)) {
      final tag = match.group(0)!.toLowerCase();
      if (tag.startsWith('</')) {
        if (stack.isEmpty) continue;
        final openStart = stack.removeLast();
        final nested = hasChildTable.removeLast();
        if (!nested) {
          results.add((
            startOffset: openStart,
            content: html.substring(openStart, match.end),
          ));
        }
      } else {
        if (hasChildTable.isNotEmpty) {
          hasChildTable[hasChildTable.length - 1] = true;
        }
        stack.add(match.start);
        hasChildTable.add(false);
      }
    }
    return results;
  }

  static List<List<String>> _extractTableRows(String tableHtml) {
    final rows = <List<String>>[];
    final trRegex = RegExp(r'<tr\b[^>]*>([\s\S]*?)</tr>', caseSensitive: false);
    final cellRegex = RegExp(r'<t[hd]\b[^>]*>([\s\S]*?)</t[hd]>', caseSensitive: false);

    for (final tr in trRegex.allMatches(tableHtml)) {
      final cells = <String>[];
      for (final cell in cellRegex.allMatches(tr.group(1) ?? '')) {
        cells.add(_stripHtmlTags(cell.group(1) ?? ''));
      }
      if (cells.isNotEmpty) {
        rows.add(cells);
      }
    }
    return rows;
  }

  static String _inferHeadingBeforeTable(String html, int tableStartOffset) {
    final windowStart = tableStartOffset > 800 ? tableStartOffset - 800 : 0;
    final prefix = html.substring(windowStart, tableStartOffset);

    final masterMatches = RegExp(
      r'<tr\b[^>]*class=["\x27][^"\x27]*k-master-row[^"\x27]*["\x27][^>]*>([\s\S]*?)</tr>',
      caseSensitive: false,
    ).allMatches(prefix).toList();
    if (masterMatches.isNotEmpty) {
      final raw = _stripHtmlTags(masterMatches.last.group(1) ?? '');
      if (raw.isNotEmpty && raw.length < 80) return raw;
    }

    final headingMatches = RegExp(
      r'<(?:h[1-5]|legend)\b[^>]*>([\s\S]*?)</(?:h[1-5]|legend)>',
      caseSensitive: false,
    ).allMatches(prefix).toList();
    if (headingMatches.isNotEmpty) {
      final raw = _stripHtmlTags(headingMatches.last.group(1) ?? '');
      if (raw.isNotEmpty && raw.length < 80) return raw;
    }

    final dataSubject = RegExp(
      r'data-subject=["\x27]([^"\x27]+)["\x27]',
      caseSensitive: false,
    ).allMatches(prefix).toList();
    if (dataSubject.isNotEmpty) {
      final raw = _decodeHtmlEntities(dataSubject.last.group(1) ?? '').trim();
      if (raw.isNotEmpty && raw.length < 80) return raw;
    }

    return '';
  }

  static String _stripHtmlTags(String input) {
    final withoutTags = input.replaceAll(RegExp(r'<[^>]+>'), ' ');
    return _decodeHtmlEntities(withoutTags).replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static String _decodeHtmlEntities(String text) {
    return text
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&auml;', 'ä')
        .replaceAll('&ouml;', 'ö')
        .replaceAll('&uuml;', 'ü')
        .replaceAll('&Auml;', 'Ä')
        .replaceAll('&Ouml;', 'Ö')
        .replaceAll('&Uuml;', 'Ü')
        .replaceAll('&szlig;', 'ß')
        .replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
      final code = int.tryParse(m.group(1) ?? '');
      return code != null ? String.fromCharCode(code) : m.group(0)!;
    }).replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) {
      final code = int.tryParse(m.group(1) ?? '', radix: 16);
      return code != null ? String.fromCharCode(code) : m.group(0)!;
    });
  }

  // MARK: - Authenticated Post-Login Parsing Helpers

  static List<ICSEvent> parseAjaxTimetableResponse(
    String rawJson, {
    required String schoolSlug,
  }) {
    if (rawJson.trim().isEmpty) return const [];
    final dynamic jsonObject;
    try {
      jsonObject = jsonDecode(rawJson);
    } catch (_) {
      return const [];
    }

    final slug = normalizeSlug(schoolSlug);
    final extractedRows = _extractTimetableRowDictionaries(jsonObject);
    final events = <ICSEvent>[];
    final seenIDs = <String>{};

    for (final entry in extractedRows) {
      final event = parseAjaxTimetableRecord(
        entry.row,
        fallbackDateKey: entry.fallbackDateKey,
        schoolSlug: slug,
      );
      if (event != null && seenIDs.add(event.id)) {
        events.add(event);
      }
    }

    events.sort((a, b) => a.startDate.compareTo(b.startDate));
    return events;
  }

  static ICSEvent? parseAjaxTimetableRecord(
    Map<String, dynamic> row, {
    String? fallbackDateKey,
    required String schoolSlug,
  }) {
    final slug = normalizeSlug(schoolSlug);
    final title = _resolveTimetableTitle(row);
    if (title == null) return null;

    final isAllDay = _boolValue(row['isAllDay'] ?? row['allDay']) ?? false;
    final rawDate =
        _firstNonEmptyString(row, const ['date', 'day', 'datum']) ??
            fallbackDateKey;

    final startRaw = row['startDate'] ??
        row['start'] ??
        row['startTime'] ??
        row['from'] ??
        row['begin'] ??
        row['dateStart'] ??
        row['dtstart'] ??
        row['startTimestamp'] ??
        row['timeFrom'];
    final endRaw = row['endDate'] ??
        row['end'] ??
        row['endTime'] ??
        row['to'] ??
        row['until'] ??
        row['dateEnd'] ??
        row['dtend'] ??
        row['endTimestamp'] ??
        row['timeTo'];

    var startDate =
        _parseTAMDateTimeValue(startRaw, fallbackDateString: rawDate);
    if (startDate == null && rawDate != null) {
      startDate = _parseTAMDateOnlyOrDateTime(rawDate);
    }
    if (startDate == null) return null;

    var endDate = _parseTAMDateTimeValue(endRaw, fallbackDateString: rawDate);
    if (endDate == null || !endDate.isAfter(startDate)) {
      if (isAllDay) {
        endDate = ZurichTime.addZurichDays(startDate, 1);
      } else {
        endDate = startDate.add(const Duration(minutes: 45));
      }
    }

    final location = _resolveLocation(row);
    final teacher = _resolveTeacher(row);
    final extraNote = _firstNonEmptyString(
      row,
      const ['notes', 'note', 'comment', 'remark', 'description', 'hinweis'],
    );
    final combinedNotes = [teacher, extraNote]
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .join(' · ');

    final cancelled = _detectTimetableCancellation(
      row,
      title: title,
      notes: combinedNotes.isEmpty ? null : combinedNotes,
    );

    final startEpoch = startDate.millisecondsSinceEpoch ~/ 1000;
    final explicitID = _firstNonEmptyString(
      row,
      const ['id', 'eventId', 'lessonId', 'timetableId', 'uid'],
    );
    final String stableID;
    if (explicitID != null) {
      stableID = 'tam-$slug-$explicitID-$startEpoch';
    } else {
      final signature = '$slug|$startEpoch|$title';
      stableID = 'tam-$slug-${_shortHash(signature)}';
    }

    return ICSEvent(
      id: stableID,
      title: title,
      location: location,
      notes: combinedNotes.isEmpty ? null : combinedNotes,
      startDate: startDate,
      endDate: endDate,
      isAllDay: isAllDay,
      isCancelled: cancelled,
    );
  }

  static List<ExtranetGrade> parseExtractedGradesJSON(
    String rawJson, {
    required String schoolSlug,
  }) {
    if (rawJson.trim().isEmpty) return const [];
    final dynamic jsonObject;
    try {
      jsonObject = jsonDecode(rawJson);
    } catch (_) {
      return const [];
    }

    final slug = normalizeSlug(schoolSlug);
    final institution =
        '${slug == 'bmz' ? 'BMS' : 'Berufsschule'} · ${slug.toUpperCase()}';
    final rows = _extractGradeRowDictionaries(jsonObject);

    final grades = <ExtranetGrade>[];
    final seenKeys = <String>{};

    for (final row in rows) {
      final rawSubject = _firstNonEmptyString(
        row,
        const ['subject', 'fach', 'moduleName', 'module', 'course', 'courseName'],
      );
      final gradeValue = parseSwissGrade(
        row['grade'] ?? row['note'] ?? row['value'] ?? row['mark'] ?? row['score'],
      );
      if (rawSubject == null || gradeValue == null) continue;

      final subject = canonicalSubject(rawSubject);
      if (const {
        'noten',
        'notenübersicht',
        'übersicht',
        'durchschnitt',
        'total',
      }.contains(subject.toLowerCase())) {
        continue;
      }

      final title = _firstNonEmptyString(
        row,
        const [
          'title',
          'comment',
          'description',
          'exam',
          'name',
          'pruefung',
          'thema',
        ],
      );
      final rawDate = _firstNonEmptyString(
        row,
        const ['date', 'createdAt', 'datum', 'examDate'],
      );
      final parsedDate = _parseTAMDateOnlyOrDateTime(rawDate);
      final semester = _firstNonEmptyString(row, const ['semester', 'term']);

      final (weightValue, weightDisplay) = _parseWeight(
        row['weight'] ??
            row['weighting'] ??
            row['factor'] ??
            row['weightDisplay'] ??
            row['gewicht'],
      );

      final explicitID =
          _firstNonEmptyString(row, const ['id', 'gradeId', 'uid']);
      final String stableID;
      if (explicitID != null) {
        stableID = explicitID.startsWith('tam-')
            ? explicitID
            : 'tam-$slug-$explicitID';
      } else {
        final signature =
            '$slug|$subject|${title ?? ''}|${gradeValue.toStringAsFixed(3)}|${rawDate ?? ''}';
        stableID = 'tam-$slug-${_shortHash(signature)}';
      }

      final ts = parsedDate != null
          ? parsedDate.millisecondsSinceEpoch / 1000.0
          : 0.0;
      final contentKey =
          '${subject.toLowerCase()}|${title?.toLowerCase() ?? ''}|$gradeValue|$ts|${semester ?? ''}|${weightValue ?? -1}';
      if (!seenKeys.add(contentKey)) continue;

      grades.add(
        ExtranetGrade(
          id: stableID,
          personID: 'tam-$slug',
          moduleID: subject,
          gradeBookID: 'tam-$slug',
          grade: gradeValue,
          weight: weightValue,
          weightDisplay: weightDisplay,
          semester: semester,
          comment: title,
          createdAt: parsedDate,
          moduleName: subject,
          institutionName: institution,
        ),
      );
    }

    return grades;
  }

  static String canonicalSubject(String raw) =>
      TAMSubjectNormalizer.canonicalSubject(raw);

  static List<ICSEvent> scopedEvents(
    List<ICSEvent> events, {
    required String slug,
    required bool vocational,
  }) {
    final prefix = 'tam-${vocational ? 'vocational' : 'bms'}-$slug-';
    return events
        .map(
          (item) => item.copyWith(id: '$prefix${item.id}'),
        )
        .toList();
  }

  static double? parseSwissGrade(dynamic raw) {
    if (raw is num) {
      final val = raw.toDouble();
      return val.isFinite && val >= 1.0 && val <= 6.0 ? val : null;
    }
    final text = _stringValue(raw);
    if (text == null) return null;
    final normalized = text
        .replaceAll(',', '.')
        .replaceAll(RegExp(r'^[ *†]+|[ *†]+$'), '');
    final val = double.tryParse(normalized);
    if (val != null && val.isFinite && val >= 1.0 && val <= 6.0) {
      return val;
    }
    return null;
  }

  // MARK: - Private Parsing Utilities

  static List<({Map<String, dynamic> row, String? fallbackDateKey})>
      _extractTimetableRowDictionaries(dynamic jsonObject) {
    if (jsonObject is List<dynamic>) {
      return jsonObject
          .whereType<Map<String, dynamic>>()
          .map((row) => (row: row, fallbackDateKey: null))
          .toList();
    }
    if (jsonObject is! Map<String, dynamic>) return const [];

    for (final wrapperKey in const [
      'data',
      'events',
      'lessons',
      'timetable',
      'items',
      'entries',
      'rows',
      'result',
      'schedule',
    ]) {
      final nested = jsonObject[wrapperKey];
      if (nested is List<dynamic>) {
        return nested
            .whereType<Map<String, dynamic>>()
            .map((row) => (row: row, fallbackDateKey: null))
            .toList();
      }
      if (nested is Map<String, dynamic>) {
        final fromMap = _extractDateKeyedMap(nested);
        if (fromMap.isNotEmpty) return fromMap;
      }
    }

    return _extractDateKeyedMap(jsonObject);
  }

  static List<({Map<String, dynamic> row, String? fallbackDateKey})>
      _extractDateKeyedMap(Map<String, dynamic> dict) {
    final collected =
        <({Map<String, dynamic> row, String? fallbackDateKey})>[];
    dict.forEach((key, value) {
      if (value is List<dynamic>) {
        for (final row in value.whereType<Map<String, dynamic>>()) {
          collected.add((row: row, fallbackDateKey: key));
        }
      }
    });
    return collected;
  }

  static List<Map<String, dynamic>> _extractGradeRowDictionaries(
    dynamic jsonObject,
  ) {
    if (jsonObject is List<dynamic>) {
      return jsonObject.whereType<Map<String, dynamic>>().toList();
    }
    if (jsonObject is! Map<String, dynamic>) return const [];
    for (final wrapperKey in const ['grades', 'rows', 'data', 'items', 'results']) {
      final nested = jsonObject[wrapperKey];
      if (nested is List<dynamic>) {
        return nested.whereType<Map<String, dynamic>>().toList();
      }
    }
    return const [];
  }

  static String? _resolveTimetableTitle(Map<String, dynamic> row) {
    final direct = _firstNonEmptyString(
      row,
      const [
        'title',
        'subject',
        'lessonName',
        'courseName',
        'course',
        'moduleName',
        'module',
        'name',
        'summary',
        'label',
        'fach',
        'text',
      ],
    );
    if (direct != null) return direct;

    for (final key in const ['subject', 'course', 'module']) {
      final nested = row[key];
      if (nested is Map<String, dynamic>) {
        final nestedTitle = _firstNonEmptyString(
          nested,
          const ['name', 'title', 'label', 'shortName', 'code'],
        );
        if (nestedTitle != null) return nestedTitle;
      }
    }
    return null;
  }

  static String? _resolveLocation(Map<String, dynamic> row) {
    final direct = _firstNonEmptyString(
      row,
      const ['room', 'location', 'zimmer', 'ort', 'place', 'classroom', 'roomName'],
    );
    if (direct != null) return direct;
    final nested = row['room'] ?? row['location'];
    if (nested is Map<String, dynamic>) {
      return _firstNonEmptyString(nested, const ['name', 'code', 'title', 'label']);
    }
    return null;
  }

  static String? _resolveTeacher(Map<String, dynamic> row) {
    final direct = _firstNonEmptyString(
      row,
      const ['teacher', 'instructor', 'lehrperson', 'lecturer', 'dozent'],
    );
    if (direct != null) return direct;
    final array = row['teachers'] ?? row['teacher'];
    if (array is List<dynamic>) {
      final names = <String>[];
      for (final item in array) {
        if (item is String) {
          final trimmed = item.trim();
          if (trimmed.isNotEmpty) names.add(trimmed);
        } else if (item is Map<String, dynamic>) {
          final name = _firstNonEmptyString(
            item,
            const ['name', 'fullName', 'shortName', 'code'],
          );
          if (name != null) names.add(name);
        }
      }
      return names.isEmpty ? null : names.join(', ');
    }
    return null;
  }

  static bool _detectTimetableCancellation(
    Map<String, dynamic> row, {
    required String title,
    String? notes,
  }) {
    for (final flagKey in const [
      'isCancelled',
      'cancelled',
      'canceled',
      'isCanceled',
      'ausfall',
      'entfaellt',
      'entfällt',
      'deleted',
      'isDeleted',
      'absenz',
    ]) {
      if (_boolValue(row[flagKey]) == true) return true;
    }

    final textParts = <String>[title, notes ?? ''];
    for (final statusKey in const [
      'status',
      'state',
      'lessonStatus',
      'eventType',
      'type',
      'category',
      'className',
      'cssClass',
      'css',
    ]) {
      final val = row[statusKey];
      final text = _stringValue(val);
      if (text != null) {
        textParts.add(text);
      } else if (val is List<dynamic>) {
        textParts.add(val.whereType<String>().join(' '));
      }
    }
    for (final arrayKey in const ['classNames', 'classes']) {
      final val = row[arrayKey];
      if (val is List<dynamic>) {
        textParts.add(val.whereType<String>().join(' '));
      } else {
        final text = _stringValue(val);
        if (text != null) textParts.add(text);
      }
    }

    final haystack = textParts.join(' ').toLowerCase();
    if (haystack.contains('strike') || haystack.contains('cancel')) {
      return true;
    }
    return _cancellationKeywords.any(haystack.contains);
  }

  static DateTime? _parseTAMDateTimeValue(
    dynamic raw, {
    String? fallbackDateString,
  }) {
    if (raw is num) {
      final val = raw.toDouble();
      if (!val.isFinite) return null;
      final ms = val > 10000000000 ? val.round() : (val * 1000).round();
      return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    }

    final text = _stringValue(raw);
    if (text == null) return null;

    final direct = _parseTAMDateOnlyOrDateTime(text);
    if (direct != null) return direct;

    if (fallbackDateString == null) return null;
    final baseDate = _parseTAMDateOnlyOrDateTime(fallbackDateString);
    final timeComps = _parseTimeOfDay(text);
    if (baseDate == null || timeComps == null) return null;

    final zBase = ZurichTime.toZurich(baseDate);
    return ZurichTime.wallClockToUtc(
      zBase.year,
      zBase.month,
      zBase.day,
      timeComps.$1,
      timeComps.$2,
      timeComps.$3,
    );
  }

  static final RegExp _dmyPattern = RegExp(
    r'^(\d{1,2})\.(\d{1,2})\.(\d{2,4})(?:\s+(\d{1,2}):(\d{2})(?::(\d{2}))?)?$',
  );
  static final RegExp _ymdHmPattern = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2})$',
  );

  static DateTime? _parseTAMDateOnlyOrDateTime(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;

    final flexible = FlexibleDateParser.parse(trimmed);
    if (flexible != null) return flexible;

    final ymdHm = _ymdHmPattern.firstMatch(trimmed);
    if (ymdHm != null) {
      return ZurichTime.wallClockToUtc(
        int.parse(ymdHm.group(1)!),
        int.parse(ymdHm.group(2)!),
        int.parse(ymdHm.group(3)!),
        int.parse(ymdHm.group(4)!),
        int.parse(ymdHm.group(5)!),
      );
    }

    final dmy = _dmyPattern.firstMatch(trimmed);
    if (dmy != null) {
      final day = int.parse(dmy.group(1)!);
      final month = int.parse(dmy.group(2)!);
      var year = int.parse(dmy.group(3)!);
      if (year < 100) year += 2000;
      final hour = dmy.group(4) != null ? int.parse(dmy.group(4)!) : 0;
      final minute = dmy.group(5) != null ? int.parse(dmy.group(5)!) : 0;
      final second = dmy.group(6) != null ? int.parse(dmy.group(6)!) : 0;
      return ZurichTime.wallClockToUtc(year, month, day, hour, minute, second);
    }

    return null;
  }

  static (int, int, int)? _parseTimeOfDay(String raw) {
    final cleaned = raw
        .trim()
        .replaceAll(RegExp(r'\s*uhr$', caseSensitive: false), '');
    final parts = cleaned.split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0].replaceAll(RegExp(r'[^0-9]'), ''));
    final m = int.tryParse(parts[1].substring(0, parts[1].length >= 2 ? 2 : parts[1].length));
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
      return null;
    }
    var sec = 0;
    if (parts.length >= 3) {
      final sStr = parts[2].substring(0, parts[2].length >= 2 ? 2 : parts[2].length);
      final parsedSec = int.tryParse(sStr);
      if (parsedSec != null && parsedSec >= 0 && parsedSec <= 59) {
        sec = parsedSec;
      }
    }
    return (h, m, sec);
  }

  static (double?, String?) _parseWeight(dynamic raw) {
    if (raw is num) {
      final val = raw.toDouble();
      if (!val.isFinite || val <= 0) return (null, null);
      return (val, GradeWeight.format(val));
    }
    final text = _stringValue(raw);
    if (text == null) return (null, null);
    if (text.endsWith('%')) {
      final numeric =
          text.substring(0, text.length - 1).trim().replaceAll(',', '.');
      final pct = double.tryParse(numeric);
      if (pct != null && pct.isFinite && pct > 0) {
        final factor = pct / 100.0;
        return (factor, GradeWeight.format(factor));
      }
    }
    final parsed = GradeWeight.parse(text);
    if (parsed != null) {
      return (parsed, GradeWeight.format(parsed, rawDisplay: text));
    }
    return (null, null);
  }

  static String? _firstNonEmptyString(
    Map<String, dynamic> dict,
    List<String> keys,
  ) {
    for (final key in keys) {
      final str = _stringValue(dict[key]);
      if (str != null) return str;
    }
    return null;
  }

  static String? _stringValue(dynamic raw) {
    if (raw is String) {
      final trimmed = raw.trim();
      return trimmed.isEmpty ? null : trimmed;
    }
    if (raw is num) {
      return raw.toString();
    }
    return null;
  }

  static bool? _boolValue(dynamic raw) {
    if (raw is bool) return raw;
    if (raw is num) return raw != 0;
    if (raw is String) {
      switch (raw.trim().toLowerCase()) {
        case 'true':
        case '1':
        case 'yes':
        case 'ja':
          return true;
        case 'false':
        case '0':
        case 'no':
        case 'nein':
          return false;
      }
    }
    return null;
  }

  static String _shortHash(String input) {
    final digest = sha256.convert(utf8.encode(input));
    return digest.bytes
        .take(6)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
  }
}

extension on String {
  String get upperCase => toUpperCase();
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
