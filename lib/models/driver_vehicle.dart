import 'json_utils.dart';

/// A driver vehicle from the nested `driver_vehicle` list in the profile
/// payload (`__all__` serializer fields).
class DriverVehicle {
  final int id;
  final String vehicleType;
  final String? vehicleNo;
  final String? vehicleModel;
  final String? vehicleColor;
  final String vehicleStatus;
  final String? vehiclePhoto;
  final DateTime? vehicleDate;

  const DriverVehicle({
    required this.id,
    this.vehicleType = '',
    this.vehicleNo,
    this.vehicleModel,
    this.vehicleColor,
    this.vehicleStatus = '',
    this.vehiclePhoto,
    this.vehicleDate,
  });

  factory DriverVehicle.fromJson(Map<String, dynamic> j) => DriverVehicle(
        id: jint(j['id']),
        vehicleType: jstr(j['vehicle_type']),
        vehicleNo: jstrOrNull(j['vehicle_no']),
        vehicleModel: jstrOrNull(j['vehicle_model']),
        vehicleColor: jstrOrNull(j['vehicle_color']),
        vehicleStatus: jstr(j['vehicle_status']),
        vehiclePhoto: jstrOrNull(j['vehicle_photo']),
        vehicleDate: jdate(j['vehicle_date']),
      );
}
