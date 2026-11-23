import Foundation

/// Weather client backed by Open-Meteo geocoding and forecast APIs (no API key required).
final class OpenMeteoWeatherService: Sendable {
    private let httpClient: HTTPClient

    init(httpClient: HTTPClient) {
        self.httpClient = httpClient
    }

    func searchLocations(query: String, language: AppLanguage) async throws -> [SavedWeatherPlace] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")
        components?.queryItems = [
            URLQueryItem(name: "name", value: trimmed),
            URLQueryItem(name: "count", value: "6"),
            URLQueryItem(name: "language", value: language.rawValue),
            URLQueryItem(name: "format", value: "json")
        ]
        guard let url = components?.url else { throw HTTPError.invalidURL }

        let data = try await httpClient.getData(from: url)
        do {
            let decoded = try JSONDecoder().decode(OpenMeteoGeocodingResponse.self, from: data)
            return (decoded.results ?? []).map { $0.toSavedPlace() }
        } catch {
            throw HTTPError.decodingFailed(error.localizedDescription)
        }
    }

    func fetchWeather(for place: SavedWeatherPlace) async throws -> WeatherSnapshot {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        components?.queryItems = [
            URLQueryItem(name: "latitude", value: String(place.latitude)),
            URLQueryItem(name: "longitude", value: String(place.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,weather_code,wind_speed_10m,precipitation"),
            URLQueryItem(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"),
            URLQueryItem(name: "timezone", value: "Europe/Zurich"),
            URLQueryItem(name: "forecast_days", value: "1")
        ]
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
                fetchedAt: Date()
            )
        } catch let error as HTTPError {
            throw error
        } catch {
            throw HTTPError.decodingFailed(error.localizedDescription)
        }
    }
}
