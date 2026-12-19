enum OrderStatus {
  pending('Pending'),
  inProgress('In Progress'),
  delivered('Delivered'),
  failed('Failed'),
  postponed('Postponed');

  const OrderStatus(this.label);
  final String label;

  bool get isActive => this == pending || this == inProgress || this == postponed;
  bool get isCompleted => this == delivered || this == failed;
}

class OrderItem {
  final String name;
  final int quantity;
  const OrderItem(this.name, this.quantity);

  Map<String, dynamic> toJson() => {'name': name, 'quantity': quantity};
}

class Order {
  final String id;
  final String recipientName;
  final String address;
  final String city;
  final String zipCode;
  final String deliveryWindow;
  final String pickupAddress;
  final String pickupCity;
  final String pickupZipCode;
  final String pickupWindow;
  final OrderStatus status;
  final List<OrderItem> items;
  final DateTime? completedAt;
  final String? failureReason;

  /// Either a network URL or a local file path from the camera.
  final String? proofOfDelivery;

  const Order({
    required this.id,
    required this.recipientName,
    required this.address,
    required this.city,
    required this.zipCode,
    required this.deliveryWindow,
    required this.pickupAddress,
    required this.pickupCity,
    required this.pickupZipCode,
    required this.pickupWindow,
    required this.status,
    required this.items,
    this.completedAt,
    this.failureReason,
    this.proofOfDelivery,
  });

  int get itemCount => items.fold(0, (sum, i) => sum + i.quantity);

  Order copyWith({
    String? deliveryWindow,
    OrderStatus? status,
    DateTime? completedAt,
    String? failureReason,
    String? proofOfDelivery,
    bool clearCompletedAt = false,
  }) {
    return Order(
      id: id,
      recipientName: recipientName,
      address: address,
      city: city,
      zipCode: zipCode,
      deliveryWindow: deliveryWindow ?? this.deliveryWindow,
      pickupAddress: pickupAddress,
      pickupCity: pickupCity,
      pickupZipCode: pickupZipCode,
      pickupWindow: pickupWindow,
      status: status ?? this.status,
      items: items,
      completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
      failureReason: failureReason ?? this.failureReason,
      proofOfDelivery: proofOfDelivery ?? this.proofOfDelivery,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'recipientName': recipientName,
        'address': '$address, $city $zipCode',
        'deliveryWindow': deliveryWindow,
        'status': status.label,
        'items': items.map((i) => i.toJson()).toList(),
        'completedAt': completedAt?.toIso8601String(),
        'failureReason': failureReason,
      };
}

class User {
  final String id;
  final String name;
  final String email;
  final String role;
  const User({required this.id, required this.name, required this.email, required this.role});
}
