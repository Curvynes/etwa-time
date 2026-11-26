import 'dart:io';

import '../../core/core.dart';
import '../../domain/domain.dart';
import '../networking/http_client.dart';
import 'file_download_service.dart';
import 'moodle_api_client.dart';
import 'moodle_auth_service.dart';

class _MoodleSubResult<T> {
  const _MoodleSubResult({this.value, this.error});
  final T? value;
  final Object? error;
}

/// High-level Moodle Web Services data provider for enrolled courses, materials, assignments,
/// news forum announcements, calendar views, and optional course grades.
class MoodleService {
  MoodleService({
    required MoodleAPIClient apiClient,
    required MoodleAuthService authService,
    required FileDownloadService fileDownloadService,
  })  : _apiClient = apiClient,
        _authService = authService,
        _fileDownloadService = fileDownloadService;

  final MoodleAPIClient _apiClient;
  final MoodleAuthService _authService;
  final FileDownloadService _fileDownloadService;

  Future<MoodleSnapshot> fetchSnapshot({
    Map<int, List<MoodleCourseSection>> existingContents = const {},
  }) async {
    final siteInfo = await _apiClient.call(
      'core_webservice_get_site_info',
      (json) => MoodleSiteInfo.fromJson(json as Map<String, dynamic>),
    );

    final existing = await _authService.currentSession();
    if (existing != null) {
      final updated = MoodleSession(
        token: existing.token,
        privateToken: existing.privateToken,
        userID: siteInfo.userID,
        username: siteInfo.username,
        fullName: siteInfo.fullName,
        siteName: siteInfo.siteName,
      );
      await _authService.saveSession(updated);
    }

    final courses = await _apiClient.call(
      'core_enrol_get_users_courses',
      (json) => (json as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(MoodleCourse.fromJson)
          .toList(),
      arguments: [('userid', siteInfo.userID.toString())],
    );

    final courseNameMap = <int, String>{
      for (final c in courses) c.id: c.fullName,
    };
    final courseIDs = courses.map((c) => c.id).toList();

    final results = await Future.wait([
      _capture(() => _fetchAssignments(courseIDs, courseNameMap)),
      _capture(() => _fetchAnnouncements(courseIDs, courseNameMap)),
      _capture(() => fetchCalendarEvents(courseNameMap: courseNameMap)),
      _capture(() => _fetchCourseGrades(siteInfo.userID, courseNameMap)),
    ]);

    final assignmentsRes = results[0] as _MoodleSubResult<List<MoodleAssignment>>;
    final announcementsRes =
        results[1] as _MoodleSubResult<List<MoodleAnnouncement>>;
    final calendarRes = results[2] as _MoodleSubResult<List<MoodleCalendarEvent>>;
    final gradesRes = results[3] as _MoodleSubResult<List<MoodleCourseGrade>>;

    for (final res in results) {
      final err = res.error;
      if (err is HttpError && err.kind == HttpErrorKind.cancelled) {
        throw err;
      }
      if (err is HttpError && err.kind == HttpErrorKind.unauthorized) {
        throw const HttpError.unauthorized();
      }
    }

    final warnings = <String>[];
    final assignments = assignmentsRes.value ?? const <MoodleAssignment>[];
    if (assignmentsRes.error != null && !_isForbidden(assignmentsRes.error!)) {
      warnings.add('Assignments: ${assignmentsRes.error}');
    }

    final announcements =
        announcementsRes.value ?? const <MoodleAnnouncement>[];
    if (announcementsRes.error != null &&
        !_isForbidden(announcementsRes.error!)) {
      warnings.add('Announcements: ${announcementsRes.error}');
    }

    final calendarEvents =
        calendarRes.value ?? const <MoodleCalendarEvent>[];
    if (calendarRes.error != null && !_isForbidden(calendarRes.error!)) {
      warnings.add('Calendar: ${calendarRes.error}');
    }

    final courseGrades = gradesRes.value ?? const <MoodleCourseGrade>[];
    if (gradesRes.error != null && !_isForbidden(gradesRes.error!)) {
      warnings.add('Moodle grades: ${gradesRes.error}');
    }

    final sortedCourses = List<MoodleCourse>.from(courses)
      ..sort((lhs, rhs) {
        final favL = lhs.isFavourite ?? false;
        final favR = rhs.isFavourite ?? false;
        if (favL != favR) return favL ? -1 : 1;
        return lhs.fullName.toLowerCase().compareTo(rhs.fullName.toLowerCase());
      });

    return MoodleSnapshot(
      siteInfo: siteInfo,
      courses: sortedCourses,
      assignments: assignments,
      announcements: announcements,
      calendarEvents: calendarEvents,
      courseGrades: courseGrades,
      courseContentsByID: existingContents,
      partialWarnings: warnings,
    );
  }

  Future<List<MoodleCourseSection>> fetchCourseContents(int courseID) {
    return _apiClient.call(
      'core_course_get_contents',
      (json) => (json as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(MoodleCourseSection.fromJson)
          .toList(),
      arguments: [('courseid', courseID.toString())],
    );
  }

  Future<File> downloadResource(MoodleModuleContent content) async {
    final fileURL = content.fileURL;
    if (fileURL == null || fileURL.isEmpty) {
      throw const HttpError.invalidURL();
    }
    final authenticatedURL = await _apiClient.authenticatedFileURL(fileURL);
    if (authenticatedURL == null) {
      throw const HttpError.invalidURL();
    }
    return _fileDownloadService.downloadToCache(
      authenticatedURL,
      suggestedFilename: content.fileName ?? 'resource',
    );
  }

  // MARK: - Sub-fetches

  Future<List<MoodleAssignment>> _fetchAssignments(
    List<int> courseIDs,
    Map<int, String> courseNameMap,
  ) async {
    if (courseIDs.isEmpty) return const [];
    final args = [
      for (var i = 0; i < courseIDs.length; i++)
        ('courseids[$i]', courseIDs[i].toString()),
    ];

    final list = await _apiClient.call(
      'mod_assign_get_assignments',
      (json) {
        final map = json as Map<String, dynamic>;
        final rawCourses = map['courses'] as List<dynamic>? ?? const [];
        final collected = <MoodleAssignment>[];
        for (final block in rawCourses.whereType<Map<String, dynamic>>()) {
          final blockFullName = block['fullname'] as String?;
          final rawAssignments =
              block['assignments'] as List<dynamic>? ?? const [];
          for (final item
              in rawAssignments.whereType<Map<String, dynamic>>()) {
            final parsed = MoodleAssignment.fromJson(item);
            parsed.courseName = blockFullName ?? courseNameMap[parsed.courseID];
            collected.add(parsed);
          }
        }
        return collected;
      },
      arguments: args,
    );

    list.sort((a, b) {
      final da = a.dueDate ?? DateTime.utc(9999);
      final db = b.dueDate ?? DateTime.utc(9999);
      return da.compareTo(db);
    });
    return list;
  }

  Future<List<MoodleAnnouncement>> _fetchAnnouncements(
    List<int> courseIDs,
    Map<int, String> courseNameMap,
  ) async {
    if (courseIDs.isEmpty) return const [];
    final args = [
      for (var i = 0; i < courseIDs.length; i++)
        ('courseids[$i]', courseIDs[i].toString()),
    ];

    final forums = await _apiClient.call(
      'mod_forum_get_forums_by_courses',
      (json) => (json as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(MoodleForum.fromJson)
          .toList(),
      arguments: args,
    );

    final newsForums = forums.where((f) => f.type == 'news').toList();
    if (newsForums.isEmpty) return const [];

    final batchResults = await Future.wait(
      newsForums.map((forum) async {
        try {
          final items = await _apiClient.call(
            'mod_forum_get_forum_discussions',
            (json) {
              final map = json as Map<String, dynamic>;
              final discussions =
                  map['discussions'] as List<dynamic>? ?? const [];
              return discussions.whereType<Map<String, dynamic>>().map((d) {
                final ts = (d['timemodified'] as num?)?.toDouble() ??
                    (d['created'] as num?)?.toDouble();
                return MoodleAnnouncement(
                  id: (d['discussion'] as num?)?.toInt() ??
                      (d['id'] as num?)?.toInt() ??
                      0,
                  courseID: forum.courseID,
                  courseName: courseNameMap[forum.courseID],
                  subject: d['name'] as String? ?? '',
                  message: d['message'] as String? ?? '',
                  authorName: d['userfullname'] as String?,
                  createdAt: ts != null
                      ? DateTime.fromMillisecondsSinceEpoch(
                          (ts * 1000).round(),
                          isUtc: true,
                        )
                      : null,
                );
              }).toList();
            },
            arguments: [
              ('forumid', forum.id.toString()),
              ('sortorder', '1'),
              ('page', '0'),
              ('perpage', '8'),
            ],
          );
          return _MoodleSubResult<List<MoodleAnnouncement>>(value: items);
        } catch (e) {
          return _MoodleSubResult<List<MoodleAnnouncement>>(error: e);
        }
      }),
    );

    final announcements = <MoodleAnnouncement>[];
    for (final res in batchResults) {
      if (res.error != null) {
        final err = res.error;
        if (err is HttpError && err.kind == HttpErrorKind.unauthorized) {
          throw const HttpError.unauthorized();
        }
        if (err is HttpError && err.kind == HttpErrorKind.cancelled) {
          throw err;
        }
      } else if (res.value != null) {
        announcements.addAll(res.value!);
      }
    }

    announcements.sort((a, b) {
      final da =
          a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      final db =
          b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      return db.compareTo(da);
    });
    return announcements;
  }

  Future<List<MoodleCalendarEvent>> fetchCalendarEvents({
    Map<int, String> courseNameMap = const {},
    DateTime? now,
  }) async {
    final referenceNow = (now ?? DateTime.now()).toUtc();
    final collectedByID = <int, MoodleCalendarEvent>{};

    // 1. Upcoming view
    try {
      final events = await _apiClient.call(
        'core_calendar_get_calendar_upcoming_view',
        (json) {
          final map = json as Map<String, dynamic>;
          final rawEvents = map['events'] as List<dynamic>? ?? const [];
          return rawEvents
              .whereType<Map<String, dynamic>>()
              .map((e) => _mapCalendarEvent(e, courseNameMap))
              .toList();
        },
      );
      for (final e in events) {
        collectedByID[e.id] = e;
      }
    } on HttpError catch (e) {
      if (e.kind == HttpErrorKind.unauthorized ||
          e.kind == HttpErrorKind.cancelled) {
        rethrow;
      }
    } catch (_) {}

    // 2. Monthly view covering previous, current, and next month
    for (final offset in const [-1, 0, 1]) {
      final target = ZurichTime.addZurichMonths(referenceNow, offset);
      final zTarget = ZurichTime.toZurich(target);
      try {
        final monthEvents = await _apiClient.call(
          'core_calendar_get_calendar_monthly_view',
          (json) {
            final map = json as Map<String, dynamic>;
            final weeks = map['weeks'] as List<dynamic>? ?? const [];
            final collected = <MoodleCalendarEvent>[];
            for (final week in weeks.whereType<Map<String, dynamic>>()) {
              final days = week['days'] as List<dynamic>? ?? const [];
              for (final day in days.whereType<Map<String, dynamic>>()) {
                final rawEvents = day['events'] as List<dynamic>? ?? const [];
                for (final e in rawEvents.whereType<Map<String, dynamic>>()) {
                  collected.add(_mapCalendarEvent(e, courseNameMap));
                }
              }
            }
            return collected;
          },
          arguments: [
            ('year', zTarget.year.toString()),
            ('month', zTarget.month.toString()),
          ],
        );
        for (final e in monthEvents) {
          collectedByID[e.id] = e;
        }
      } on HttpError catch (e) {
        if (e.kind == HttpErrorKind.unauthorized ||
            e.kind == HttpErrorKind.cancelled) {
          rethrow;
        }
      } catch (_) {}
    }

    final sorted = collectedByID.values.toList()
      ..sort((a, b) => a.startDate.compareTo(b.startDate));
    return sorted;
  }

  Future<List<MoodleCourseGrade>> _fetchCourseGrades(
    int userID,
    Map<int, String> courseNameMap,
  ) {
    return _apiClient.call(
      'gradereport_overview_get_course_grades',
      (json) {
        final map = json as Map<String, dynamic>;
        final raw = map['grades'] as List<dynamic>? ?? const [];
        return raw.whereType<Map<String, dynamic>>().map((g) {
          final parsed = MoodleCourseGrade.fromJson(g);
          return MoodleCourseGrade(
            courseID: parsed.courseID,
            courseName: parsed.courseName ?? courseNameMap[parsed.courseID],
            grade: parsed.grade,
            rawGrade: parsed.rawGrade,
            rank: parsed.rank,
          );
        }).toList();
      },
      arguments: [('userid', userID.toString())],
    );
  }

  MoodleCalendarEvent _mapCalendarEvent(
    Map<String, dynamic> dto,
    Map<int, String> courseNameMap,
  ) {
    final courseMap = dto['course'] as Map<String, dynamic>?;
    final courseID = (courseMap?['id'] as num?)?.toInt();
    final resolvedCourseName = (courseMap?['fullname'] as String?) ??
        (courseID != null ? courseNameMap[courseID] : null);
    final timeStart = (dto['timestart'] as num?)?.toDouble() ?? 0.0;
    return MoodleCalendarEvent(
      id: (dto['id'] as num?)?.toInt() ?? 0,
      name: dto['name'] as String? ?? '',
      description: dto['description'] as String?,
      location: dto['location'] as String?,
      startDate: DateTime.fromMillisecondsSinceEpoch(
        (timeStart * 1000).round(),
        isUtc: true,
      ),
      durationSeconds: (dto['timeduration'] as num?)?.toInt() ?? 0,
      eventType: dto['eventtype'] as String?,
      moduleName: dto['modulename'] as String?,
      instanceID: (dto['instance'] as num?)?.toInt(),
      courseID: courseID,
      courseName: resolvedCourseName,
      url: dto['url'] as String?,
    );
  }

  Future<_MoodleSubResult<T>> _capture<T>(Future<T> Function() work) async {
    try {
      return _MoodleSubResult<T>(value: await work());
    } catch (e) {
      return _MoodleSubResult<T>(error: e);
    }
  }

  bool _isForbidden(Object error) =>
      error is HttpError && error.kind == HttpErrorKind.forbidden;
}
