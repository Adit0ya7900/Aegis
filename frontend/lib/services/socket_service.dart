import 'dart:async';

import 'package:socket_io_client/socket_io_client.dart' as io;

import '../models/app_notification.dart';
import '../models/chat_message.dart';
import '../models/help_request.dart';

class NearbyAlertEvent {
  final AppNotification notification;
  final HelpRequest request;
  NearbyAlertEvent({required this.notification, required this.request});
}

class SocketService {
  io.Socket? _socket;

  final _nearbyAlertCtrl = StreamController<NearbyAlertEvent>.broadcast();
  final _chatMessageCtrl = StreamController<ChatMessage>.broadcast();
  final _helperJoinedCtrl = StreamController<Map<String, dynamic>>.broadcast();
  final _requestUpdatedCtrl = StreamController<Map<String, dynamic>>.broadcast();

  Stream<NearbyAlertEvent> get nearbyAlerts => _nearbyAlertCtrl.stream;
  Stream<ChatMessage> get chatMessages => _chatMessageCtrl.stream;
  Stream<Map<String, dynamic>> get helperJoined => _helperJoinedCtrl.stream;
  Stream<Map<String, dynamic>> get requestUpdated => _requestUpdatedCtrl.stream;

  bool get isConnected => _socket?.connected == true;

  void connect({required String baseUrl, required String token}) {
    disconnect();

    final socket = io.io(
      baseUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .setAuth({'token': token})
          .build(),
    );

    socket.on('nearby_help_alert', (data) {
      if (data is Map) {
        final map = Map<String, dynamic>.from(data);
        final notifMap = map['notification'];
        final reqMap = map['request'];
        if (notifMap is Map && reqMap is Map) {
          _nearbyAlertCtrl.add(
            NearbyAlertEvent(
              notification: AppNotification.fromJson(
                Map<String, dynamic>.from(notifMap),
              ),
              request: HelpRequest.fromJson(
                Map<String, dynamic>.from(reqMap),
              ),
            ),
          );
        }
      }
    });

    socket.on('helper_joined_alert', (data) {
      if (data is Map) {
        _helperJoinedCtrl.add(Map<String, dynamic>.from(data));
      }
    });

    socket.on('chat_message', (data) {
      if (data is Map) {
        _chatMessageCtrl.add(
          ChatMessage.fromJson(Map<String, dynamic>.from(data)),
        );
      }
    });

    socket.on('request_status_updated', (data) {
      if (data is Map) {
        _requestUpdatedCtrl.add(Map<String, dynamic>.from(data));
      }
    });

    socket.connect();
    _socket = socket;
  }

  void updateLocation(double latitude, double longitude) {
    _socket?.emit('update_location', {
      'latitude': latitude,
      'longitude': longitude,
    });
  }

  void joinRequestChat(String requestId) {
    _socket?.emit('join_request_chat', {'request_id': requestId});
  }

  void leaveRequestChat(String requestId) {
    _socket?.emit('leave_request_chat', {'request_id': requestId});
  }

  void sendChatMessage(String requestId, String text) {
    _socket?.emit('send_chat_message', {
      'request_id': requestId,
      'message_text': text,
    });
  }

  void disconnect() {
    _socket?.dispose();
    _socket = null;
  }

  void dispose() {
    disconnect();
    _nearbyAlertCtrl.close();
    _chatMessageCtrl.close();
    _helperJoinedCtrl.close();
    _requestUpdatedCtrl.close();
  }
}
