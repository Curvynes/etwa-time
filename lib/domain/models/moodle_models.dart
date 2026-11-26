import '../../core/flexible_parsing.dart';
import '../../core/html_text_cleaner.dart';

// MARK: - Site & Courses

class MoodleSiteInfo {
  const MoodleSiteInfo({
    required this.siteName,
    required this.username,
    required this.fullName,
    required this.userID,
    this.release,
  });

  final String siteName;
  final String username;
  final String fullName;
  final int userID;
  final String? release;

  Map<String, dynamic> toJson() => {
        'sitename': siteName,
        'username': username,
        'fullname': fullName,
        'userid': userID,
        if (release != null) 'release': release,
      };

  factory MoodleSiteInfo.fromJson(Map<String, dynamic> json) {
    return MoodleSiteInfo(
      siteName: json['sitename'] as String? ??
          json['siteName'] as String? ??
          '',
      username: json['username'] as String? ?? '',
      fullName: json['fullname'] as String? ??
          json['fullName'] as String? ??
          '',
      userID: (json['userid'] as num?)?.toInt() ??
          (json['userID'] as num?)?.toInt() ??
          0,
      release: json['release'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MoodleSiteInfo &&
          runtimeType == other.runtimeType &&
          siteName == other.siteName &&
          username == other.username &&
          fullName == other.fullName &&
          userID == other.userID &&
          release == other.release;

  @override
  int get hashCode =>
      Object.hash(siteName, username, fullName, userID, release);
}

class MoodleCourse {
  const MoodleCourse({
    required this.id,
    this.shortName = '',
    required this.fullName,
    this.summary,
    this.startDate,
    this.endDate,
    this.progress,
    this.isFavourite,
    this.categoryName,
  });

  final int id;
  final String shortName;
  final String fullName;
  final String? summary;
  final DateTime? startDate;
  final DateTime? endDate;
  final double? progress;
  final bool? isFavourite;
  final String? categoryName;

  String get cleanSummary => HTMLTextCleaner.plainText(summary);

  static DateTime? _parseOptionalUnixOrIso(dynamic raw) {
    if (raw == null) return null;
    if (raw is num) {
      if (raw <= 0) return null;
      return DateTime.fromMillisecondsSinceEpoch(
        (raw.toDouble() * 1000).round(),
        isUtc: true,
      );
    }
    return FlexibleDateParser.parse(raw);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'shortname': shortName,
        'fullname': fullName,
        if (summary != null) 'summary': summary,
        if (startDate != null)
          'startdate': startDate!.millisecondsSinceEpoch / 1000.0,
        if (endDate != null)
          'enddate': endDate!.millisecondsSinceEpoch / 1000.0,
        if (progress != null) 'progress': progress,
        if (isFavourite != null) 'isfavourite': isFavourite,
        if (categoryName != null) 'coursecategory': categoryName,
      };

  factory MoodleCourse.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] as num?)?.toInt() ?? 0;
    return MoodleCourse(
      id: id,
      shortName: json['shortname'] as String? ??
          json['shortName'] as String? ??
          '',
      fullName: json['fullname'] as String? ??
          json['fullName'] as String? ??
          'Course $id',
      summary: json['summary'] as String?,
      startDate: _parseOptionalUnixOrIso(json['startdate'] ?? json['startDate']),
      endDate: _parseOptionalUnixOrIso(json['enddate'] ?? json['endDate']),
      progress: (json['progress'] as num?)?.toDouble(),
      isFavourite:
          (json['isfavourite'] as bool?) ?? (json['isFavourite'] as bool?),
      categoryName: json['coursecategory'] as String? ??
          json['categoryName'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MoodleCourse &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          shortName == other.shortName &&
          fullName == other.fullName &&
          summary == other.summary &&
          startDate == other.startDate &&
          endDate == other.endDate &&
          progress == other.progress &&
          isFavourite == other.isFavourite &&
          categoryName == other.categoryName;

  @override
  int get hashCode => Object.hash(id, shortName, fullName, summary, startDate,
      endDate, progress, isFavourite, categoryName);
}

// MARK: - Course Contents & Resources

class MoodleModuleContent {
  const MoodleModuleContent({
    this.type,
    this.fileName,
    this.fileSize,
    this.fileURL,
    this.mimeType,
    this.timeModified,
  });

  final String? type;
  final String? fileName;
  final int? fileSize;
  final String? fileURL;
  final String? mimeType;
  final DateTime? timeModified;

  String get id => fileURL ?? fileName ?? '';

  String? get formattedFileSize {
    final size = fileSize;
    if (size == null || size <= 0) return null;
    if (size < 1000) return '$size B';
    if (size < 1000 * 1000) {
      return '${(size / 1000).toStringAsFixed(0)} KB';
    }
    if (size < 1000 * 1000 * 1000) {
      return '${(size / (1000 * 1000)).toStringAsFixed(1)} MB';
    }
    return '${(size / (1000 * 1000 * 1000)).toStringAsFixed(2)} GB';
  }

  Map<String, dynamic> toJson() => {
        if (type != null) 'type': type,
        if (fileName != null) 'filename': fileName,
        if (fileSize != null) 'filesize': fileSize,
        if (fileURL != null) 'fileurl': fileURL,
        if (mimeType != null) 'mimetype': mimeType,
        if (timeModified != null)
          'timemodified': timeModified!.millisecondsSinceEpoch / 1000.0,
      };

  factory MoodleModuleContent.fromJson(Map<String, dynamic> json) {
    return MoodleModuleContent(
      type: json['type'] as String?,
      fileName: json['filename'] as String? ?? json['fileName'] as String?,
      fileSize:
          (json['filesize'] as num?)?.toInt() ?? (json['fileSize'] as num?)?.toInt(),
      fileURL: json['fileurl'] as String? ?? json['fileURL'] as String?,
      mimeType: json['mimetype'] as String? ?? json['mimeType'] as String?,
      timeModified: MoodleCourse._parseOptionalUnixOrIso(
        json['timemodified'] ?? json['timeModified'],
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MoodleModuleContent &&
          runtimeType == other.runtimeType &&
          type == other.type &&
          fileName == other.fileName &&
          fileSize == other.fileSize &&
          fileURL == other.fileURL &&
          mimeType == other.mimeType &&
          timeModified == other.timeModified;

  @override
  int get hashCode =>
      Object.hash(type, fileName, fileSize, fileURL, mimeType, timeModified);
}

class MoodleCourseModule {
  const MoodleCourseModule({
    required this.id,
    required this.name,
    required this.modName,
    this.modPlural,
    this.url,
    this.description,
    this.visible,
    this.contents = const [],
  });

  final int id;
  final String name;
  final String modName;
  final String? modPlural;
  final String? url;
  final String? description;
  final int? visible;
  final List<MoodleModuleContent> contents;

  String get cleanDescription => HTMLTextCleaner.plainText(description);

  bool get isDownloadableFile => contents.any(
        (c) => (c.type == 'file' || modName == 'resource') && c.fileURL != null,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'modname': modName,
        if (modPlural != null) 'modplural': modPlural,
        if (url != null) 'url': url,
        if (description != null) 'description': description,
        if (visible != null) 'visible': visible,
        'contents': contents.map((c) => c.toJson()).toList(),
      };

  factory MoodleCourseModule.fromJson(Map<String, dynamic> json) {
    final rawContents = json['contents'] as List<dynamic>? ?? const [];
    return MoodleCourseModule(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? 'Item',
      modName: json['modname'] as String? ??
          json['modName'] as String? ??
          'resource',
      modPlural: json['modplural'] as String? ?? json['modPlural'] as String?,
      url: json['url'] as String?,
      description: json['description'] as String?,
      visible: (json['visible'] as num?)?.toInt(),
      contents: rawContents
          .whereType<Map<String, dynamic>>()
          .map(MoodleModuleContent.fromJson)
          .toList(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MoodleCourseModule &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          modName == other.modName &&
          modPlural == other.modPlural &&
          url == other.url &&
          description == other.description &&
          visible == other.visible &&
          _listEquals(contents, other.contents);

  @override
  int get hashCode => Object.hash(id, name, modName, modPlural, url,
      description, visible, Object.hashAll(contents));
}

class MoodleCourseSection {
  const MoodleCourseSection({
    required this.id,
    required this.name,
    this.summary,
    this.visible,
    this.modules = const [],
  });

  final int id;
  final String name;
  final String? summary;
  final int? visible;
  final List<MoodleCourseModule> modules;

  String get cleanSummary => HTMLTextCleaner.plainText(summary);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        if (summary != null) 'summary': summary,
        if (visible != null) 'visible': visible,
        'modules': modules.map((m) => m.toJson()).toList(),
      };

  factory MoodleCourseSection.fromJson(Map<String, dynamic> json) {
    final rawModules = json['modules'] as List<dynamic>? ?? const [];
    return MoodleCourseSection(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? 'Section',
      summary: json['summary'] as String?,
      visible: (json['visible'] as num?)?.toInt(),
      modules: rawModules
          .whereType<Map<String, dynamic>>()
          .map(MoodleCourseModule.fromJson)
          .toList(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MoodleCourseSection &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          summary == other.summary &&
          visible == other.visible &&
          _listEquals(modules, other.modules);

  @override
  int get hashCode =>
      Object.hash(id, name, summary, visible, Object.hashAll(modules));
}

// MARK: - Assignments, Forums & Announcements

class MoodleAssignment {
  MoodleAssignment({
    required this.id,
    this.cmid,
    required this.courseID,
    required this.name,
    this.intro,
    this.dueDate,
    this.allowSubmissionsFromDate,
    this.courseName,
  });

  final int id;
  final int? cmid;
  final int courseID;
  final String name;
  final String? intro;
  final DateTime? dueDate;
  final DateTime? allowSubmissionsFromDate;
  String? courseName;

  String get cleanIntro => HTMLTextCleaner.plainText(intro);

  String? get webURL {
    if (cmid == null) return null;
    return 'https://moodle.bbcag.ch/mod/assign/view.php?id=$cmid';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        if (cmid != null) 'cmid': cmid,
        'course': courseID,
        'name': name,
        if (intro != null) 'intro': intro,
        if (dueDate != null)
          'duedate': dueDate!.millisecondsSinceEpoch / 1000.0,
        if (allowSubmissionsFromDate != null)
          'allowsubmissionsfromdate':
              allowSubmissionsFromDate!.millisecondsSinceEpoch / 1000.0,
        if (courseName != null) 'courseName': courseName,
      };

  factory MoodleAssignment.fromJson(Map<String, dynamic> json) {
    return MoodleAssignment(
      id: (json['id'] as num?)?.toInt() ?? 0,
      cmid: (json['cmid'] as num?)?.toInt(),
      courseID: (json['course'] as num?)?.toInt() ??
          (json['courseID'] as num?)?.toInt() ??
          0,
      name: json['name'] as String? ?? 'Assignment',
      intro: json['intro'] as String?,
      dueDate:
          MoodleCourse._parseOptionalUnixOrIso(json['duedate'] ?? json['dueDate']),
      allowSubmissionsFromDate: MoodleCourse._parseOptionalUnixOrIso(
        json['allowsubmissionsfromdate'] ?? json['allowSubmissionsFromDate'],
      ),
      courseName: json['courseName'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MoodleAssignment &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          cmid == other.cmid &&
          courseID == other.courseID &&
          name == other.name &&
          intro == other.intro &&
          dueDate == other.dueDate &&
          allowSubmissionsFromDate == other.allowSubmissionsFromDate &&
          courseName == other.courseName;

  @override
  int get hashCode => Object.hash(id, cmid, courseID, name, intro, dueDate,
      allowSubmissionsFromDate, courseName);
}

class MoodleForum {
  const MoodleForum({
    required this.id,
    required this.courseID,
    required this.type,
    required this.name,
  });

  final int id;
  final int courseID;
  final String type;
  final String name;

  Map<String, dynamic> toJson() => {
        'id': id,
        'course': courseID,
        'type': type,
        'name': name,
      };

  factory MoodleForum.fromJson(Map<String, dynamic> json) {
    return MoodleForum(
      id: (json['id'] as num?)?.toInt() ?? 0,
      courseID: (json['course'] as num?)?.toInt() ??
          (json['courseID'] as num?)?.toInt() ??
          0,
      type: json['type'] as String? ?? '',
      name: json['name'] as String? ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MoodleForum &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          courseID == other.courseID &&
          type == other.type &&
          name == other.name;

  @override
  int get hashCode => Object.hash(id, courseID, type, name);
}

class MoodleAnnouncement {
  const MoodleAnnouncement({
    required this.id,
    required this.courseID,
    this.courseName,
    required this.subject,
    required this.message,
    this.authorName,
    this.createdAt,
  });

  final int id;
  final int courseID;
  final String? courseName;
  final String subject;
  final String message;
  final String? authorName;
  final DateTime? createdAt;

  String get cleanMessage => HTMLTextCleaner.plainText(message);

  Map<String, dynamic> toJson() => {
        'id': id,
        'courseID': courseID,
        if (courseName != null) 'courseName': courseName,
        'subject': subject,
        'message': message,
        if (authorName != null) 'authorName': authorName,
        if (createdAt != null)
          'createdAt': FlexibleDateParser.toIsoString(createdAt),
      };

  factory MoodleAnnouncement.fromJson(Map<String, dynamic> json) {
    return MoodleAnnouncement(
      id: (json['id'] as num?)?.toInt() ?? 0,
      courseID: (json['courseID'] as num?)?.toInt() ??
          (json['course'] as num?)?.toInt() ??
          0,
      courseName: json['courseName'] as String?,
      subject: json['subject'] as String? ?? '',
      message: json['message'] as String? ?? '',
      authorName: json['authorName'] as String?,
      createdAt: FlexibleDateParser.parse(json['createdAt']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MoodleAnnouncement &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          courseID == other.courseID &&
          courseName == other.courseName &&
          subject == other.subject &&
          message == other.message &&
          authorName == other.authorName &&
          createdAt == other.createdAt;

  @override
  int get hashCode => Object.hash(
      id, courseID, courseName, subject, message, authorName, createdAt);
}

// MARK: - Calendar & Grades

class MoodleCalendarEvent {
  const MoodleCalendarEvent({
    required this.id,
    required this.name,
    this.description,
    this.location,
    required this.startDate,
    required this.durationSeconds,
    this.eventType,
    this.moduleName,
    this.instanceID,
    this.courseID,
    this.courseName,
    this.url,
  });

  final int id;
  final String name;
  final String? description;
  final String? location;
  final DateTime startDate;
  final int durationSeconds;
  final String? eventType;
  final String? moduleName;
  final int? instanceID;
  final int? courseID;
  final String? courseName;
  final String? url;

  DateTime get endDate => startDate.add(
        Duration(seconds: durationSeconds > 0 ? durationSeconds : 0),
      );

  String get cleanDescription => HTMLTextCleaner.plainText(description);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        if (description != null) 'description': description,
        if (location != null) 'location': location,
        'startDate': FlexibleDateParser.toIsoString(startDate),
        'durationSeconds': durationSeconds,
        if (eventType != null) 'eventType': eventType,
        if (moduleName != null) 'moduleName': moduleName,
        if (instanceID != null) 'instanceID': instanceID,
        if (courseID != null) 'courseID': courseID,
        if (courseName != null) 'courseName': courseName,
        if (url != null) 'url': url,
      };

  factory MoodleCalendarEvent.fromJson(Map<String, dynamic> json) {
    return MoodleCalendarEvent(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? '',
      description: json['description'] as String?,
      location: json['location'] as String?,
      startDate: FlexibleDateParser.parse(
            json['startDate'] ?? json['timestart'],
          ) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      durationSeconds: (json['durationSeconds'] as num?)?.toInt() ??
          (json['timeduration'] as num?)?.toInt() ??
          0,
      eventType: json['eventType'] as String? ?? json['eventtype'] as String?,
      moduleName:
          json['moduleName'] as String? ?? json['modulename'] as String?,
      instanceID: (json['instanceID'] as num?)?.toInt() ??
          (json['instance'] as num?)?.toInt(),
      courseID: (json['courseID'] as num?)?.toInt() ??
          (json['courseid'] as num?)?.toInt(),
      courseName: json['courseName'] as String?,
      url: json['url'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MoodleCalendarEvent &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          description == other.description &&
          location == other.location &&
          startDate == other.startDate &&
          durationSeconds == other.durationSeconds &&
          eventType == other.eventType &&
          moduleName == other.moduleName &&
          instanceID == other.instanceID &&
          courseID == other.courseID &&
          courseName == other.courseName &&
          url == other.url;

  @override
  int get hashCode => Object.hash(
      id,
      name,
      description,
      location,
      startDate,
      durationSeconds,
      eventType,
      moduleName,
      instanceID,
      courseID,
      courseName,
      url);
}

class MoodleCourseGrade {
  const MoodleCourseGrade({
    required this.courseID,
    this.courseName,
    this.grade,
    this.rawGrade,
    this.rank,
  });

  final int courseID;
  final String? courseName;
  final String? grade;
  final String? rawGrade;
  final int? rank;

  int get id => courseID;

  Map<String, dynamic> toJson() => {
        'courseid': courseID,
        if (courseName != null) 'courseName': courseName,
        if (grade != null) 'grade': grade,
        if (rawGrade != null) 'rawgrade': rawGrade,
        if (rank != null) 'rank': rank,
      };

  factory MoodleCourseGrade.fromJson(Map<String, dynamic> json) {
    return MoodleCourseGrade(
      courseID: (json['courseid'] as num?)?.toInt() ??
          (json['courseID'] as num?)?.toInt() ??
          0,
      courseName: json['courseName'] as String?,
      grade: json['grade'] as String?,
      rawGrade: json['rawgrade'] as String? ?? json['rawGrade'] as String?,
      rank: (json['rank'] as num?)?.toInt(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MoodleCourseGrade &&
          runtimeType == other.runtimeType &&
          courseID == other.courseID &&
          courseName == other.courseName &&
          grade == other.grade &&
          rawGrade == other.rawGrade &&
          rank == other.rank;

  @override
  int get hashCode =>
      Object.hash(courseID, courseName, grade, rawGrade, rank);
}

class MoodleSnapshot {
  const MoodleSnapshot({
    this.siteInfo,
    this.courses = const [],
    this.assignments = const [],
    this.announcements = const [],
    this.calendarEvents = const [],
    this.courseGrades = const [],
    this.courseContentsByID = const {},
    this.partialWarnings = const [],
  });

  final MoodleSiteInfo? siteInfo;
  final List<MoodleCourse> courses;
  final List<MoodleAssignment> assignments;
  final List<MoodleAnnouncement> announcements;
  final List<MoodleCalendarEvent> calendarEvents;
  final List<MoodleCourseGrade> courseGrades;
  final Map<int, List<MoodleCourseSection>> courseContentsByID;
  final List<String> partialWarnings;

  Map<String, dynamic> toJson() => {
        if (siteInfo != null) 'siteInfo': siteInfo!.toJson(),
        'courses': courses.map((c) => c.toJson()).toList(),
        'assignments': assignments.map((a) => a.toJson()).toList(),
        'announcements': announcements.map((a) => a.toJson()).toList(),
        'calendarEvents': calendarEvents.map((e) => e.toJson()).toList(),
        'courseGrades': courseGrades.map((g) => g.toJson()).toList(),
        'courseContentsByID': courseContentsByID.map(
          (key, value) => MapEntry(
            key.toString(),
            value.map((s) => s.toJson()).toList(),
          ),
        ),
        'partialWarnings': partialWarnings,
      };

  factory MoodleSnapshot.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const MoodleSnapshot();
    final rawContents =
        json['courseContentsByID'] as Map<String, dynamic>? ?? const {};
    final parsedContents = <int, List<MoodleCourseSection>>{};
    rawContents.forEach((key, value) {
      final courseId = int.tryParse(key);
      if (courseId != null && value is List<dynamic>) {
        parsedContents[courseId] = value
            .whereType<Map<String, dynamic>>()
            .map(MoodleCourseSection.fromJson)
            .toList();
      }
    });

    return MoodleSnapshot(
      siteInfo: json['siteInfo'] is Map<String, dynamic>
          ? MoodleSiteInfo.fromJson(json['siteInfo'] as Map<String, dynamic>)
          : null,
      courses: (json['courses'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MoodleCourse.fromJson)
          .toList(),
      assignments: (json['assignments'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MoodleAssignment.fromJson)
          .toList(),
      announcements: (json['announcements'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MoodleAnnouncement.fromJson)
          .toList(),
      calendarEvents: (json['calendarEvents'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MoodleCalendarEvent.fromJson)
          .toList(),
      courseGrades: (json['courseGrades'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MoodleCourseGrade.fromJson)
          .toList(),
      courseContentsByID: parsedContents,
      partialWarnings: (json['partialWarnings'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MoodleSnapshot &&
          runtimeType == other.runtimeType &&
          siteInfo == other.siteInfo &&
          _listEquals(courses, other.courses) &&
          _listEquals(assignments, other.assignments) &&
          _listEquals(announcements, other.announcements) &&
          _listEquals(calendarEvents, other.calendarEvents) &&
          _listEquals(courseGrades, other.courseGrades) &&
          _mapListEquals(courseContentsByID, other.courseContentsByID) &&
          _listEquals(partialWarnings, other.partialWarnings);

  @override
  int get hashCode => Object.hash(
        siteInfo,
        Object.hashAll(courses),
        Object.hashAll(assignments),
        Object.hashAll(announcements),
        Object.hashAll(calendarEvents),
        Object.hashAll(courseGrades),
        Object.hashAll(partialWarnings),
      );
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _mapListEquals<K, V>(Map<K, List<V>> a, Map<K, List<V>> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final key in a.keys) {
    final otherList = b[key];
    if (otherList == null || !_listEquals(a[key]!, otherList)) return false;
  }
  return true;
}
