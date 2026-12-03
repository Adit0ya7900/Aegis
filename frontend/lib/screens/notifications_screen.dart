import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../models/app_notification.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../services/socket_service.dart';
import '../theme/aegis_theme.dart';
import '../widgets/calm_aurora_background.dart';
import '../widgets/calm_motion.dart';
import 'request_detail_screen.dart';

class NotificationsScreen extends StatefulWidget {
  final ApiService api;
  final SocketService socketService;
  final LocationService locationService;
  final VoidCallback onUnreadChanged;

  const NotificationsScreen({
    super.key,
    required this.api,
    required this.socketService,
    required this.locationService,
    required this.onUnreadChanged,
  });

  @override
  State<NotificationsScreen> createState() => NotificationsScreenState();
}

class NotificationsScreenState extends State<NotificationsScreen> {
  List<AppNotification> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    setState(() => _loading = true);
    try {
      final res = await widget.api.fetchNotifications();
      if (!mounted) return;
      setState(() {
        _items = res.items;
        _loading = false;
      });
      widget.onUnreadChanged();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _markAllRead() async {
    await widget.api.markAllNotificationsRead();
    await refresh();
  }

  Future<void> _openNotification(AppNotification item) async {
    if (!item.isRead) {
      await widget.api.markNotificationRead(item.id);
    }
    if (item.requestId != null && mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => RequestDetailScreen(
            requestId: item.requestId!,
            api: widget.api,
            socketService: widget.socketService,
            locationService: widget.locationService,
          ),
        ),
      );
    }
    refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nearby Help Alerts'),
        actions: [
          TextButton(
            onPressed: _items.any((n) => !n.isRead) ? _markAllRead : null,
            child: const Text('Mark all read'),
          ),
        ],
      ),
      body: CalmAuroraBackground(
        child: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: refresh,
              child: _items.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 90),
                        Icon(
                          Icons.notifications_none_rounded,
                          size: 56,
                          color: Colors.black38,
                        ),
                        SizedBox(height: 12),
                        Center(
                          child: Text(
                            'No nearby alerts yet.',
                            style: TextStyle(color: Colors.black54),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: _items.length,
                      itemBuilder: (_, idx) {
                        final item = _items[idx];
                        final time = DateFormat('MMM d, h:mm a')
                            .format(item.createdAt.toLocal());
                        return CalmFadeSlide(
                          index: idx,
                          child: Card(
                            color: item.isRead
                                ? Colors.white.withValues(alpha: 0.92)
                                : AegisTheme.mintTint,
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: item.type == 'nearby_help_request'
                                    ? AegisTheme.sosCoral.withValues(alpha: 0.14)
                                    : AegisTheme.primaryTeal.withValues(alpha: 0.14),
                                child: Icon(
                                  item.type == 'nearby_help_request'
                                      ? Icons.sos_rounded
                                      : Icons.chat_bubble_outline_rounded,
                                  color: item.type == 'nearby_help_request'
                                      ? AegisTheme.sosCoral
                                      : AegisTheme.primaryTeal,
                                ),
                              ),
                              title: Text(
                                item.title,
                                style: TextStyle(
                                  fontWeight:
                                      item.isRead ? FontWeight.w500 : FontWeight.w700,
                                ),
                              ),
                              subtitle: Text('${item.body}\n$time'),
                              isThreeLine: true,
                              onTap: () => _openNotification(item),
                            ),
                          ),
                        );
                      },
                    ),
            ),
      ),
    );
  }
}
