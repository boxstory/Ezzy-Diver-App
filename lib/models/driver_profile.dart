import 'json_utils.dart';
import 'driver_vehicle.dart';
import 'driver_document.dart';

/// Driver identity from `GET driver/profile/` (DriverSerializer). Wallet/COD
/// numbers are NOT here — those come from the dashboard (see [DriverStats]).
class DriverProfile {
  final String id;
  final String code;
  final String? phone;
  final String? whatsapp;
  final String? bio;
  final String? languages;
  final String? licenseNumber;
  final String? status;
  final String? availability;
  final String name;
  final String? email;
  final String? photoUrl;
  final double rating;
  final int ratingCount;
  final DateTime? memberSince;
  final List<DriverVehicle> vehicles;
  final List<DriverDocument> documents;

  int get vehicleCount => vehicles.length;
  int get documentCount => documents.length;

  const DriverProfile({
    required this.id,
    required this.code,
    this.phone,
    this.whatsapp,
    this.bio,
    this.languages,
    this.licenseNumber,
    this.status,
    this.availability,
    required this.name,
    this.email,
    this.photoUrl,
    this.rating = 0.0,
    this.ratingCount = 0,
    this.memberSince,
    this.vehicles = const [],
    this.documents = const [],
  });

  factory DriverProfile.fromJson(Map<String, dynamic> j) {
    final profile = jmap(j['profile']);
    final name = [profile['first_name'], profile['last_name']]
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .join(' ');
    return DriverProfile(
      id: jstr(j['driver_id']),
      code: jstr(j['driver_code']),
      phone: jstrOrNull(j['driver_phone']),
      whatsapp: jstrOrNull(j['driver_whatsapp']),
      bio: jstrOrNull(j['driver_bio']),
      languages: jstrOrNull(j['driver_languages']),
      licenseNumber: jstrOrNull(j['driver_license_number']),
      status: jstrOrNull(j['driver_status']),
      availability: jstrOrNull(j['driver_availability']),
      name: name.isNotEmpty ? name : 'Driver',
      email: jstrOrNull(profile['email']),
      photoUrl: jstrOrNull(j['driver_photo']),
      rating: jdouble(j['driver_rating']),
      ratingCount: jint(j['driver_rating_count']),
      memberSince: jdate(j['created_at']),
      vehicles: jlist(j['driver_vehicle'])
          .whereType<Map>()
          .map((e) => DriverVehicle.fromJson(e.cast<String, dynamic>()))
          .toList(),
      documents: jlist(j['driver_document'])
          .whereType<Map>()
          .map((e) => DriverDocument.fromJson(e.cast<String, dynamic>()))
          .toList(),
    );
  }
}
