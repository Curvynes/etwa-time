import XCTest
@testable import BbcStudent

final class MoodleDecodingTests: XCTestCase {
    func testDecodesMoodleSiteInfoAndCourses() throws {
        let siteJSON = """
        {
          "sitename": "Bbc Moodle",
          "username": "l.keller",
          "fullname": "Lea Keller",
          "userid": 1042,
          "release": "4.5"
        }
        """

        let siteInfo = try JSONDecoder().decode(MoodleSiteInfo.self, from: Data(siteJSON.utf8))
        XCTAssertEqual(siteInfo.userID, 1042)
        XCTAssertEqual(siteInfo.fullName, "Lea Keller")

        let coursesJSON = """
        [
          {
            "id": 88,
            "shortname": "M187",
            "fullname": "Modul 187: ICT-Arbeitsplatz mit Betriebssystem in Betrieb nehmen",
            "summary": "<p>Grundlagen <strong>Linux</strong> &amp; Windows.</p>",
            "startdate": 1755000000,
            "progress": 65.0,
            "isfavourite": true,
            "coursecategory": "Basislehrjahr"
          }
        ]
        """

        let courses = try JSONDecoder().decode([MoodleCourse].self, from: Data(coursesJSON.utf8))
        XCTAssertEqual(courses.count, 1)
        XCTAssertEqual(courses[0].shortName, "M187")
        XCTAssertEqual(courses[0].cleanSummary, "Grundlagen Linux & Windows.")
        XCTAssertEqual(courses[0].progress, 65.0)
        XCTAssertEqual(courses[0].isFavourite, true)
    }

    func testDecodesMoodleCourseContentsAndFiles() throws {
        let sectionsJSON = """
        [
          {
            "id": 12,
            "name": "Woche 1",
            "visible": 1,
            "modules": [
              {
                "id": 501,
                "name": "Arbeitsblatt Betriebssysteme",
                "modname": "resource",
                "modplural": "Dateien",
                "url": "https://moodle.bbcag.ch/mod/resource/view.php?id=501",
                "visible": 1,
                "contents": [
                  {
                    "type": "file",
                    "filename": "M187_Arbeitsblatt.pdf",
                    "filesize": 245760,
                    "fileurl": "https://moodle.bbcag.ch/webservice/pluginfile.php/100/mod_resource/content/1/M187_Arbeitsblatt.pdf",
                    "mimetype": "application/pdf",
                    "timemodified": 1760000000
                  }
                ]
              }
            ]
          }
        ]
        """

        let sections = try JSONDecoder().decode([MoodleCourseSection].self, from: Data(sectionsJSON.utf8))
        XCTAssertEqual(sections.count, 1)
        XCTAssertEqual(sections[0].modules.first?.isDownloadableFile, true)
        XCTAssertEqual(sections[0].modules.first?.contents.first?.fileName, "M187_Arbeitsblatt.pdf")
    }

    func testParsesValidMoodleSSOCallbackAndRejectsTamperedSignature() throws {
        let passport = "987654321"
        let siteURL = "https://moodle.bbcag.ch"
        let signature = PKCEPair.md5Hex(siteURL + passport)
        let payload = "\(signature):::ws_secret_token_123:::priv_456"
        let encoded = Data(payload.utf8).base64EncodedString()
        let callbackURL = URL(string: "bbcstudent://token=\(encoded)")!

        let parsed = try MoodleAuthService.parseSSOCallback(
            url: callbackURL,
            expectedPassport: passport,
            siteURL: siteURL
        )
        XCTAssertEqual(parsed.token, "ws_secret_token_123")
        XCTAssertEqual(parsed.privateToken, "priv_456")

        let wrongPassportResult: () throws -> Void = {
            _ = try MoodleAuthService.parseSSOCallback(
                url: callbackURL,
                expectedPassport: "111111111",
                siteURL: siteURL
            )
        }
        XCTAssertThrowsError(try wrongPassportResult()) { error in
            XCTAssertEqual(error as? MoodleAuthError, .signatureMismatch)
        }
    }
}
