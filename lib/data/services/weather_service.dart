import 'dart:convert';
import 'dart:typed_data';

import '../../core/core.dart';
import '../../domain/domain.dart';
import '../networking/http_client.dart';

typedef OpenMeteoWeatherService = WeatherService;

/// Weather client backed by official MeteoSwiss (`plzDetail` + Open-Meteo `meteoswiss_icon_seamless` ICON-CH)
/// and Open-Meteo geocoding (no API key required).
class WeatherService {
  WeatherService({required HttpClient httpClient}) : _httpClient = httpClient;

  final HttpClient _httpClient;

  Future<List<SavedWeatherPlace>> searchLocations(
    String query, {
    AppLanguage language = AppLanguage.german,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    final preferredPLZ = extractSwissPostalCode(trimmed);
    final primaryResults = await _performGeocodingSearch(
      query: trimmed,
      language: language,
    );
    if (primaryResults.isNotEmpty) {
      return primaryResults
          .map((r) => r.toSavedPlace(preferredPostalCode: preferredPLZ))
          .toList();
    }

    // If the user typed "8048 Zürich" together, retry geocoding with the city portion while preserving "8048".
    if (preferredPLZ != null) {
      final strippedCity = trimmed.replaceAll(preferredPLZ, '').trim();
      if (strippedCity.isNotEmpty) {
        final fallbackResults = await _performGeocodingSearch(
          query: strippedCity,
          language: language,
        );
        return fallbackResults
            .map((r) => r.toSavedPlace(preferredPostalCode: preferredPLZ))
            .toList();
      }
    }

    return const [];
  }

  Future<WeatherSnapshot> fetchWeather(SavedWeatherPlace place) async {
    final plz = _validatedSwissPostalCode(place);
    if (plz != null) {
      try {
        return await _fetchMeteoSwissPLZWeather(postalCode: plz, place: place);
      } on HttpError catch (e) {
        if (e.kind == HttpErrorKind.cancelled) rethrow;
      } catch (_) {}
    }

    try {
      return await _fetchOpenMeteoForecast(
        place: place,
        model: 'meteoswiss_icon_seamless',
        sourceLabel: 'MeteoSwiss',
      );
    } on HttpError catch (e) {
      if (e.kind == HttpErrorKind.cancelled) rethrow;
      if (e.kind == HttpErrorKind.decodingFailed ||
          e.kind == HttpErrorKind.httpStatus) {
        return _fetchOpenMeteoForecast(
          place: place,
          model: null,
          sourceLabel: 'Open-Meteo',
        );
      }
      rethrow;
    }
  }

  Future<List<OpenMeteoGeocodingResult>> _performGeocodingSearch({
    required String query,
    required AppLanguage language,
  }) async {
    final url = Uri.parse('https://geocoding-api.open-meteo.com/v1/search')
        .replace(
      queryParameters: {
        'name': query,
        'count': '6',
        'language': language.code,
        'format': 'json',
      },
    );

    final data = await _httpClient.getData(url);
    try {
      final decoded = jsonDecode(utf8.decode(data));
      if (decoded is! Map<String, dynamic>) {
        throw const HttpError.decodingFailed('Expected geocoding JSON object.');
      }
      return OpenMeteoGeocodingResponse.fromJson(decoded).results ?? const [];
    } on HttpError {
      rethrow;
    } catch (e) {
      throw HttpError.decodingFailed(e.toString());
    }
  }

  Future<WeatherSnapshot> _fetchMeteoSwissPLZWeather({
    required String postalCode,
    required SavedWeatherPlace place,
  }) async {
    final url = Uri.parse('https://app-prod-ws.meteoswiss-app.ch/v1/plzDetail')
        .replace(queryParameters: {'plz': '${postalCode}00'});

    final data = await _httpClient.getData(
      url,
      headers: const {
        'Accept': 'application/json',
        'User-Agent': 'BbcStudent/1.0 (Flutter)',
      },
    );
    return decodeMeteoSwissPLZDetail(data, place: place);
  }

  static WeatherSnapshot decodeMeteoSwissPLZDetail(
    Uint8List data, {
    required SavedWeatherPlace place,
  }) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(data));
    } catch (e) {
      throw HttpError.decodingFailed(e.toString());
    }
    if (decoded is! Map<String, dynamic>) {
      throw const HttpError.decodingFailed('Expected MeteoSwiss JSON object.');
    }

    try {
      final currentRaw = decoded['currentWeather'];
      if (currentRaw is! Map) {
        throw const HttpError.decodingFailed('Missing MeteoSwiss currentWeather.');
      }
      final currentMap =
          currentRaw.map((k, v) => MapEntry(k.toString(), v));
      final temperature = _flexibleDouble(currentMap['temperature']);
      if (temperature == null) {
        throw const HttpError.decodingFailed(
          'Missing MeteoSwiss currentWeather temperature.',
        );
      }

      final forecastRaw = decoded['forecast'];
      Map<String, dynamic>? todayMap;
      if (forecastRaw is List && forecastRaw.isNotEmpty && forecastRaw.first is Map) {
        todayMap = (forecastRaw.first as Map)
            .map((k, v) => MapEntry(k.toString(), v));
      }

      final rawIcon = _flexibleInt(currentMap['iconV2']) ??
          _flexibleInt(currentMap['icon']) ??
          _flexibleInt(todayMap?['iconDayV2']) ??
          _flexibleInt(todayMap?['iconDay']) ??
          3;
      final wmoCode = WeatherConditionMapper.wmoCodeFromMeteoSwissIcon(rawIcon);

      int? precipProb = _flexibleInt(todayMap?['precipitationProbability']);
      final precipAmount = _flexibleDouble(todayMap?['precipitation']);
      if (precipProb == null && precipAmount == 0) {
        precipProb = 0;
      }

      return WeatherSnapshot(
        place: place,
        temperatureC: temperature,
        apparentTemperatureC: null,
        weatherCode: wmoCode,
        highC: _flexibleDouble(todayMap?['temperatureMax']),
        lowC: _flexibleDouble(todayMap?['temperatureMin']),
        precipitationProbability: precipProb,
        windSpeedKmh: null,
        fetchedAt: DateTime.now().toUtc(),
        sourceLabel: 'MeteoSwiss',
      );
    } on HttpError {
      rethrow;
    } catch (e) {
      throw HttpError.decodingFailed(e.toString());
    }
  }

  Future<WeatherSnapshot> _fetchOpenMeteoForecast({
    required SavedWeatherPlace place,
    required String? model,
    required String sourceLabel,
  }) async {
    final queryParameters = <String, String>{
      'latitude': place.latitude.toString(),
      'longitude': place.longitude.toString(),
      'current':
          'temperature_2m,apparent_temperature,weather_code,wind_speed_10m,precipitation',
      'daily':
          'weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max',
      'timezone': 'Europe/Zurich',
      'forecast_days': '1',
      if (model != null) 'models': model,
    };

    final url = Uri.parse('https://api.open-meteo.com/v1/forecast')
        .replace(queryParameters: queryParameters);

    final data = await _httpClient.getData(url);
    try {
      final decoded = jsonDecode(utf8.decode(data));
      if (decoded is! Map<String, dynamic>) {
        throw const HttpError.decodingFailed('Expected Open-Meteo JSON object.');
      }
      final currentRaw = decoded['current'];
      if (currentRaw is! Map) {
        throw const HttpError.decodingFailed('Missing current weather block.');
      }
      final currentMap = currentRaw.map((k, v) => MapEntry(k.toString(), v));
      final temp = _flexibleDouble(currentMap['temperature_2m']);
      if (temp == null) {
        throw const HttpError.decodingFailed('Missing Open-Meteo temperature_2m.');
      }

      final dailyRaw = decoded['daily'];
      final dailyMap = dailyRaw is Map
          ? dailyRaw.map((k, v) => MapEntry(k.toString(), v))
          : null;

      return WeatherSnapshot(
        place: place,
        temperatureC: temp,
        apparentTemperatureC:
            _flexibleDouble(currentMap['apparent_temperature']),
        weatherCode: _flexibleInt(currentMap['weather_code']) ??
            _firstFlexibleInt(dailyMap?['weather_code']) ??
            3,
        highC: _firstFlexibleDouble(dailyMap?['temperature_2m_max']),
        lowC: _firstFlexibleDouble(dailyMap?['temperature_2m_min']),
        precipitationProbability:
            _firstFlexibleInt(dailyMap?['precipitation_probability_max']),
        windSpeedKmh: _flexibleDouble(currentMap['wind_speed_10m']),
        fetchedAt: DateTime.now().toUtc(),
        sourceLabel: sourceLabel,
      );
    } on HttpError {
      rethrow;
    } catch (e) {
      throw HttpError.decodingFailed(e.toString());
    }
  }

  static double? _flexibleDouble(dynamic raw) {
    if (raw is num) {
      final value = raw.toDouble();
      return value.isFinite ? value : null;
    }
    if (raw is String) {
      final normalized = raw.trim().replaceAll(',', '.');
      if (normalized.isEmpty) return null;
      final value = double.tryParse(normalized);
      return (value != null && value.isFinite) ? value : null;
    }
    return null;
  }

  static int? _flexibleInt(dynamic raw) {
    if (raw is int) return raw;
    if (raw is num) {
      return raw.isFinite ? raw.round() : null;
    }
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return null;
      final direct = int.tryParse(trimmed);
      if (direct != null) return direct;
      final asDouble = _flexibleDouble(trimmed);
      return asDouble?.round();
    }
    return null;
  }

  static double? _firstFlexibleDouble(dynamic raw) {
    if (raw is List && raw.isNotEmpty) {
      return _flexibleDouble(raw.first);
    }
    return null;
  }

  static int? _firstFlexibleInt(dynamic raw) {
    if (raw is List && raw.isNotEmpty) {
      return _flexibleInt(raw.first);
    }
    return null;
  }

  static String? _validatedSwissPostalCode(SavedWeatherPlace place) {
    final code = place.countryCode?.trim();
    if (code != null && code.isNotEmpty && code.toUpperCase() != 'CH') {
      return null;
    }
    final raw = place.postalCode?.trim();
    if (raw != null && OpenMeteoGeocodingResult.isFourDigitSwissPostalCode(raw)) {
      return raw;
    }
    return extractSwissPostalCode(place.name);
  }

  static String? extractSwissPostalCode(String text) {
    final tokens = text.split(RegExp(r'[^a-zA-Z0-9]+'));
    for (final token in tokens) {
      if (OpenMeteoGeocodingResult.isFourDigitSwissPostalCode(token)) {
        return token;
      }
    }
    return null;
  }
}
