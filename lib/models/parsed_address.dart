/// Result of the AI address-parse preview (`POST /orders/{id}/parse`).
/// Nothing is persisted server-side; the driver reviews then saves.
class ParsedAddress {
  final String? zone, street, building, unit, area;
  final double? confidence;

  const ParsedAddress({this.zone, this.street, this.building, this.unit, this.area, this.confidence});

  static String? _s(Object? v) => v?.toString();

  static ParsedAddress fromJson(Map<String, dynamic> j) => ParsedAddress(
        zone: _s(j['zone']),
        street: _s(j['street']),
        building: _s(j['building']),
        unit: _s(j['unit']),
        area: _s(j['area']),
        confidence: (j['confidence'] as num?)?.toDouble(),
      );
}
