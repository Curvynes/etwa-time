import Foundation

enum CourseDetailSectionTab: String, CaseIterable, Identifiable {
    case materials = "Materials"
    case assignments = "Assignments"
    case announcements = "Announcements"

    var id: String { rawValue }
}

@MainActor
struct CoursesViewModel {
    let store: AppStore

    var courses: [MoodleCourse] {
        store.moodleSnapshot?.courses ?? []
    }

    func assignments(for courseID: Int) -> [MoodleAssignment] {
        (store.moodleSnapshot?.assignments ?? [])
            .filter { $0.courseID == courseID }
            .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
    }

    func announcements(for courseID: Int) -> [MoodleAnnouncement] {
        (store.moodleSnapshot?.announcements ?? [])
            .filter { $0.courseID == courseID }
            .sorted { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) }
    }
}
