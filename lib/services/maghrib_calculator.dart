import 'dart:math' as math;
import '../models/hifz_models.dart';

class CityPreset {
  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final double timezoneOffsetHours;

  const CityPreset({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.timezoneOffsetHours,
  });
}

/// Offline-first astronomical Maghrib (sunset) calculator + city presets.
/// Uses NOAA solar declination & equation of time equations — zero network calls.
class MaghribCalculator {
  static const List<CityPreset> presets = [
    CityPreset(id: 'karachi', name: 'Karachi, PK', latitude: 24.8607, longitude: 67.0011, timezoneOffsetHours: 5.0),
    CityPreset(id: 'lahore', name: 'Lahore, PK', latitude: 31.5204, longitude: 74.3587, timezoneOffsetHours: 5.0),
    CityPreset(id: 'islamabad', name: 'Islamabad, PK', latitude: 33.6844, longitude: 73.0479, timezoneOffsetHours: 5.0),
    CityPreset(id: 'peshawar', name: 'Peshawar, PK', latitude: 34.0151, longitude: 71.5249, timezoneOffsetHours: 5.0),
    CityPreset(id: 'quetta', name: 'Quetta, PK', latitude: 30.1798, longitude: 66.9750, timezoneOffsetHours: 5.0),
    CityPreset(id: 'makkah', name: 'Makkah, SA', latitude: 21.3891, longitude: 39.8579, timezoneOffsetHours: 3.0),
    CityPreset(id: 'madinah', name: 'Madinah, SA', latitude: 24.5247, longitude: 39.5692, timezoneOffsetHours: 3.0),
    CityPreset(id: 'riyadh', name: 'Riyadh, SA', latitude: 24.7136, longitude: 46.6753, timezoneOffsetHours: 3.0),
    CityPreset(id: 'dubai', name: 'Dubai, UAE', latitude: 25.2048, longitude: 55.2708, timezoneOffsetHours: 4.0),
    CityPreset(id: 'dhaka', name: 'Dhaka, BD', latitude: 23.8103, longitude: 90.4125, timezoneOffsetHours: 6.0),
    CityPreset(id: 'delhi', name: 'New Delhi, IN', latitude: 28.6139, longitude: 77.2090, timezoneOffsetHours: 5.5),
    CityPreset(id: 'kuala_lumpur', name: 'Kuala Lumpur, MY', latitude: 3.1390, longitude: 101.6869, timezoneOffsetHours: 8.0),
    CityPreset(id: 'jakarta', name: 'Jakarta, ID', latitude: -6.2088, longitude: 106.8456, timezoneOffsetHours: 7.0),
    CityPreset(id: 'london', name: 'London, UK', latitude: 51.5074, longitude: -0.1278, timezoneOffsetHours: 0.0),
    CityPreset(id: 'toronto', name: 'Toronto, CA', latitude: 43.6532, longitude: -79.3832, timezoneOffsetHours: -5.0),
    CityPreset(id: 'new_york', name: 'New York, US', latitude: 40.7128, longitude: -74.0060, timezoneOffsetHours: -5.0),
  ];

  static CityPreset cityById(String id) {
    return presets.firstWhere(
      (c) => c.id == id,
      orElse: () => presets.first,
    );
  }

  /// Returns Maghrib (sunset) DateTime in local clock time for [date] and [plan].
  static DateTime maghribTimeForPlan(StudyPlan plan, DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    if (plan.maghribMode == MaghribMode.manual) {
      final mins = plan.manualMaghribMinutes.clamp(0, 1439);
      return day.add(Duration(minutes: mins));
    }
    final city = cityById(plan.cityId);
    final mins = calculateSunsetMinutes(
      date: day,
      latitude: city.latitude,
      longitude: city.longitude,
      timezoneOffsetHours: city.timezoneOffsetHours,
    );
    return day.add(Duration(minutes: mins));
  }

  /// Calculates astronomical sunset (standard 90.833 deg zenith) in minutes from midnight.
  static int calculateSunsetMinutes({
    required DateTime date,
    required double latitude,
    required double longitude,
    required double timezoneOffsetHours,
  }) {
    final startOfYear = DateTime.utc(date.year, 1, 1);
    final utcDate = DateTime.utc(date.year, date.month, date.day);
    final dayOfYear = utcDate.difference(startOfYear).inDays + 1;
    final gamma = 2 * math.pi / 365.0 * (dayOfYear - 1 + 0.5);

    // Equation of time (minutes)
    final eqTime = 229.18 *
        (0.000075 +
            0.001868 * math.cos(gamma) -
            0.032077 * math.sin(gamma) -
            0.014615 * math.cos(2 * gamma) -
            0.040849 * math.sin(2 * gamma));

    // Solar declination (radians)
    final decl = 0.006918 -
        0.399912 * math.cos(gamma) +
        0.070257 * math.sin(gamma) -
        0.006758 * math.cos(2 * gamma) +
        0.000907 * math.sin(2 * gamma) -
        0.002697 * math.cos(3 * gamma) +
        0.00148 * math.sin(3 * gamma);

    final latRad = latitude * math.pi / 180.0;
    const zenithRad = 90.833 * math.pi / 180.0;

    final cosHa = (math.cos(zenithRad) / (math.cos(latRad) * math.cos(decl))) -
        (math.tan(latRad) * math.tan(decl));
    final clampedCosHa = cosHa.clamp(-1.0, 1.0);
    final haDeg = math.acos(clampedCosHa) * 180.0 / math.pi;

    // Sunset in UTC minutes: 720 - 4 * (longitude - haDeg) - eqTime
    final sunsetUtcMinutes = 720.0 - 4.0 * (longitude - haDeg) - eqTime;
    final localMinutes = (sunsetUtcMinutes + timezoneOffsetHours * 60.0).round();
    return ((localMinutes % 1440) + 1440) % 1440;
  }
}
