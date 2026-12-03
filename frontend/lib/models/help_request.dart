class HelpRequest {
  final String id;
  final String requesterId;
  final String requesterName;
  final String? requesterPhone;
  final String title;
  final String description;
  final String category;
  final String urgency;
  final String status;
  final double latitude;
  final double longitude;
  final String? locationLabel;
  final double radiusKm;
  final String mediaType;
  final String? mediaUrl;
  final double? distanceKm;
  final int helpersCount;
  final bool iAmHelping;
  final DateTime createdAt;

  const HelpRequest({
    required this.id,
    required this.requesterId,
    required this.requesterName,
    this.requesterPhone,
    required this.title,
    required this.description,
    required this.category,
    required this.urgency,
    required this.status,
    required this.latitude,
    required this.longitude,
    this.locationLabel,
    required this.radiusKm,
    required this.mediaType,
    this.mediaUrl,
    this.distanceKm,
    required this.helpersCount,
    required this.iAmHelping,
    required this.createdAt,
  });

  factory HelpRequest.fromJson(Map<String, dynamic> json) {
    return HelpRequest(
      id: json['id']?.toString() ?? '',
      requesterId: json['requester_id']?.toString() ?? '',
      requesterName: json['requester_name']?.toString() ?? 'Community Member',
      requesterPhone: json['requester_phone']?.toString(),
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      category: json['category']?.toString() ?? 'health',
      urgency: json['urgency']?.toString() ?? 'high',
      status: json['status']?.toString() ?? 'open',
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0,
      locationLabel: json['location_label']?.toString(),
      radiusKm: (json['radius_km'] as num?)?.toDouble() ?? 5.0,
      mediaType: json['media_type']?.toString() ?? 'none',
      mediaUrl: json['media_url']?.toString(),
      distanceKm: (json['distance_km'] as num?)?.toDouble(),
      helpersCount: (json['helpers_count'] as num?)?.toInt() ?? 0,
      iAmHelping: json['i_am_helping'] == true,
      createdAt:
          DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}

class HelpResponseItem {
  final String id;
  final String requestId;
  final String helperId;
  final String fullName;
  final String role;
  final String status;
  final int? etaMinutes;
  final String? note;
  final DateTime createdAt;

  const HelpResponseItem({
    required this.id,
    required this.requestId,
    required this.helperId,
    required this.fullName,
    required this.role,
    required this.status,
    this.etaMinutes,
    this.note,
    required this.createdAt,
  });

  factory HelpResponseItem.fromJson(Map<String, dynamic> json) {
    return HelpResponseItem(
      id: json['id']?.toString() ?? '',
      requestId: json['request_id']?.toString() ?? '',
      helperId: json['helper_id']?.toString() ?? '',
      fullName: json['full_name']?.toString() ?? 'Helper',
      role: json['role']?.toString() ?? 'volunteer',
      status: json['status']?.toString() ?? 'coming',
      etaMinutes: (json['eta_minutes'] as num?)?.toInt(),
      note: json['note']?.toString(),
      createdAt:
          DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}

class HelpCompletionRecord {
  final String id;
  final String requestId;
  final String? title;
  final String? category;
  final String? urgency;
  final String? requesterName;
  final String? primaryHelperName;
  final String? completedByName;
  final int helpersCount;
  final String outcome;
  final String? resolutionNotes;
  final int? responseTimeMinutes;
  final DateTime completedAt;

  const HelpCompletionRecord({
    required this.id,
    required this.requestId,
    this.title,
    this.category,
    this.urgency,
    this.requesterName,
    this.primaryHelperName,
    this.completedByName,
    required this.helpersCount,
    required this.outcome,
    this.resolutionNotes,
    this.responseTimeMinutes,
    required this.completedAt,
  });

  factory HelpCompletionRecord.fromJson(Map<String, dynamic> json) {
    return HelpCompletionRecord(
      id: json['id']?.toString() ?? '',
      requestId: json['request_id']?.toString() ?? '',
      title: json['title']?.toString(),
      category: json['category']?.toString(),
      urgency: json['urgency']?.toString(),
      requesterName: json['requester_name']?.toString(),
      primaryHelperName: json['primary_helper_name']?.toString(),
      completedByName: json['completed_by_name']?.toString(),
      helpersCount: (json['helpers_count'] as num?)?.toInt() ?? 0,
      outcome: json['outcome']?.toString() ?? 'helped',
      resolutionNotes: json['resolution_notes']?.toString(),
      responseTimeMinutes: (json['response_time_minutes'] as num?)?.toInt(),
      completedAt: DateTime.tryParse(json['completed_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}
