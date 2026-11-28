
class IndividualProviderServiceModel {
  final String id;
  final String name;
  final String description;
  final double price;
  final int durationMinutes;
  final bool isAvailable;
  final String imageUrl;
  final String iconName;
  final int colorValue;

  const IndividualProviderServiceModel({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.durationMinutes,
    required this.isAvailable,
    required this.imageUrl,
    required this.iconName,
    required this.colorValue,
  });

  factory IndividualProviderServiceModel.fromJson(Map<String, dynamic> json) {
    return IndividualProviderServiceModel(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      description: json['description'] ?? '',
      price: (json['price'] ?? 0.0).toDouble(),
      durationMinutes: json['duration_minutes'] ?? 0,
      isAvailable: json['is_available'] ?? false,
      imageUrl: json['image_url'] ?? '',
      iconName: json['icon_name'] ?? 'miscellaneous_services',
      colorValue: json['color_value'] ?? 0xFF000000,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'price': price,
      'duration_minutes': durationMinutes,
      'is_available': isAvailable,
      'image_url': imageUrl,
      'icon_name': iconName,
      'color_value': colorValue,
    };
  }
}
