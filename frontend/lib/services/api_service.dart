import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import '../models/app_notification.dart';
import '../models/chat_message.dart';
import '../models/help_request.dart';
import '../models/user.dart';

class ApiException implements Exception {
  final String message;
  final int statusCode;
  final int? retryAfterSeconds;
  ApiException(this.message, [this.statusCode = 400, this.retryAfterSeconds]);

  @override
  String toString() => message;
}

class ApiService {
  static const _tokenKey = 'aegis_jwt_token';
  static const _baseUrlKey = 'aegis_base_url';

  String _baseUrl = AppConfig.defaultBaseUrl;
  String? _token;
  AegisUser? currentUser;

  String get baseUrl => _baseUrl;
  String? get token => _token;
  bool get isAuthenticated => _token != null && _token!.isNotEmpty;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString(_tokenKey);
    final savedUrl = prefs.getString(_baseUrlKey);
    if (savedUrl != null && savedUrl.trim().isNotEmpty) {
      _baseUrl = savedUrl.trim();
    }
  }

  Future<void> setBaseUrl(String url) async {
    final cleaned = url.trim().replaceAll(RegExp(r'/+$'), '');
    if (cleaned.isEmpty) return;
    _baseUrl = cleaned;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_baseUrlKey, cleaned);
  }

  String resolveMediaUrl(String? relativeOrAbsolute) {
    if (relativeOrAbsolute == null || relativeOrAbsolute.isEmpty) return '';
    if (relativeOrAbsolute.startsWith('http://') ||
        relativeOrAbsolute.startsWith('https://')) {
      return relativeOrAbsolute;
    }
    return '$_baseUrl$relativeOrAbsolute';
  }

  Map<String, String> _headers({bool jsonBody = true}) {
    return {
      if (jsonBody) 'Content-Type': 'application/json',
      if (_token != null) 'Authorization': 'Bearer $_token',
    };
  }

  dynamic _decodeResponse(http.Response res) {
    Map<String, dynamic> data = {};
    if (res.body.isNotEmpty) {
      data = jsonDecode(res.body) as Map<String, dynamic>;
    }
    if (res.statusCode >= 400) {
      throw ApiException(
        data['error']?.toString() ?? 'Request failed (${res.statusCode})',
        res.statusCode,
        (data['retry_after_seconds'] as num?)?.toInt(),
      );
    }
    return data;
  }

  Future<
      ({
        String message,
        String? devOtp,
        String deliveredVia,
        String? previewUrl,
        int resendCooldownSeconds,
      })> sendRegistrationOtp(String email) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/api/auth/send-otp'),
      headers: _headers(),
      body: jsonEncode({'email': email.trim()}),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return (
      message: data['message']?.toString() ?? 'OTP sent to your email ID.',
      devOtp: data['dev_otp']?.toString(),
      deliveredVia: data['delivered_via']?.toString() ?? 'smtp',
      previewUrl: data['preview_url']?.toString(),
      resendCooldownSeconds:
          (data['resend_cooldown_seconds'] as num?)?.toInt() ?? 60,
    );
  }

  Future<bool> verifyRegistrationOtp({
    required String email,
    required String otp,
  }) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/api/auth/verify-otp'),
      headers: _headers(),
      body: jsonEncode({'email': email.trim(), 'otp': otp.trim()}),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return data['verified'] == true;
  }

  Future<AegisUser> register({
    required String email,
    required String password,
    required String fullName,
    required String otp,
    String? phone,
    String role = 'community_member',
    double? latitude,
    double? longitude,
  }) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/api/auth/register'),
      headers: _headers(),
      body: jsonEncode({
        'email': email.trim(),
        'password': password,
        'full_name': fullName.trim(),
        'otp': otp.trim(),
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        'role': role,
        'latitude': ?latitude,
        'longitude': ?longitude,
      }),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    await _persistSession(data['token'].toString());
    currentUser = AegisUser.fromJson(data['user'] as Map<String, dynamic>);
    return currentUser!;
  }

  Future<AegisUser> login({
    required String email,
    required String password,
  }) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/api/auth/login'),
      headers: _headers(),
      body: jsonEncode({
        'email': email.trim(),
        'password': password,
      }),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    await _persistSession(data['token'].toString());
    currentUser = AegisUser.fromJson(data['user'] as Map<String, dynamic>);
    return currentUser!;
  }

  Future<AegisUser?> fetchMe() async {
    if (!isAuthenticated) return null;
    final res = await http.get(
      Uri.parse('$_baseUrl/api/auth/me'),
      headers: _headers(jsonBody: false),
    );
    if (res.statusCode == 401) {
      await logout();
      return null;
    }
    final data = _decodeResponse(res) as Map<String, dynamic>;
    currentUser = AegisUser.fromJson(data['user'] as Map<String, dynamic>);
    return currentUser;
  }

  Future<AegisUser> updateLocation({
    required double latitude,
    required double longitude,
    bool? isAvailableToHelp,
  }) async {
    final res = await http.patch(
      Uri.parse('$_baseUrl/api/auth/location'),
      headers: _headers(),
      body: jsonEncode({
        'latitude': latitude,
        'longitude': longitude,
        'is_available_to_help': ?isAvailableToHelp,
      }),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    currentUser = AegisUser.fromJson(data['user'] as Map<String, dynamic>);
    return currentUser!;
  }

  Future<void> _persistSession(String token) async {
    _token = token;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
  }

  Future<void> logout() async {
    _token = null;
    currentUser = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
  }

  Future<List<HelpRequest>> fetchNearbyRequests({
    required double latitude,
    required double longitude,
    double radiusKm = AppConfig.defaultRadiusKm,
    String? category,
  }) async {
    final query = <String, String>{
      'lat': latitude.toString(),
      'lon': longitude.toString(),
      'radius_km': radiusKm.toString(),
      if (category != null && category.isNotEmpty) 'category': category,
    };
    final uri = Uri.parse('$_baseUrl/api/requests/nearby').replace(queryParameters: query);
    final res = await http.get(uri, headers: _headers(jsonBody: false));
    final data = _decodeResponse(res) as Map<String, dynamic>;
    final list = data['requests'] as List<dynamic>? ?? [];
    return list
        .map((item) => HelpRequest.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<List<HelpRequest>> fetchMyRequests() async {
    final res = await http.get(
      Uri.parse('$_baseUrl/api/requests/mine'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    final list = data['requests'] as List<dynamic>? ?? [];
    return list
        .map((item) => HelpRequest.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<
      ({
        HelpRequest request,
        List<HelpResponseItem> helpers,
        HelpCompletionRecord? completion,
        ChatMessage? ragSuggestion,
      })> fetchRequestDetail(
    String requestId,
  ) async {
    final res = await http.get(
      Uri.parse('$_baseUrl/api/requests/$requestId'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    final request = HelpRequest.fromJson(data['request'] as Map<String, dynamic>);
    final helpers = (data['helpers'] as List<dynamic>? ?? [])
        .map((e) => HelpResponseItem.fromJson(e as Map<String, dynamic>))
        .toList();
    final compRaw = data['completion'];
    final completion = compRaw is Map<String, dynamic>
        ? HelpCompletionRecord.fromJson(compRaw)
        : null;
    final ragRaw = data['rag_suggestion'];
    final ragSuggestion = ragRaw is Map<String, dynamic>
        ? ChatMessage.fromJson(ragRaw)
        : null;
    return (
      request: request,
      helpers: helpers,
      completion: completion,
      ragSuggestion: ragSuggestion,
    );
  }

  Future<List<HelpCompletionRecord>> fetchCompletedRecords() async {
    final res = await http.get(
      Uri.parse('$_baseUrl/api/requests/records/completed'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    final list = data['records'] as List<dynamic>? ?? [];
    return list
        .map((e) => HelpCompletionRecord.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<HelpCompletionRecord> completeHelpRequest({
    required String requestId,
    String outcome = 'helped',
    String? resolutionNotes,
  }) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/api/requests/$requestId/complete'),
      headers: _headers(),
      body: jsonEncode({
        'outcome': outcome,
        if (resolutionNotes != null && resolutionNotes.trim().isNotEmpty)
          'resolution_notes': resolutionNotes.trim(),
      }),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return HelpCompletionRecord.fromJson(
      data['completion'] as Map<String, dynamic>,
    );
  }

  Future<({HelpRequest request, int notifiedCount})> createHelpRequest({
    required String title,
    required String description,
    required String category,
    required String urgency,
    required double latitude,
    required double longitude,
    String? locationLabel,
    double radiusKm = AppConfig.defaultRadiusKm,
    Uint8List? mediaBytes,
    String? mediaFilename,
    String? mediaKind, // 'audio' | 'video'
  }) async {
    final req = http.MultipartRequest(
      'POST',
      Uri.parse('$_baseUrl/api/requests'),
    );
    if (_token != null) {
      req.headers['Authorization'] = 'Bearer $_token';
    }
    req.fields['title'] = title.trim();
    req.fields['description'] = description.trim();
    req.fields['category'] = category;
    req.fields['urgency'] = urgency;
    req.fields['latitude'] = latitude.toString();
    req.fields['longitude'] = longitude.toString();
    req.fields['radius_km'] = radiusKm.toString();
    if (locationLabel != null && locationLabel.trim().isNotEmpty) {
      req.fields['location_label'] = locationLabel.trim();
    }

    if (mediaBytes != null && mediaBytes.isNotEmpty) {
      final filename = mediaFilename ?? (mediaKind == 'video' ? 'help.mp4' : 'help.m4a');
      final lowerPath = filename.toLowerCase();
      MediaType contentType;
      if (mediaKind == 'video' || lowerPath.endsWith('.mp4') || lowerPath.endsWith('.mov')) {
        contentType = MediaType('video', lowerPath.endsWith('.mov') ? 'quicktime' : 'mp4');
      } else if (lowerPath.endsWith('.webm')) {
        contentType = MediaType(mediaKind == 'video' ? 'video' : 'audio', 'webm');
      } else if (lowerPath.endsWith('.wav')) {
        contentType = MediaType('audio', 'wav');
      } else if (lowerPath.endsWith('.mp3')) {
        contentType = MediaType('audio', 'mpeg');
      } else {
        contentType = MediaType('audio', 'mp4');
      }
      req.files.add(
        http.MultipartFile.fromBytes(
          'media',
          mediaBytes,
          filename: filename,
          contentType: contentType,
        ),
      );
    }

    final streamed = await req.send();
    final res = await http.Response.fromStream(streamed);
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return (
      request: HelpRequest.fromJson(data['request'] as Map<String, dynamic>),
      notifiedCount: (data['notified_nearby_count'] as num?)?.toInt() ?? 0,
    );
  }

  Future<void> joinToHelp({
    required String requestId,
    int? etaMinutes,
    String? note,
    double? latitude,
    double? longitude,
  }) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/api/requests/$requestId/respond'),
      headers: _headers(),
      body: jsonEncode({
        'eta_minutes': ?etaMinutes,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        'latitude': ?latitude,
        'longitude': ?longitude,
      }),
    );
    _decodeResponse(res);
  }

  Future<void> updateHelperStatus({
    required String requestId,
    required String status,
  }) async {
    final res = await http.patch(
      Uri.parse('$_baseUrl/api/requests/$requestId/respond'),
      headers: _headers(),
      body: jsonEncode({'status': status}),
    );
    _decodeResponse(res);
  }

  Future<void> updateRequestStatus({
    required String requestId,
    required String status,
  }) async {
    final res = await http.patch(
      Uri.parse('$_baseUrl/api/requests/$requestId/status'),
      headers: _headers(),
      body: jsonEncode({'status': status}),
    );
    _decodeResponse(res);
  }

  Future<List<ChatMessage>> fetchChatMessages(String requestId) async {
    final res = await http.get(
      Uri.parse('$_baseUrl/api/chat/$requestId/messages'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    final list = data['messages'] as List<dynamic>? ?? [];
    return list
        .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<({ChatMessage message, ChatMessage? ragReply})> sendChatMessage({
    required String requestId,
    required String text,
  }) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/api/chat/$requestId/messages'),
      headers: _headers(),
      body: jsonEncode({'message_text': text.trim()}),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    final ragRaw = data['rag_reply'];
    return (
      message: ChatMessage.fromJson(data['message'] as Map<String, dynamic>),
      ragReply: ragRaw is Map<String, dynamic>
          ? ChatMessage.fromJson(ragRaw)
          : null,
    );
  }

  Future<ChatMessage> askRagAssistant({
    required String requestId,
    String? question,
  }) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/api/chat/$requestId/rag-suggest'),
      headers: _headers(),
      body: jsonEncode({
        if (question != null && question.trim().isNotEmpty)
          'question': question.trim(),
      }),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return ChatMessage.fromJson(data['message'] as Map<String, dynamic>);
  }

  Future<({List<AppNotification> items, int unreadCount})> fetchNotifications() async {
    final res = await http.get(
      Uri.parse('$_baseUrl/api/notifications'),
      headers: _headers(jsonBody: false),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    final items = (data['notifications'] as List<dynamic>? ?? [])
        .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
        .toList();
    final unread = (data['unread_count'] as num?)?.toInt() ?? 0;
    return (items: items, unreadCount: unread);
  }

  Future<void> markNotificationRead(String id) async {
    final res = await http.patch(
      Uri.parse('$_baseUrl/api/notifications/$id/read'),
      headers: _headers(),
    );
    _decodeResponse(res);
  }

  Future<void> markAllNotificationsRead() async {
    final res = await http.patch(
      Uri.parse('$_baseUrl/api/notifications/read-all'),
      headers: _headers(),
    );
    _decodeResponse(res);
  }
}
