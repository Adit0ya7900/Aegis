import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';
import '../services/location_service.dart';
import '../services/socket_service.dart';
import '../theme/aegis_theme.dart';
import 'create_request_screen.dart';
import 'nearby_feed_screen.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';
import 'request_detail_screen.dart';

class HomeShell extends StatefulWidget {
  final ApiService api;
  final LocationService locationService;
  final SocketService socketService;
  final VoidCallback onSignedOut;

  const HomeShell({
    super.key,
    required this.api,
    required this.locationService,
    required this.socketService,
    required this.onSignedOut,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tabIndex = 0;
  int _unreadAlerts = 0;

  final _feedKey = GlobalKey<NearbyFeedScreenState>();
  final _alertsKey = GlobalKey<NotificationsScreenState>();

  StreamSubscription<NearbyAlertEvent>? _nearbySub;
  StreamSubscription<Map<String, dynamic>>? _helperSub;

  @override
  void initState() {
    super.initState();
    final token = widget.api.token;
    if (token != null) {
      widget.socketService.connect(baseUrl: widget.api.baseUrl, token: token);
    }
    _refreshUnreadCount();

    _nearbySub = widget.socketService.nearbyAlerts.listen((event) {
      if (!mounted) return;
      _refreshUnreadCount();
      _feedKey.currentState?.refresh();
      _alertsKey.currentState?.refresh();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AegisTheme.sosCoral,
          duration: const Duration(seconds: 6),
          content: Text(
            '${event.notification.title} (${event.request.distanceKm?.toStringAsFixed(1) ?? '?'} km)',
          ),
          action: SnackBarAction(
            label: 'VIEW',
            textColor: Colors.white,
            onPressed: () => _openRequestDetail(event.request.id),
          ),
        ),
      );
    });

    _helperSub = widget.socketService.helperJoined.listen((data) {
      if (!mounted) return;
      _refreshUnreadCount();
      _alertsKey.currentState?.refresh();
      final notif = data['notification'];
      final title = notif is Map ? notif['title']?.toString() : null;
      if (title != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(title)),
        );
      }
    });
  }

  Future<void> _refreshUnreadCount() async {
    try {
      final res = await widget.api.fetchNotifications();
      if (!mounted) return;
      setState(() => _unreadAlerts = res.unreadCount);
    } catch (_) {}
  }

  void _openRequestDetail(String requestId) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RequestDetailScreen(
          requestId: requestId,
          api: widget.api,
          socketService: widget.socketService,
          locationService: widget.locationService,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _nearbySub?.cancel();
    _helperSub?.cancel();
    widget.socketService.disconnect();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      NearbyFeedScreen(
        key: _feedKey,
        api: widget.api,
        locationService: widget.locationService,
        socketService: widget.socketService,
      ),
      CreateRequestScreen(
        api: widget.api,
        locationService: widget.locationService,
        onCreated: (requestId, notifiedCount) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Help alert sent! Notified $notifiedCount nearby people within 5 km.',
              ),
            ),
          );
          setState(() => _tabIndex = 0);
          _feedKey.currentState?.refresh();
          _openRequestDetail(requestId);
        },
      ),
      NotificationsScreen(
        key: _alertsKey,
        api: widget.api,
        socketService: widget.socketService,
        locationService: widget.locationService,
        onUnreadChanged: _refreshUnreadCount,
      ),
      ProfileScreen(
        api: widget.api,
        locationService: widget.locationService,
        onSignedOut: widget.onSignedOut,
      ),
    ];

    return Scaffold(
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: KeyedSubtree(
          key: ValueKey(_tabIndex),
          child: pages[_tabIndex],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Color(0xFFD7EAE0))),
        ),
        child: NavigationBar(
          selectedIndex: _tabIndex,
          onDestinationSelected: (idx) {
            setState(() => _tabIndex = idx);
            if (idx == 0) _feedKey.currentState?.refresh();
            if (idx == 2) _alertsKey.currentState?.refresh();
          },
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.radar_rounded),
              label: 'Nearby 5km',
            ),
            NavigationDestination(
              icon: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  gradient: AegisTheme.sosGradient,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.sos_rounded, color: Colors.white, size: 20),
              ),
              label: 'Need Help',
            ),
            NavigationDestination(
              icon: Badge(
                backgroundColor: AegisTheme.primaryGreen,
                isLabelVisible: _unreadAlerts > 0,
                label: Text('$_unreadAlerts'),
                child: const Icon(Icons.notifications_rounded),
              ),
              label: 'Alerts',
            ),
            const NavigationDestination(
              icon: Icon(Icons.person_rounded),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }
}
