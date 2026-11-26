import '../../../app/app_store.dart';
import '../../../domain/domain.dart';

enum CourseDetailSectionTab {
  overview,
  materials,
  assignments,
  announcements,
}

/// View-model providing enrolled Moodle courses, course grades, assignments, and announcements.
class CoursesViewModel {
  const CoursesViewModel(this.store);

  final AppStore store;

  List<MoodleCourse> get courses => store.moodleSnapshot?.courses ?? const [];

  MoodleCourseGrade? gradeFor(int courseID) {
    final grades = store.moodleSnapshot?.courseGrades ?? const [];
    for (final g in grades) {
      if (g.courseID == courseID) return g;
    }
    return null;
  }

  List<MoodleAssignment> assignmentsFor(int courseID) {
    final list = (store.moodleSnapshot?.assignments ?? const [])
        .where((a) => a.courseID == courseID)
        .toList();
    list.sort((a, b) {
      final da = a.dueDate ?? DateTime.utc(9999);
      final db = b.dueDate ?? DateTime.utc(9999);
      return da.compareTo(db);
    });
    return list;
  }

  List<MoodleAnnouncement> announcementsFor(int courseID) {
    final list = (store.moodleSnapshot?.announcements ?? const [])
        .where((a) => a.courseID == courseID)
        .toList();
    list.sort((a, b) {
      final da = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      final db = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      return db.compareTo(da);
    });
    return list;
  }
}
