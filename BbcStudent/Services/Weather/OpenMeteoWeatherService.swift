import Foundation

/// Weather client backed by official MeteoSwiss (`plzDetail` + Open-Meteo `meteoswiss_icon_seamless` ICON-CH)
/// and Open-Meteo geocoding (no API key required).
final class OpenMeteoWeatherService: Sendable {
    private let httpClient: HTTPClient

    init(httpClient: HTTPClient) {
        self.httpClient = httpClient
    }

    func searchLocations(query: String, language: AppLanguage) async throws -> [SavedWeatherPlace] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let preferredPLZ = Self.extractSwissPostalCode(from: trimmed)
        let primaryResults = try await performGeocodingSearch(query: trimmed, language: language)
        if !primaryResults.isEmpty {
            return primaryResults.map { $0.toSavedPlace(preferredPostalCode: preferredPLZ) }
        }

        // If the user typed "8048 Zürich" together, retry geocoding with the city portion while preserving "8048".
        if let preferredPLZ {
            let strippedCity = trimmed
                .replacingOccurrences(of: preferredPLZ, with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !strippedCity.isEmpty {
                let fallbackResults = try await performGeocodingSearch(query: strippedCity, language: language)
                return fallbackResults.map { $0.toSavedPlace(preferredPostalCode: preferredPLZ) }
            }
        }

        return []
    }

    func fetchWeather(for place: SavedWeatherPlace) async throws -> WeatherSnapshot {
        if let plz = Self.validatedSwissPostalCode(for: place) {
            if let meteoSwissSnapshot = try? await fetchMeteoSwissPLZWeather(postalCode: plz, place: place) {
                return meteoSwissSnapshot
            }
            try Task.checkCancellation()
        }

        do {
            return try await fetchOpenMeteoForecast(for: place, model: "meteoswiss_icon_seamless", sourceLabel: "MeteoSwiss")
        } catch HTTPError.decodingFailed {
            // Outside the Alpine ICON-CH domain, fall back cleanly to Open-Meteo's global forecast model.
            return try await fetchOpenMeteoForecast(for: place, model: nil, sourceLabel: "Open-Meteo")
        } catch HTTPError.httpStatus(400, _) {
            return try await fetchOpenMeteoForecast(for: place, model: nil, sourceLabel: "Open-Meteo")
        }
    }

    private func performGeocodingSearch(query: String, language: AppLanguage) async throws -> [OpenMeteoGeocodingResult] {
        var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")
        components?.queryItems = [
            URLQueryItem(name: "name", value: query),
            URLQueryItem(name: "count", value: "6"),
            URLQueryItem(name: "language", value: language.rawValue),
            URLQueryItem(name: "format", value: "json")
        ]
        guard let url = components?.url else { throw HTTPError.invalidURL }

        let data = try await httpClient.getData(from: url)
        do {
            let decoded = try JSONDecoder().decode(OpenMeteoGeocodingResponse.self, from: data)
            return decoded.results ?? []
        } catch {
            throw HTTPError.decodingFailed(error.localizedDescription)
        }
    }

    private func fetchMeteoSwissPLZWeather(postalCode: String, place: SavedWeatherPlace) async throws -> WeatherSnapshot {
        var components = URLComponents(string: "https://app-prod-ws.meteoswiss-app.ch/v1/plzDetail")
        components?.queryItems = [
            URLQueryItem(name: "plz", value: "\(postalCode)00")
        ]
        guard let url = components?.url else { throw HTTPError.invalidURL }

        let data = try await httpClient.getData(
            from: url,
            headers: [
                "Accept": "application/json",
                "User-Agent": "BbcStudent/1.0 (iOS)"
            ]
        )
        return try Self.decodeMeteoSwissPLZDetail(data, for: place)
    }

    static func decodeMeteoSwissPLZDetail(_ data: Data, for place: SavedWeatherPlace) throws -> WeatherSnapshot {
        let decoded: MeteoSwissPLZDetailResponse
        do {
            decoded = try JSONDecoder().decode(MeteoSwissPLZDetailResponse.self, from: data)
        } catch {
            throw HTTPError.decodingFailed(error.localizedDescription)
        }

        guard let current = decoded.currentWeather,
              let temperature = current.temperature else {
            throw HTTPError.decodingFailed("Missing MeteoSwiss currentWeather temperature.")
        }

        let today = decoded.forecast?.first
        let rawIcon = current.iconV2 ?? current.icon ?? today?.iconDayV2 ?? today?.iconDay ?? 3
        let wmoCode = WeatherConditionMapper.wmoCode(fromMeteoSwissIcon: rawIcon)
        let precipProb: Int?
        if let explicitProb = today?.precipitationProbability {
            precipProb = explicitProb
        } else if let mm = today?.precipitation, mm == 0 {
            precipProb = 0
        } else {
            precipProb = nil
        }

        return WeatherSnapshot(
            place: place,
            temperatureC: temperature,
            apparentTemperatureC: nil,
            weatherCode: wmoCode,
            highC: today?.temperatureMax,
            lowC: today?.temperatureMin,
            precipitationProbability: precipProb,
            windSpeedKmh: nil,
            fetchedAt: Date(),
            sourceLabel: "MeteoSwiss"
        )
    }

    private func fetchOpenMeteoForecast(
        for place: SavedWeatherPlace,
        model: String?,
        sourceLabel: String
    ) async throws -> WeatherSnapshot {
        var items = [
            URLQueryItem(name: "latitude", value: String(place.latitude)),
            URLQueryItem(name: "longitude", value: String(place.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,weather_code,wind_speed_10m,precipitation"),
            URLQueryItem(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"),
            URLQueryItem(name: "timezone", value: "Europe/Zurich"),
            URLQueryItem(name: "forecast_days", value: "1")
        ]
        if let model {
            items.append(URLQueryItem(name: "models", value: model))
        }

        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        components?.queryItems = items
        guard let url = components?.url else { throw HTTPError.invalidURL }

        let data = try await httpClient.getData(from: url)
        do {
            let decoded = try JSONDecoder().decode(OpenMeteoForecastResponse.self, from: data)
            guard let current = decoded.current else {
                throw HTTPError.decodingFailed("Missing current weather block.")
            }
            return WeatherSnapshot(
                place: place,
                temperatureC: current.temperature_2m,
                apparentTemperatureC: current.apparent_temperature,
                weatherCode: current.weather_code,
                highC: decoded.daily?.temperature_2m_max?.first,
                lowC: decoded.daily?.temperature_2m_min?.first,
                precipitationProbability: decoded.daily?.precipitation_probability_max?.first,
                windSpeedKmh: current.wind_speed_10m,
                fetchedAt: Date(),
                sourceLabel: sourceLabel
            )
        } catch let error as HTTPError {
            throw error
        } catch {
            throw HTTPError.decodingFailed(error.localizedDescription)
        }
    }

    private static func validatedSwissPostalCode(for place: SavedWeatherPlace) -> String? {
        if let code = place.countryCode?.trimmingCharacters(in: .whitespacesAndNewlines),
           !code.isEmpty,
           code.uppercased() != "CH" {
            return nil
        }
        if let raw = place.postalCode?.trimmingCharacters(in: .whitespacesAndNewlines),
           OpenMeteoGeocodingResult.isFourDigitSwissPostalCode(raw) {
            return raw
        }
        return extractSwissPostalCode(from: place.name)
    }

    static func extractSwissPostalCode(from text: String) -> String? {
        let tokens = text.components(separatedBy: CharacterSet.alphanumerics.inverted)
        return tokens.first { OpenMeteoGeocodingResult.isFourDigitSwissPostalCode($0) }
    }
}
