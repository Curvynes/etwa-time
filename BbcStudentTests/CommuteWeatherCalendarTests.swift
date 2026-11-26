import XCTest
@testable import BbcStudent

final class CommuteWeatherCalendarTests: XCTestCase {
    func testDecodesSBBConnectionsWithPrognosisPlatformAndDelay() throws {
        let json = """
        {
          "connections": [
            {
              "from": {
                "station": { "id": "8507000", "name": "Bern" },
                "departure": "2026-11-23T13:21:00+0100",
                "departureTimestamp": 1795436460,
                "delay": 2,
                "platform": "5",
                "prognosis": {
                  "platform": "6",
                  "departure": "2026-11-23T13:23:00+0100",
                  "arrival": null
                }
              },
              "to": {
                "station": { "id": "8504416", "name": "Zollikofen" },
                "arrival": "2026-11-23T13:30:00+0100",
                "arrivalTimestamp": 1795437000,
                "delay": 2,
                "platform": "2",
                "prognosis": null
              },
              "duration": "00d00:09:00",
              "transfers": 0,
              "products": ["S3"]
            }
          ]
        }
        """

        let decoded = try JSONDecoder().decode(SBBConnectionsResponse.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.connections.count, 1)
        let conn = decoded.connections[0]
        XCTAssertEqual(conn.primaryProduct, "S3")
        XCTAssertEqual(conn.from.delay, 2)
        XCTAssertEqual(conn.from.effectivePlatform, "6") // prognosis overrides scheduled platform
        XCTAssertEqual(conn.formattedDuration, "9 min")
        XCTAssertNil(conn.sections)
        XCTAssertTrue(conn.transitSections.isEmpty)
        XCTAssertTrue(conn.transferStations.isEmpty)
        XCTAssertNotNil(conn.from.departureDate)
        XCTAssertNotNil(conn.to.arrivalDate)
    }

    func testDecodesMultiSectionSBBConnectionWithJourneyWalkAndTransferStations() throws {
        let json = """
        {
          "connections": [
            {
              "from": {
                "station": { "id": "8507000", "name": "Bern" },
                "departure": "2026-11-23T06:50:00+0100",
                "departureTimestamp": 1795413000,
                "delay": 0,
                "platform": "5",
                "prognosis": { "platform": "6", "departure": null, "arrival": null }
              },
              "to": {
                "station": { "id": "8503147", "name": "Stettbach" },
                "arrival": "2026-11-23T07:39:00+0100",
                "arrivalTimestamp": 1795415940,
                "delay": 0,
                "platform": "2",
                "prognosis": null
              },
              "duration": "00d00:49:00",
              "transfers": 1,
              "products": ["IC 8", "S12"],
              "sections": [
                {
                  "journey": {
                    "name": "IC 8",
                    "category": "IC",
                    "number": "8",
                    "to": "Romanshorn"
                  },
                  "walk": null,
                  "departure": {
                    "station": { "id": "8507000", "name": "Bern" },
                    "departure": "2026-11-23T06:50:00+0100",
                    "departureTimestamp": 1795413000,
                    "arrival": null,
                    "arrivalTimestamp": null,
                    "delay": 0,
                    "platform": "5",
                    "prognosis": { "platform": "6", "departure": null, "arrival": null }
                  },
                  "arrival": {
                    "station": { "id": "8503000", "name": "Zürich HB" },
                    "departure": null,
                    "departureTimestamp": null,
                    "arrival": "2026-11-23T07:22:00+0100",
                    "arrivalTimestamp": 1795414920,
                    "delay": 0,
                    "platform": "32",
                    "prognosis": null
                  }
                },
                {
                  "journey": null,
                  "walk": { "duration": 180 },
                  "departure": {
                    "station": { "id": "8503000", "name": "Zürich HB" },
                    "departure": "2026-11-23T07:22:00+0100",
                    "departureTimestamp": 1795414920,
                    "arrival": null,
                    "arrivalTimestamp": null,
                    "delay": null,
                    "platform": null,
                    "prognosis": null
                  },
                  "arrival": {
                    "station": { "id": "8503000", "name": "Zürich HB" },
                    "departure": null,
                    "departureTimestamp": null,
                    "arrival": "2026-11-23T07:24:00+0100",
                    "arrivalTimestamp": 1795415040,
                    "delay": null,
                    "platform": null,
                    "prognosis": null
                  }
                },
                {
                  "journey": {
                    "name": null,
                    "category": "S",
                    "number": "12",
                    "to": "Winterthur"
                  },
                  "walk": null,
                  "departure": {
                    "station": { "id": "8503000", "name": "Zürich HB" },
                    "departure": "2026-11-23T07:24:00+0100",
                    "departureTimestamp": 1795415040,
                    "arrival": null,
                    "arrivalTimestamp": null,
                    "delay": 1,
                    "platform": "41",
                    "prognosis": null
                  },
                  "arrival": {
                    "station": { "id": "8503147", "name": "Stettbach" },
                    "departure": null,
                    "departureTimestamp": null,
                    "arrival": "2026-11-23T07:39:00+0100",
                    "arrivalTimestamp": 1795415940,
                    "delay": 0,
                    "platform": "2",
                    "prognosis": null
                  }
                }
              ]
            }
          ]
        }
        """

        let decoded = try JSONDecoder().decode(SBBConnectionsResponse.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.connections.count, 1)
        let conn = decoded.connections[0]
        XCTAssertEqual(conn.sections?.count, 3)
        XCTAssertEqual(conn.transitSections.count, 2)
        XCTAssertEqual(conn.transferStations, ["Zürich HB"])

        XCTAssertEqual(conn.sections?[0].isWalk, false)
        XCTAssertEqual(conn.sections?[0].journey?.displayLine, "IC 8")
        XCTAssertEqual(conn.sections?[0].departure.effectivePlatform, "6")
        XCTAssertEqual(conn.sections?[0].arrival.station.name, "Zürich HB")
        XCTAssertEqual(conn.sections?[0].arrival.effectivePlatform, "32")

        XCTAssertEqual(conn.sections?[1].isWalk, true)
        XCTAssertEqual(conn.sections?[1].walk?.minutes, 3)

        XCTAssertEqual(conn.sections?[2].isWalk, false)
        XCTAssertEqual(conn.sections?[2].journey?.displayLine, "S12")
        XCTAssertEqual(conn.sections?[2].departure.effectivePlatform, "41")
        XCTAssertEqual(conn.sections?[2].arrival.effectivePlatform, "2")

        XCTAssertEqual(SBBJourney(name: "  ", category: nil, number: nil, to: nil).displayLine, "SBB")
        XCTAssertEqual(SBBWalk(duration: 20).minutes, 1)
        XCTAssertNil(SBBWalk(duration: nil).minutes)
    }

    func testFilterArrivingByStrictlyExcludesLateTrainsAndRanksLatestFirst() throws {
        let zurichTZ = try XCTUnwrap(TimeZone(identifier: "Europe/Zurich"))

        let conn0715 = makeConnection(product: "0715", depTimestamp: 1795413000, arrTimestamp: 1795414500)
        let conn0741 = makeConnection(product: "0741", depTimestamp: 1795414200, arrTimestamp: 1795416060)
        let conn0728 = makeConnection(product: "0728", depTimestamp: 1795413600, arrTimestamp: 1795415280)
        let conn0739 = makeConnection(product: "0739", depTimestamp: 1795414200, arrTimestamp: 1795415940)
        let connNil = makeConnection(product: "NIL", depTimestamp: 1795413600, arrTimestamp: nil)

        let filtered = SBBTransportService.filterArrivingBy(
            connections: [conn0715, conn0741, conn0728, conn0739, connNil],
            targetHHmm: "07:39",
            timeZone: zurichTZ
        )
        XCTAssertEqual(filtered.map(\.primaryProduct), ["0739", "0728", "0715"])

        let onlyLate = SBBTransportService.filterArrivingBy(
            connections: [conn0741],
            targetHHmm: "07:39",
            timeZone: zurichTZ
        )
        XCTAssertTrue(onlyLate.isEmpty)

        let isoOnTime = makeConnection(
            product: "ISO0739",
            depISO: "2026-11-23T07:00:00+0100",
            arrISO: "2026-11-23T07:39:00+0100"
        )
        let isoLate = makeConnection(
            product: "ISO0741",
            depISO: "2026-11-23T07:02:00+0100",
            arrISO: "2026-11-23T07:41:00+0100"
        )
        let isoFiltered = SBBTransportService.filterArrivingBy(
            connections: [isoLate, isoOnTime],
            targetHHmm: "07:39",
            timeZone: zurichTZ
        )
        XCTAssertEqual(isoFiltered.map(\.primaryProduct), ["ISO0739"])
    }

    func testFetchConnectionsWithTargetArrivalTimeSendsQueryParamsAndFilters() async throws {
        let recordedURLs = LockedRecorder<URL>()
        let payload = """
        {
          "connections": [
            {
              "from": {
                "station": { "id": "8507000", "name": "Bern" },
                "departure": "2026-11-23T07:00:00+0100",
                "departureTimestamp": 1795413600,
                "delay": 0,
                "platform": "4",
                "prognosis": null
              },
              "to": {
                "station": { "id": "8503000", "name": "Zürich HB" },
                "arrival": "2026-11-23T07:28:00+0100",
                "arrivalTimestamp": 1795415280,
                "delay": 0,
                "platform": "10",
                "prognosis": null
              },
              "duration": "00d00:28:00",
              "transfers": 0,
              "products": ["IC 1"]
            },
            {
              "from": {
                "station": { "id": "8507000", "name": "Bern" },
                "departure": "2026-11-23T07:10:00+0100",
                "departureTimestamp": 1795414200,
                "delay": 0,
                "platform": "5",
                "prognosis": null
              },
              "to": {
                "station": { "id": "8503000", "name": "Zürich HB" },
                "arrival": "2026-11-23T07:41:00+0100",
                "arrivalTimestamp": 1795416060,
                "delay": 0,
                "platform": "12",
                "prognosis": null
              },
              "duration": "00d00:31:00",
              "transfers": 0,
              "products": ["IR 16"]
            },
            {
              "from": {
                "station": { "id": "8507000", "name": "Bern" },
                "departure": "2026-11-23T07:10:00+0100",
                "departureTimestamp": 1795414200,
                "delay": 0,
                "platform": "6",
                "prognosis": null
              },
              "to": {
                "station": { "id": "8503000", "name": "Zürich HB" },
                "arrival": "2026-11-23T07:39:00+0100",
                "arrivalTimestamp": 1795415940,
                "delay": 0,
                "platform": "11",
                "prognosis": null
              },
              "duration": "00d00:29:00",
              "transfers": 0,
              "products": ["IC 8"]
            }
          ]
        }
        """

        StubSBBURLProtocol.handlerBox.set { request in
            if let url = request.url {
                recordedURLs.append(url)
            }
            let response = HTTPURLResponse(
                url: request.url ?? URL(string: "https://transport.opendata.ch/v1/connections")!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )!
            return (response, Data(payload.utf8))
        }
        defer { StubSBBURLProtocol.handlerBox.set(nil) }

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubSBBURLProtocol.self]
        let service = SBBTransportService(httpClient: HTTPClient(session: URLSession(configuration: config)))

        let filtered = try await service.fetchConnections(
            from: "Bern",
            to: "Zürich HB",
            arrivalTime: "07:39",
            limit: 5
        )
        XCTAssertEqual(filtered.map(\.primaryProduct), ["IC 8", "IC 1"])

        let firstURL = try XCTUnwrap(recordedURLs.all().first)
        let firstComponents = try XCTUnwrap(URLComponents(url: firstURL, resolvingAgainstBaseURL: false))
        let firstQuery = Dictionary(
            uniqueKeysWithValues: (firstComponents.queryItems ?? []).map { ($0.name, $0.value ?? "") }
        )
        XCTAssertEqual(firstQuery["time"], "07:39")
        XCTAssertEqual(firstQuery["isArrivalTime"], "1")
        XCTAssertEqual(firstQuery["limit"], "5")

        let unfiltered = try await service.fetchConnections(
            from: "Bern",
            to: "Zürich HB",
            arrivalTime: nil,
            limit: 5
        )
        XCTAssertEqual(unfiltered.map(\.primaryProduct), ["IC 1", "IR 16", "IC 8"])

        let secondURL = try XCTUnwrap(recordedURLs.all().last)
        let secondComponents = try XCTUnwrap(URLComponents(url: secondURL, resolvingAgainstBaseURL: false))
        let secondQueryNames = Set((secondComponents.queryItems ?? []).map(\.name))
        XCTAssertFalse(secondQueryNames.contains("isArrivalTime"))
        XCTAssertFalse(secondQueryNames.contains("time"))
    }

    func testDecodesOpenMeteoGeocodingAndForecast() throws {
        let geoJSON = """
        {
          "results": [
            {
              "id": 2661552,
              "name": "Bern",
              "latitude": 46.94809,
              "longitude": 7.44744,
              "country_code": "CH",
              "admin1": "Bern"
            }
          ]
        }
        """
        let geo = try JSONDecoder().decode(OpenMeteoGeocodingResponse.self, from: Data(geoJSON.utf8))
        XCTAssertEqual(geo.results?.first?.name, "Bern")
        XCTAssertEqual(geo.results?.first?.toSavedPlace().subtitle, "Bern, CH")

        let forecastJSON = """
        {
          "current": {
            "temperature_2m": 6.4,
            "apparent_temperature": 4.1,
            "weather_code": 2,
            "wind_speed_10m": 11.2,
            "precipitation": 0.0
          },
          "daily": {
            "weather_code": [2],
            "temperature_2m_max": [8.5],
            "temperature_2m_min": [1.5],
            "precipitation_probability_max": [20]
          }
        }
        """
        let forecast = try JSONDecoder().decode(OpenMeteoForecastResponse.self, from: Data(forecastJSON.utf8))
        XCTAssertEqual(forecast.current?.temperature_2m ?? 0, 6.4, accuracy: 0.01)
        XCTAssertEqual(forecast.daily?.precipitation_probability_max?.first, 20)
        XCTAssertEqual(WeatherConditionMapper.sfSymbol(for: 0), "sun.max.fill")
        XCTAssertEqual(WeatherConditionMapper.description(for: 2, language: .german), "Teilweise bewölkt")
        XCTAssertEqual(WeatherConditionMapper.description(for: 2, language: .english), "Partly cloudy")
    }

    func testCalendarAggregatorIncludesOutlookAndManualExams() {
        let now = Date(timeIntervalSince1970: 1_795_400_000)
        let deviceEvent = DeviceCalendarEvent(
            id: "ev-1",
            calendarID: "cal-outlook",
            calendarTitle: "Outlook Arbeit",
            title: "Standup & Sprint Review",
            location: "Teams",
            notes: nil,
            startDate: now,
            endDate: now.addingTimeInterval(1800),
            isAllDay: false,
            isOutlookSource: true,
            url: nil
        )
        let manualExam = ManualExamEntry(
            id: "mex-1",
            title: "Algebra Prüfung 2",
            subject: "Mathematik",
            date: now.addingTimeInterval(3600),
            location: "Zi. 308"
        )

        let events = CalendarAggregator.buildUnifiedEvents(
            extranet: nil,
            moodle: nil,
            icsEvents: [],
            includeExtranetSchoolDays: false,
            deviceEvents: [deviceEvent],
            manualExams: [manualExam],
            now: now
        )

        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(events[0].source, .outlook)
        XCTAssertEqual(events[1].category, .exam)
        XCTAssertEqual(events[1].title, "Algebra Prüfung 2")
    }

    func testDisplayPreferencesBackwardsCompatibleDecode() throws {
        let legacyJSON = """
        {
          "language": "en",
          "appearance": "dark",
          "defaultCalendarMode": "week",
          "icsTimetableURL": "",
          "showExtranetSchoolDays": false
        }
        """
        let prefs = try JSONDecoder().decode(DisplayPreferences.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(prefs.language, .english)
        XCTAssertEqual(prefs.appearance, .dark)
        XCTAssertEqual(prefs.defaultCalendarMode, .week)
        XCTAssertFalse(prefs.showExtranetSchoolDays)
        XCTAssertEqual(prefs.dashboardWidgets.count, DashboardWidgetKind.defaultOrder.count)
        XCTAssertEqual(prefs.commute.mode, .sbbAPI)
        XCTAssertNil(prefs.weather.homePlace)
    }

    func testFilterDepartingFromStrictlyKeepsOnOrAfterAndSortsEarliestFirst() throws {
        let zurichTZ = try XCTUnwrap(TimeZone(identifier: "Europe/Zurich"))

        let conn1658 = makeConnection(product: "1658", depTimestamp: 1795449480, arrTimestamp: 1795450740)
        let conn1704 = makeConnection(product: "1704", depTimestamp: 1795449840, arrTimestamp: 1795450860)
        let conn1735 = makeConnection(product: "1735", depTimestamp: 1795451700, arrTimestamp: 1795452480)
        let conn1705 = makeConnection(product: "1705", depTimestamp: 1795449900, arrTimestamp: 1795451700)
        let conn1719 = makeConnection(product: "1719", depTimestamp: 1795450740, arrTimestamp: 1795452480)
        let connNil = makeConnection(product: "NIL", depTimestamp: nil, arrTimestamp: 1795451700)

        let filtered = SBBTransportService.filterDepartingFrom(
            connections: [conn1658, conn1704, conn1735, conn1705, conn1719, connNil],
            targetHHmm: "17:05",
            timeZone: zurichTZ
        )
        XCTAssertEqual(filtered.map(\.primaryProduct), ["1705", "1719", "1735"])

        let onlyEarly = SBBTransportService.filterDepartingFrom(
            connections: [conn1658, conn1704],
            targetHHmm: "17:05",
            timeZone: zurichTZ
        )
        XCTAssertTrue(onlyEarly.isEmpty)

        let isoEarly = makeConnection(
            product: "ISO1704",
            depISO: "2026-11-23T17:04:00+0100",
            arrISO: "2026-11-23T17:30:00+0100"
        )
        let isoOnTime = makeConnection(
            product: "ISO1705",
            depISO: "2026-11-23T17:05:00+0100",
            arrISO: "2026-11-23T17:32:00+0100"
        )
        let isoLater = makeConnection(
            product: "ISO1721",
            depISO: "2026-11-23T17:21:00+0100",
            arrISO: "2026-11-23T17:48:00+0100"
        )
        let isoFiltered = SBBTransportService.filterDepartingFrom(
            connections: [isoLater, isoEarly, isoOnTime],
            targetHHmm: "17:05",
            timeZone: zurichTZ
        )
        XCTAssertEqual(isoFiltered.map(\.primaryProduct), ["ISO1705", "ISO1721"])
    }

    func testFetchConnectionsWithEveningDepartureTimeSendsQueryParamsAndFilters() async throws {
        let recordedURLs = LockedRecorder<URL>()
        let payload = """
        {
          "connections": [
            {
              "from": {
                "station": { "id": "8503001", "name": "Zürich Altstetten" },
                "departure": "2026-11-23T17:04:00+0100",
                "departureTimestamp": 1795449840,
                "delay": 0,
                "platform": "2",
                "prognosis": null
              },
              "to": {
                "station": { "id": "8507000", "name": "Bern" },
                "arrival": "2026-11-23T18:10:00+0100",
                "arrivalTimestamp": 1795453800,
                "delay": 0,
                "platform": "7",
                "prognosis": null
              },
              "duration": "00d01:06:00",
              "transfers": 1,
              "products": ["S12"]
            },
            {
              "from": {
                "station": { "id": "8503001", "name": "Zürich Altstetten" },
                "departure": "2026-11-23T17:19:00+0100",
                "departureTimestamp": 1795450740,
                "delay": 0,
                "platform": "4",
                "prognosis": null
              },
              "to": {
                "station": { "id": "8507000", "name": "Bern" },
                "arrival": "2026-11-23T18:24:00+0100",
                "arrivalTimestamp": 1795454640,
                "delay": 0,
                "platform": "6",
                "prognosis": null
              },
              "duration": "00d01:05:00",
              "transfers": 1,
              "products": ["IR 36"]
            },
            {
              "from": {
                "station": { "id": "8503001", "name": "Zürich Altstetten" },
                "departure": "2026-11-23T17:05:00+0100",
                "departureTimestamp": 1795449900,
                "delay": 0,
                "platform": "3",
                "prognosis": null
              },
              "to": {
                "station": { "id": "8507000", "name": "Bern" },
                "arrival": "2026-11-23T18:11:00+0100",
                "arrivalTimestamp": 1795453860,
                "delay": 0,
                "platform": "5",
                "prognosis": null
              },
              "duration": "00d01:06:00",
              "transfers": 1,
              "products": ["S5"]
            }
          ]
        }
        """

        StubSBBURLProtocol.handlerBox.set { request in
            if let url = request.url {
                recordedURLs.append(url)
            }
            let response = HTTPURLResponse(
                url: request.url ?? URL(string: "https://transport.opendata.ch/v1/connections")!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )!
            return (response, Data(payload.utf8))
        }
        defer { StubSBBURLProtocol.handlerBox.set(nil) }

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubSBBURLProtocol.self]
        let service = SBBTransportService(httpClient: HTTPClient(session: URLSession(configuration: config)))

        let evening = try await service.fetchConnections(
            from: "Zürich Altstetten",
            to: "Bern",
            time: "17:05",
            isArrivalTime: false,
            limit: 5
        )
        XCTAssertEqual(evening.map(\.primaryProduct), ["S5", "IR 36"])

        let requestURL = try XCTUnwrap(recordedURLs.all().first)
        let components = try XCTUnwrap(URLComponents(url: requestURL, resolvingAgainstBaseURL: false))
        let query = Dictionary(
            uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") }
        )
        XCTAssertEqual(query["from"], "Zürich Altstetten")
        XCTAssertEqual(query["to"], "Bern")
        XCTAssertEqual(query["time"], "17:05")
        XCTAssertEqual(query["isArrivalTime"], "0")
        XCTAssertEqual(query["limit"], "5")
    }

    func testBBCCampusMetadataAndWeatherPlaces() {
        XCTAssertEqual(BBCCampus.allCases, [.bern, .zurich, .stGallen])

        let bern = BBCCampus.bern
        XCTAssertEqual(bern.id, "bern")
        XCTAssertEqual(bern.displayName, "Bbc Bern")
        XCTAssertEqual(bern.city, "Bern")
        XCTAssertEqual(bern.postalCode, "3018")
        XCTAssertEqual(bern.workplaceLabel, "3018 Bern")
        XCTAssertEqual(bern.district, "3018 Bern")
        XCTAssertEqual(bern.streetAddress, "Bahnhöheweg 70, 3018 Bern")
        XCTAssertEqual(bern.latitude, 46.937485, accuracy: 0.000001)
        XCTAssertEqual(bern.longitude, 7.395237, accuracy: 0.000001)
        XCTAssertEqual(bern.nearestSBBStation, "Bern Bümpliz Süd")
        XCTAssertEqual(bern.nearestSBBStationID, "8504106")
        XCTAssertEqual(
            bern.weatherPlace,
            SavedWeatherPlace(
                id: "bbc-bern",
                name: "3018 Bern",
                region: "3018 Bern",
                countryCode: "CH",
                latitude: 46.937485,
                longitude: 7.395237,
                postalCode: "3018"
            )
        )

        let zurich = BBCCampus.zurich
        XCTAssertEqual(zurich.id, "zurich")
        XCTAssertEqual(zurich.displayName, "Bbc Zürich")
        XCTAssertEqual(zurich.city, "Zürich")
        XCTAssertEqual(zurich.postalCode, "8048")
        XCTAssertEqual(zurich.workplaceLabel, "8048 Zürich")
        XCTAssertEqual(zurich.district, "8048 Zürich")
        XCTAssertEqual(zurich.streetAddress, "Max-Högger-Strasse 2, 8048 Zürich")
        XCTAssertEqual(zurich.latitude, 47.391484, accuracy: 0.000001)
        XCTAssertEqual(zurich.longitude, 8.488963, accuracy: 0.000001)
        XCTAssertEqual(zurich.nearestSBBStation, "Zürich Altstetten")
        XCTAssertEqual(zurich.nearestSBBStationID, "8503001")
        XCTAssertEqual(
            zurich.weatherPlace,
            SavedWeatherPlace(
                id: "bbc-zurich",
                name: "8048 Zürich",
                region: "8048 Zürich",
                countryCode: "CH",
                latitude: 47.391484,
                longitude: 8.488963,
                postalCode: "8048"
            )
        )

        let stGallen = BBCCampus.stGallen
        XCTAssertEqual(stGallen.id, "stGallen")
        XCTAssertEqual(stGallen.displayName, "Bbc St. Gallen")
        XCTAssertEqual(stGallen.city, "St. Gallen")
        XCTAssertEqual(stGallen.postalCode, "9000")
        XCTAssertEqual(stGallen.workplaceLabel, "9000 St. Gallen")
        XCTAssertEqual(stGallen.district, "9000 St. Gallen")
        XCTAssertEqual(stGallen.streetAddress, "Bogenstrasse 9, 9000 St. Gallen")
        XCTAssertEqual(stGallen.latitude, 47.423177, accuracy: 0.000001)
        XCTAssertEqual(stGallen.longitude, 9.369896, accuracy: 0.000001)
        XCTAssertEqual(stGallen.nearestSBBStation, "St. Gallen")
        XCTAssertEqual(stGallen.nearestSBBStationID, "8506302")
        XCTAssertEqual(
            stGallen.weatherPlace,
            SavedWeatherPlace(
                id: "bbc-stGallen",
                name: "9000 St. Gallen",
                region: "9000 St. Gallen",
                countryCode: "CH",
                latitude: 47.423177,
                longitude: 9.369896,
                postalCode: "9000"
            )
        )
    }

    func testCommutePreferencesBackwardsCompatibleDecode() throws {
        let legacyCommuteJSON = """
        {
          "mode": "sbbAPI",
          "homeStation": "Bern",
          "workplaceStation": "Zürich HB",
          "reverseDirection": true,
          "manualTrains": []
        }
        """
        let commute = try JSONDecoder().decode(CommutePreferences.self, from: Data(legacyCommuteJSON.utf8))
        XCTAssertEqual(commute.mode, .sbbAPI)
        XCTAssertEqual(commute.homeStation, "Bern")
        XCTAssertEqual(commute.workplaceStation, "Zürich HB")
        XCTAssertTrue(commute.reverseDirection)
        XCTAssertEqual(commute.activePeriod, .evening)
        XCTAssertTrue(commute.useTargetArrivalTime)
        XCTAssertTrue(commute.useMorningArrivalTime)
        XCTAssertEqual(commute.targetArrivalTime, "07:39")
        XCTAssertEqual(commute.morningArrivalTime, "07:39")
        XCTAssertTrue(commute.useEveningDepartureTime)
        XCTAssertEqual(commute.eveningDepartureTime, "17:05")

        let legacyDisplayJSON = """
        {
          "language": "de",
          "commute": {
            "homeStation": "Olten",
            "workplaceStation": "Bern"
          }
        }
        """
        let prefs = try JSONDecoder().decode(DisplayPreferences.self, from: Data(legacyDisplayJSON.utf8))
        XCTAssertEqual(prefs.commute.homeStation, "Olten")
        XCTAssertEqual(prefs.commute.workplaceStation, "Bern")
        XCTAssertEqual(prefs.commute.activePeriod, .morning)
        XCTAssertTrue(prefs.commute.useTargetArrivalTime)
        XCTAssertEqual(prefs.commute.targetArrivalTime, "07:39")
        XCTAssertTrue(prefs.commute.useEveningDepartureTime)
        XCTAssertEqual(prefs.commute.eveningDepartureTime, "17:05")

        var configured = commute
        configured.selectedCampus = .zurich
        configured.useTargetArrivalTime = true
        configured.targetArrivalTime = "08:15"
        configured.eveningDepartureTime = "17:20"
        let encoded = try JSONEncoder().encode(configured)
        let roundTripped = try JSONDecoder().decode(CommutePreferences.self, from: encoded)
        XCTAssertEqual(roundTripped, configured)
    }

    func testCommutePreferencesLegacyMigrationFromTargetArrivalAndReverseDirection() throws {
        let v2EveningDisabledMorningJSON = """
        {
          "mode": "sbbAPI",
          "homeStation": "Olten",
          "workplaceStation": "Bern Bümpliz Süd",
          "reverseDirection": true,
          "useTargetArrivalTime": false,
          "targetArrivalTime": "08:05"
        }
        """
        let migratedEvening = try JSONDecoder().decode(
            CommutePreferences.self,
            from: Data(v2EveningDisabledMorningJSON.utf8)
        )
        XCTAssertEqual(migratedEvening.activePeriod, .evening)
        XCTAssertTrue(migratedEvening.reverseDirection)
        XCTAssertFalse(migratedEvening.useMorningArrivalTime)
        XCTAssertFalse(migratedEvening.useTargetArrivalTime)
        XCTAssertEqual(migratedEvening.morningArrivalTime, "08:05")
        XCTAssertEqual(migratedEvening.targetArrivalTime, "08:05")
        XCTAssertEqual(migratedEvening.activeFromStation, "Bern Bümpliz Süd")
        XCTAssertEqual(migratedEvening.activeToStation, "Olten")
        XCTAssertEqual(migratedEvening.activeQueryTime, "17:05")
        XCTAssertFalse(migratedEvening.activeQueryIsArrival)

        var toggled = migratedEvening
        toggled.reverseDirection.toggle()
        XCTAssertEqual(toggled.activePeriod, .morning)
        XCTAssertFalse(toggled.reverseDirection)
        XCTAssertEqual(toggled.activeFromStation, "Olten")
        XCTAssertEqual(toggled.activeToStation, "Bern Bümpliz Süd")
        XCTAssertNil(toggled.activeQueryTime)
        XCTAssertTrue(toggled.activeQueryIsArrival)

        toggled.useMorningArrivalTime = true
        XCTAssertEqual(toggled.activeQueryTime, "08:05")

        let v2MorningJSON = """
        {
          "homeStation": "Winterthur",
          "workplaceStation": "St. Gallen",
          "reverseDirection": false,
          "useTargetArrivalTime": true,
          "targetArrivalTime": "07:35"
        }
        """
        let migratedMorning = try JSONDecoder().decode(
            CommutePreferences.self,
            from: Data(v2MorningJSON.utf8)
        )
        XCTAssertEqual(migratedMorning.activePeriod, .morning)
        XCTAssertTrue(migratedMorning.useMorningArrivalTime)
        XCTAssertEqual(migratedMorning.morningArrivalTime, "07:35")
        XCTAssertEqual(migratedMorning.activeQueryTime, "07:35")
        XCTAssertTrue(migratedMorning.activeQueryIsArrival)
    }

    private func makeConnection(
        product: String,
        depTimestamp: Int? = nil,
        arrTimestamp: Int? = nil,
        depISO: String? = nil,
        arrISO: String? = nil
    ) -> SBBConnection {
        SBBConnection(
            from: SBBCheckpoint(
                station: SBBStation(id: nil, name: "Bern"),
                departure: depISO,
                departureTimestamp: depTimestamp,
                arrival: nil,
                arrivalTimestamp: nil,
                delay: nil,
                platform: nil,
                prognosis: nil
            ),
            to: SBBCheckpoint(
                station: SBBStation(id: nil, name: "Zürich HB"),
                departure: nil,
                departureTimestamp: nil,
                arrival: arrISO,
                arrivalTimestamp: arrTimestamp,
                delay: nil,
                platform: nil,
                prognosis: nil
            ),
            duration: "00d00:30:00",
            transfers: 0,
            products: [product]
        )
    }

    func testSBBJourneyDisplayLineIgnoresNumericRunIDsAndFormatsSwissCategories() throws {
        let json = """
        {
          "connections": [
            {
              "from": {
                "station": { "id": "8507000", "name": "Bern" },
                "departure": "2026-11-23T06:02:00+0100",
                "departureTimestamp": 1795410120,
                "platform": "1!",
                "prognosis": { "platform": "2!", "departure": null, "arrival": null }
              },
              "to": {
                "station": { "id": "8503001", "name": "Zürich Altstetten" },
                "arrival": "2026-11-23T07:14:00+0100",
                "arrivalTimestamp": 1795414440,
                "platform": "3"
              },
              "duration": "00d01:12:00",
              "transfers": 1,
              "products": ["IC 8", "S5"],
              "sections": [
                {
                  "journey": { "name": "000805", "category": "IC", "number": "8", "to": "Romanshorn" },
                  "departure": {
                    "station": { "id": "8507000", "name": "Bern" },
                    "platform": "1",
                    "prognosis": { "platform": "1", "departure": null, "arrival": null }
                  },
                  "arrival": {
                    "station": { "id": "8503000", "name": "Zürich HB" },
                    "platform": "34"
                  }
                },
                {
                  "journey": { "name": "018524", "category": "S", "number": "5", "to": "Zug" },
                  "departure": {
                    "station": { "id": "8503000", "name": "Zürich HB" },
                    "platform": "41/42"
                  },
                  "arrival": {
                    "station": { "id": "8503001", "name": "Zürich Altstetten" },
                    "platform": "3"
                  }
                }
              ]
            },
            {
              "from": {
                "station": { "id": "8591299", "name": "Zürich, Paradeplatz" },
                "departure": "2026-11-23T07:14:00+0100",
                "departureTimestamp": 1795414440,
                "platform": null
              },
              "to": {
                "station": { "id": "8503001", "name": "Zürich Altstetten" },
                "arrival": "2026-11-23T07:35:00+0100",
                "arrivalTimestamp": 1795415700,
                "platform": "3"
              },
              "duration": "00d00:21:00",
              "transfers": 0,
              "products": ["S11"],
              "sections": [
                {
                  "walk": { "duration": 900 },
                  "departure": { "station": { "id": "8591299", "name": "Zürich, Paradeplatz" } },
                  "arrival": { "station": { "id": "8503000", "name": "Zürich HB" } }
                },
                {
                  "journey": { "name": "019126", "category": "S", "number": "11", "to": "Aarau" },
                  "departure": {
                    "station": { "id": "8503000", "name": "Zürich HB" },
                    "platform": "41/42"
                  },
                  "arrival": {
                    "station": { "id": "8503001", "name": "Zürich Altstetten" },
                    "platform": "3"
                  }
                }
              ]
            }
          ]
        }
        """

        let decoded = try JSONDecoder().decode(SBBConnectionsResponse.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.connections.count, 2)

        let first = decoded.connections[0]
        XCTAssertEqual(first.primaryProduct, "IC 8")
        XCTAssertEqual(first.sections?[0].journey?.displayLine, "IC 8")
        XCTAssertEqual(first.sections?[1].journey?.displayLine, "S5")
        XCTAssertEqual(first.from.effectivePlatform, "2")
        XCTAssertTrue(first.from.isPlatformChanged)
        XCTAssertFalse(first.sections?[0].departure.isPlatformChanged ?? true)
        XCTAssertEqual(SBBJourney(name: "002357", category: "IR", number: "35", to: "Zürich HB").displayLine, "IR 35")
        XCTAssertEqual(SBBJourney(name: "019224", category: "S", number: "12", to: "Brugg AG").displayLine, "S12")
        XCTAssertEqual(SBBJourney(name: "004749", category: "T", number: "2", to: "Schlieren").displayLine, "Tram 2")
        XCTAssertEqual(SBBJourney(name: "069076", category: "B", number: "869", to: "Wetzikon").displayLine, "Bus 869")
        XCTAssertEqual(SBBJourney(name: "000805", category: nil, number: nil, to: nil).displayLine, "SBB")
        XCTAssertEqual(SBBJourney(name: "004511", category: "RE", number: "004511", to: "Zürich HB").displayLine, "RE")
        XCTAssertEqual(SBBJourney(name: "002155", category: "IR", number: "002155", to: "Zürich Flughafen").displayLine, "IR")
        XCTAssertEqual(SBBJourney(name: "004759", category: "RE", number: "004759", to: "Zürich HB").displayLine(fallbackProduct: "RE12"), "RE 12")
        XCTAssertEqual(SBBJourney(name: "9206", category: "TGV", number: "9206", to: "Paris").displayLine, "TGV 9206")
        XCTAssertEqual(SBBJourney(name: "000956", category: "IC", number: "61", to: "Basel SBB").displayLine, "IC 61")

        let walkFirst = decoded.connections[1]
        XCTAssertEqual(walkFirst.primaryProduct, "S11")
        XCTAssertEqual(walkFirst.effectiveDeparturePlatform, "41/42")
        XCTAssertFalse(walkFirst.isDeparturePlatformChanged)
    }
}

private final class LockedRecorder<Element: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [Element] = []

    func append(_ item: Element) {
        lock.lock()
        defer { lock.unlock() }
        items.append(item)
    }

    func all() -> [Element] {
        lock.lock()
        defer { lock.unlock() }
        return items
    }
}

private final class StubHandlerBox: @unchecked Sendable {
    private let lock = NSLock()
    private var handler: (@Sendable (URLRequest) throws -> (HTTPURLResponse, Data))?

    func set(_ newHandler: (@Sendable (URLRequest) throws -> (HTTPURLResponse, Data))?) {
        lock.lock()
        defer { lock.unlock() }
        handler = newHandler
    }

    func get() -> (@Sendable (URLRequest) throws -> (HTTPURLResponse, Data))? {
        lock.lock()
        defer { lock.unlock() }
        return handler
    }
}

private final class StubSBBURLProtocol: URLProtocol {
    static let handlerBox = StubHandlerBox()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handlerBox.get() else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }

        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
