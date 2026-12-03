import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';
import '../services/location_service.dart';
import '../theme/aegis_theme.dart';
import '../widgets/calm_aurora_background.dart';
import '../widgets/calm_motion.dart';

class ProfileScreen extends StatefulWidget {
  final ApiService api;
  final LocationService locationService;
  final VoidCallback onSignedOut;

  const ProfileScreen({
    super.key,
    required this.api,
    required this.locationService,
    required this.onSignedOut,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _updating = false;

  Future<void> _toggleAvailability(bool val) async {
    setState(() => _updating = true);
    try {
      double lat;
      double lon;
      try {
        final gps = await widget.locationService.getCurrentGpsLocation();
        lat = gps.latitude;
        lon = gps.longitude;
      } catch (_) {
        lat = widget.api.currentUser?.latitude ?? 28.6139;
        lon = widget.api.currentUser?.longitude ?? 77.2090;
      }
      await widget.api.updateLocation(
        latitude: lat,
        longitude: lon,
        isAvailableToHelp: val,
      );
      if (mounted) setState(() {});
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  Future<void> _editServerUrl() async {
    final ctrl = TextEditingController(text: widget.api.baseUrl);
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Backend Server URL'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(labelText: 'Node.js API URL'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (updated != null && updated.trim().isNotEmpty) {
      await widget.api.setBaseUrl(updated);
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.api.currentUser;
    return Scaffold(
      appBar: AppBar(title: const Text('Your Aegis Profile')),
      body: CalmAuroraBackground(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            CalmFadeSlide(
              index: 0,
              child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: AegisTheme.heroGradient,
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: AegisTheme.primaryGreen.withValues(alpha: 0.22),
                  blurRadius: 16,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: Colors.white.withValues(alpha: 0.2),
                  child: Text(
                    (user?.fullName.isNotEmpty == true)
                        ? user!.fullName[0].toUpperCase()
                        : 'A',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user?.fullName ?? 'Aegis Member',
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        user?.email ?? '',
                        style: const TextStyle(color: Colors.white70),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          (user?.role ?? 'community_member')
                              .replaceAll('_', ' ')
                              .toUpperCase(),
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
            ),
          const SizedBox(height: 12),
          Card(
            child: SwitchListTile(
              title: const Text('Receive 5 km Nearby Help Alerts'),
              subtitle: const Text(
                'When enabled, nearby people in need can notify you if they are within 5 km.',
              ),
              value: user?.isAvailableToHelp ?? true,
              onChanged: _updating ? null : _toggleAvailability,
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.dns_outlined),
              title: const Text('Backend Server URL'),
              subtitle: Text(widget.api.baseUrl),
              trailing: const Icon(Icons.edit_outlined),
              onTap: _editServerUrl,
            ),
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: AegisTheme.sosCoral),
            onPressed: () async {
              widget.locationService.clearManualLocation();
              await widget.api.logout();
              widget.onSignedOut();
            },
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Sign Out'),
          ),
        ],
        ),
      ),
    );
  }
}
