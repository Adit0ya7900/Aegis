class AppNotification {
  final String id;
  final String? requestId;
  final String type;
  final String title;
  final String body;
  final double? distanceKm;
  final bool isRead;
  final DateTime createdAt;

  const AppNotification({
    required this.id,
    this.requestId,
    required this.type,
    required this.title,
    required this.body,
    this.distanceKm,
    required this.isRead,
    required this.createdAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: json['id']?.toString() ?? '',
      requestId: json['request_id']?.toString(),
      type: json['type']?.toString() ?? 'nearby_help_request',
      title: json['title']?.toString() ?? '',
      body: json['body']?.toString() ?? '',
      distanceKm: (json['distance_km'] as num?)?.toDouble(),
      isRead: json['is_read'] == true,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}
