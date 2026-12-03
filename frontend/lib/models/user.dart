class AegisUser {
  final String id;
  final String email;
  final String fullName;
  final String? phone;
  final String role;
  final bool isAvailableToHelp;
  final double? latitude;
  final double? longitude;
  final DateTime? lastLocationAt;

  const AegisUser({
    required this.id,
    required this.email,
    required this.fullName,
    this.phone,
    required this.role,
    required this.isAvailableToHelp,
    this.latitude,
    this.longitude,
    this.lastLocationAt,
  });

  factory AegisUser.fromJson(Map<String, dynamic> json) {
    return AegisUser(
      id: json['id']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      fullName: json['full_name']?.toString() ?? '',
      phone: json['phone']?.toString(),
      role: json['role']?.toString() ?? 'community_member',
      isAvailableToHelp: json['is_available_to_help'] ?? true,
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      lastLocationAt: json['last_location_at'] != null
          ? DateTime.tryParse(json['last_location_at'].toString())
          : null,
    );
  }
}
