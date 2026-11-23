import Foundation

// MARK: - Site & Courses

struct MoodleSiteInfo: Codable, Equatable, Sendable {
    let siteName: String
    let username: String
    let fullName: String
    let userID: Int
    let release: String?

    enum CodingKeys: String, CodingKey {
        case siteName = "sitename"
        case username
        case fullName = "fullname"
        case userID = "userid"
        case release
    }
}

struct MoodleCourse: Codable, Identifiable, Equatable, Sendable {
    let id: Int
    let shortName: String
    let fullName: String
    let summary: String?
    let startDate: Date?
    let endDate: Date?
    let progress: Double?
    let isFavourite: Bool?
    let categoryName: String?

    var cleanSummary: String {
        HTMLTextCleaner.plainText(from: summary)
    }

    enum CodingKeys: String, CodingKey {
        case id
        case shortName = "shortname"
        case fullName = "fullname"
        case summary
        case startDate = "startdate"
        case endDate = "enddate"
        case progress
        case isFavourite = "isfavourite"
        case categoryName = "coursecategory"
    }

    init(
        id: Int,
        shortName: String,
        fullName: String,
        summary: String? = nil,
        startDate: Date? = nil,
        endDate: Date? = nil,
        progress: Double? = nil,
        isFavourite: Bool? = nil,
        categoryName: String? = nil
    ) {
        self.id = id
        self.shortName = shortName
        self.fullName = fullName
        self.summary = summary
        self.startDate = startDate
        self.endDate = endDate
        self.progress = progress
        self.isFavourite = isFavourite
        self.categoryName = categoryName
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int.self, forKey: .id)
        self.shortName = (try? container.decodeIfPresent(String.self, forKey: .shortName)) ?? ""
        self.fullName = (try? container.decodeIfPresent(String.self, forKey: .fullName)) ?? "Course \(id)"
        self.summary = try? container.decodeIfPresent(String.self, forKey: .summary)

        if let startTs = try? container.decodeIfPresent(TimeInterval.self, forKey: .startDate), startTs > 0 {
            self.startDate = Date(timeIntervalSince1970: startTs)
        } else {
            self.startDate = nil
        }
        if let endTs = try? container.decodeIfPresent(TimeInterval.self, forKey: .endDate), endTs > 0 {
            self.endDate = Date(timeIntervalSince1970: endTs)
        } else {
            self.endDate = nil
        }

        self.progress = try? container.decodeIfPresent(Double.self, forKey: .progress)
        self.isFavourite = try? container.decodeIfPresent(Bool.self, forKey: .isFavourite)
        self.categoryName = try? container.decodeIfPresent(String.self, forKey: .categoryName)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(shortName, forKey: .shortName)
        try container.encode(fullName, forKey: .fullName)
        try container.encodeIfPresent(summary, forKey: .summary)
        if let startDate {
            try container.encode(startDate.timeIntervalSince1970, forKey: .startDate)
        }
        if let endDate {
            try container.encode(endDate.timeIntervalSince1970, forKey: .endDate)
        }
        try container.encodeIfPresent(progress, forKey: .progress)
        try container.encodeIfPresent(isFavourite, forKey: .isFavourite)
        try container.encodeIfPresent(categoryName, forKey: .categoryName)
    }
}

// MARK: - Course Contents & Resources

struct MoodleModuleContent: Codable, Identifiable, Equatable, Sendable {
    var id: String { "\(fileURL ?? fileName ?? UUID().uuidString)" }
    let type: String?
    let fileName: String?
    let fileSize: Int?
    let fileURL: String?
    let mimeType: String?
    let timeModified: Date?

    var formattedFileSize: String? {
        guard let fileSize, fileSize > 0 else { return nil }
        return ByteCountFormatter.string(fromByteCount: Int64(fileSize), countStyle: .file)
    }

    enum CodingKeys: String, CodingKey {
        case type
        case fileName = "filename"
        case fileSize = "filesize"
        case fileURL = "fileurl"
        case mimeType = "mimetype"
        case timeModified = "timemodified"
    }

    init(
        type: String? = nil,
        fileName: String? = nil,
        fileSize: Int? = nil,
        fileURL: String? = nil,
        mimeType: String? = nil,
        timeModified: Date? = nil
    ) {
        self.type = type
        self.fileName = fileName
        self.fileSize = fileSize
        self.fileURL = fileURL
        self.mimeType = mimeType
        self.timeModified = timeModified
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try? container.decodeIfPresent(String.self, forKey: .type)
        self.fileName = try? container.decodeIfPresent(String.self, forKey: .fileName)
        self.fileSize = try? container.decodeIfPresent(Int.self, forKey: .fileSize)
        self.fileURL = try? container.decodeIfPresent(String.self, forKey: .fileURL)
        self.mimeType = try? container.decodeIfPresent(String.self, forKey: .mimeType)
        if let ts = try? container.decodeIfPresent(TimeInterval.self, forKey: .timeModified), ts > 0 {
            self.timeModified = Date(timeIntervalSince1970: ts)
        } else {
            self.timeModified = nil
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(type, forKey: .type)
        try container.encodeIfPresent(fileName, forKey: .fileName)
        try container.encodeIfPresent(fileSize, forKey: .fileSize)
        try container.encodeIfPresent(fileURL, forKey: .fileURL)
        try container.encodeIfPresent(mimeType, forKey: .mimeType)
        if let timeModified {
            try container.encode(timeModified.timeIntervalSince1970, forKey: .timeModified)
        }
    }
}

struct MoodleCourseModule: Codable, Identifiable, Equatable, Sendable {
    let id: Int
    let name: String
    let modName: String
    let modPlural: String?
    let url: String?
    let description: String?
    let visible: Int?
    let contents: [MoodleModuleContent]

    var cleanDescription: String {
        HTMLTextCleaner.plainText(from: description)
    }

    var isDownloadableFile: Bool {
        contents.contains { ($0.type == "file" || modName == "resource") && $0.fileURL != nil }
    }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case modName = "modname"
        case modPlural = "modplural"
        case url
        case description
        case visible
        case contents
    }

    init(
        id: Int,
        name: String,
        modName: String,
        modPlural: String? = nil,
        url: String? = nil,
        description: String? = nil,
        visible: Int? = nil,
        contents: [MoodleModuleContent] = []
    ) {
        self.id = id
        self.name = name
        self.modName = modName
        self.modPlural = modPlural
        self.url = url
        self.description = description
        self.visible = visible
        self.contents = contents
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int.self, forKey: .id)
        self.name = (try? container.decodeIfPresent(String.self, forKey: .name)) ?? "Item"
        self.modName = (try? container.decodeIfPresent(String.self, forKey: .modName)) ?? "resource"
        self.modPlural = try? container.decodeIfPresent(String.self, forKey: .modPlural)
        self.url = try? container.decodeIfPresent(String.self, forKey: .url)
        self.description = try? container.decodeIfPresent(String.self, forKey: .description)
        self.visible = try? container.decodeIfPresent(Int.self, forKey: .visible)
        self.contents = (try? container.decodeIfPresent([MoodleModuleContent].self, forKey: .contents)) ?? []
    }
}

struct MoodleCourseSection: Codable, Identifiable, Equatable, Sendable {
    let id: Int
    let name: String
    let summary: String?
    let visible: Int?
    let modules: [MoodleCourseModule]

    var cleanSummary: String {
        HTMLTextCleaner.plainText(from: summary)
    }

    enum CodingKeys: String, CodingKey {
        case id, name, summary, visible, modules
    }

    init(id: Int, name: String, summary: String? = nil, visible: Int? = nil, modules: [MoodleCourseModule] = []) {
        self.id = id
        self.name = name
        self.summary = summary
        self.visible = visible
        self.modules = modules
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int.self, forKey: .id)
        self.name = (try? container.decodeIfPresent(String.self, forKey: .name)) ?? "Section"
        self.summary = try? container.decodeIfPresent(String.self, forKey: .summary)
        self.visible = try? container.decodeIfPresent(Int.self, forKey: .visible)
        self.modules = (try? container.decodeIfPresent([MoodleCourseModule].self, forKey: .modules)) ?? []
    }
}

// MARK: - Assignments, Forums & Announcements

struct MoodleAssignment: Codable, Identifiable, Equatable, Sendable {
    let id: Int
    let cmid: Int?
    let courseID: Int
    let name: String
    let intro: String?
    let dueDate: Date?
    let allowSubmissionsFromDate: Date?
    var courseName: String?

    var cleanIntro: String {
        HTMLTextCleaner.plainText(from: intro)
    }

    var webURL: String? {
        guard let cmid else { return nil }
        return "https://moodle.bbcag.ch/mod/assign/view.php?id=\(cmid)"
    }

    enum CodingKeys: String, CodingKey {
        case id
        case cmid
        case courseID = "course"
        case name
        case intro
        case dueDate = "duedate"
        case allowSubmissionsFromDate = "allowsubmissionsfromdate"
        case courseName
    }

    init(
        id: Int,
        cmid: Int? = nil,
        courseID: Int,
        name: String,
        intro: String? = nil,
        dueDate: Date? = nil,
        allowSubmissionsFromDate: Date? = nil,
        courseName: String? = nil
    ) {
        self.id = id
        self.cmid = cmid
        self.courseID = courseID
        self.name = name
        self.intro = intro
        self.dueDate = dueDate
        self.allowSubmissionsFromDate = allowSubmissionsFromDate
        self.courseName = courseName
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int.self, forKey: .id)
        self.cmid = try? container.decodeIfPresent(Int.self, forKey: .cmid)
        self.courseID = (try? container.decodeIfPresent(Int.self, forKey: .courseID)) ?? 0
        self.name = (try? container.decodeIfPresent(String.self, forKey: .name)) ?? "Assignment"
        self.intro = try? container.decodeIfPresent(String.self, forKey: .intro)
        if let dueTs = try? container.decodeIfPresent(TimeInterval.self, forKey: .dueDate), dueTs > 0 {
            self.dueDate = Date(timeIntervalSince1970: dueTs)
        } else {
            self.dueDate = nil
        }
        if let fromTs = try? container.decodeIfPresent(TimeInterval.self, forKey: .allowSubmissionsFromDate), fromTs > 0 {
            self.allowSubmissionsFromDate = Date(timeIntervalSince1970: fromTs)
        } else {
            self.allowSubmissionsFromDate = nil
        }
        self.courseName = try? container.decodeIfPresent(String.self, forKey: .courseName)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encodeIfPresent(cmid, forKey: .cmid)
        try container.encode(courseID, forKey: .courseID)
        try container.encode(name, forKey: .name)
        try container.encodeIfPresent(intro, forKey: .intro)
        if let dueDate {
            try container.encode(dueDate.timeIntervalSince1970, forKey: .dueDate)
        }
        if let allowSubmissionsFromDate {
            try container.encode(allowSubmissionsFromDate.timeIntervalSince1970, forKey: .allowSubmissionsFromDate)
        }
        try container.encodeIfPresent(courseName, forKey: .courseName)
    }
}

struct MoodleForum: Codable, Identifiable, Equatable, Sendable {
    let id: Int
    let courseID: Int
    let type: String
    let name: String

    enum CodingKeys: String, CodingKey {
        case id
        case courseID = "course"
        case type
        case name
    }
}

struct MoodleAnnouncement: Codable, Identifiable, Equatable, Sendable {
    let id: Int
    let courseID: Int
    let courseName: String?
    let subject: String
    let message: String
    let authorName: String?
    let createdAt: Date?

    var cleanMessage: String {
        HTMLTextCleaner.plainText(from: message)
    }
}

// MARK: - Calendar & Grades

struct MoodleCalendarEvent: Codable, Identifiable, Equatable, Sendable {
    let id: Int
    let name: String
    let description: String?
    let location: String?
    let startDate: Date
    let durationSeconds: Int
    let eventType: String?
    let moduleName: String?
    let instanceID: Int?
    let courseID: Int?
    let courseName: String?
    let url: String?

    var endDate: Date {
        startDate.addingTimeInterval(TimeInterval(max(0, durationSeconds)))
    }

    var cleanDescription: String {
        HTMLTextCleaner.plainText(from: description)
    }
}

struct MoodleCourseGrade: Codable, Identifiable, Equatable, Sendable {
    var id: Int { courseID }
    let courseID: Int
    let courseName: String?
    let grade: String?
    let rawGrade: String?
    let rank: Int?

    enum CodingKeys: String, CodingKey {
        case courseID = "courseid"
        case courseName
        case grade
        case rawGrade = "rawgrade"
        case rank
    }
}

struct MoodleSnapshot: Codable, Equatable, Sendable {
    let siteInfo: MoodleSiteInfo?
    let courses: [MoodleCourse]
    let assignments: [MoodleAssignment]
    let announcements: [MoodleAnnouncement]
    let calendarEvents: [MoodleCalendarEvent]
    let courseGrades: [MoodleCourseGrade]
    let courseContentsByID: [Int: [MoodleCourseSection]]
    let partialWarnings: [String]
}
