import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

import '../models/help_request.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../services/socket_service.dart';
import '../theme/aegis_theme.dart';
import '../widgets/calm_aurora_background.dart';
import '../widgets/calm_motion.dart';
import '../widgets/request_card.dart';
import 'request_detail_screen.dart';

class NearbyFeedScreen extends StatefulWidget {
  final ApiService api;
  final LocationService locationService;
  final SocketService socketService;

  const NearbyFeedScreen({
    super.key,
    required this.api,
    required this.locationService,
    required this.socketService,
  });

  @override
  State<NearbyFeedScreen> createState() => NearbyFeedScreenState();
}

class NearbyFeedScreenState extends State<NearbyFeedScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  List<HelpRequest> _nearby = [];
  List<HelpRequest> _mine = [];
  List<HelpCompletionRecord> _records = [];
  bool _loading = true;
  int _tabMode = 0; // 0: Nearby 5km, 1: My Cases, 2: Helped Records
  String? _selectedCategory;
  double? _lat;
  double? _lon;
  String? _error;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
    refresh();
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  Future<void> _openSetLocationDialog() async {
    final latCtrl = TextEditingController(
      text: (_lat ?? widget.api.currentUser?.latitude ?? 28.6139).toString(),
    );
    final lonCtrl = TextEditingController(
      text: (_lon ?? widget.api.currentUser?.longitude ?? 77.2090).toString(),
    );

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('GPS Location (5 km Center)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Use your device GPS or enter coordinates to test the 5 km discovery radius.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: latCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: const InputDecoration(labelText: 'Latitude'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: lonCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: const InputDecoration(labelText: 'Longitude'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'gps'),
            child: const Text('Use Live GPS'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'manual'),
            child: const Text('Set Coordinates'),
          ),
        ],
      ),
    );

    if (action == 'gps') {
      widget.locationService.clearManualLocation();
      await refresh(forceDeviceGps: true);
    } else if (action == 'manual') {
      final lat = double.tryParse(latCtrl.text.trim());
      final lon = double.tryParse(lonCtrl.text.trim());
      if (lat != null && lon != null && lat >= -90 && lat <= 90 && lon >= -180 && lon <= 180) {
        widget.locationService.setManualLocation(lat, lon);
        await refresh();
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enter valid latitude & longitude.')),
        );
      }
    }
  }

  Future<void> refresh({bool forceDeviceGps = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      double lat;
      double lon;
      try {
        final gps = await widget.locationService.getCurrentGpsLocation(
          forceDeviceGps: forceDeviceGps,
        );
        lat = gps.latitude;
        lon = gps.longitude;
      } catch (_) {
        // Fallback to user's saved coordinates if browser/device blocks GPS
        final user = widget.api.currentUser;
        if (user?.latitude != null && user?.longitude != null) {
          lat = user!.latitude!;
          lon = user.longitude!;
        } else {
          rethrow;
        }
      }
      _lat = lat;
      _lon = lon;

      await widget.api.updateLocation(latitude: lat, longitude: lon);
      widget.socketService.updateLocation(lat, lon);

      final nearbyFuture = widget.api.fetchNearbyRequests(
        latitude: lat,
        longitude: lon,
        radiusKm: 5.0,
        category: _selectedCategory,
      );
      final mineFuture = widget.api.fetchMyRequests();
      final recordsFuture = widget.api.fetchCompletedRecords();

      final nearbyRes = await nearbyFuture;
      final mineRes = await mineFuture;
      final recordsRes = await recordsFuture;
      if (!mounted) return;
      setState(() {
        _nearby = nearbyRes;
        _mine = mineRes;
        _records = recordsRes;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _openDetail(String requestId) async {
    await Navigator.push(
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
    refresh();
  }

  @override
  Widget build(BuildContext context) {
    final items = _tabMode == 1 ? _mine : _nearby;
    final categories = <({String? id, String label, IconData icon})>[
      (id: null, label: 'All', icon: Icons.apps_rounded),
      (id: 'health', label: 'Health', icon: Icons.medical_services_rounded),
      (id: 'food_water', label: 'Water & Food', icon: Icons.water_drop_rounded),
      (id: 'shelter', label: 'Shelter', icon: Icons.night_shelter_rounded),
      (id: 'rescue', label: 'Rescue', icon: Icons.emergency_rounded),
      (id: 'supplies', label: 'Supplies', icon: Icons.inventory_2_rounded),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.spa_rounded, color: AegisTheme.primaryGreen),
            SizedBox(width: 8),
            Text('Aegis Sanctuary'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Set or Test GPS Coordinates',
            onPressed: _openSetLocationDialog,
            icon: const Icon(Icons.edit_location_alt_rounded),
          ),
          IconButton(
            tooltip: 'Sync GPS & Refresh',
            onPressed: () => refresh(forceDeviceGps: true),
            icon: const Icon(Icons.my_location_rounded),
          ),
        ],
      ),
      body: CalmAuroraBackground(
        child: Column(
          children: [
            // Animated 5 km Serene Radar Hero Banner
            CalmFadeSlide(
              index: 0,
              child: Container(
                margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  gradient: AegisTheme.heroGradient,
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: [
                    BoxShadow(
                      color: AegisTheme.primaryGreen.withValues(alpha: 0.22),
                      blurRadius: 20,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    Positioned(
                      right: -24,
                      top: -24,
                      child: Container(
                        width: 116,
                        height: 116,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.07),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              SizedBox(
                                width: 66,
                                height: 66,
                                child: AnimatedBuilder(
                                  animation: _pulseCtrl,
                                  builder: (context, _) => CustomPaint(
                                    painter: _SereneRadarPainter(_pulseCtrl.value),
                                    child: const Center(
                                      child: Icon(
                                        Icons.spa_rounded,
                                        color: Colors.white,
                                        size: 20,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: const Text(
                                    'LIVE 5 KM GREEN SANCTUARY',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  _tabMode == 1
                                      ? 'Your Active Cases'
                                      : _tabMode == 2
                                          ? '${_records.length} Saved Helped Record${_records.length == 1 ? '' : 's'}'
                                          : '${_nearby.length} Active Need${_nearby.length == 1 ? '' : 's'} Within 5 km',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  _lat != null
                                      ? 'GPS: ${_lat!.toStringAsFixed(4)}, ${_lon!.toStringAsFixed(4)}'
                                      : 'Acquiring GPS position...',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _ModePill(
                              label: 'Nearby (${_nearby.length})',
                              selected: _tabMode == 0,
                              onTap: () => setState(() => _tabMode = 0),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _ModePill(
                              label: 'My Cases (${_mine.length})',
                              selected: _tabMode == 1,
                              onTap: () => setState(() => _tabMode = 1),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _ModePill(
                              label: 'Helped (${_records.length})',
                              selected: _tabMode == 2,
                              onTap: () => setState(() => _tabMode = 2),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            ),
          ),

          if (_tabMode == 0)
            SizedBox(
              height: 46,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                scrollDirection: Axis.horizontal,
                itemCount: categories.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, idx) {
                  final cat = categories[idx];
                  final selected = _selectedCategory == cat.id;
                  return FilterChip(
                    avatar: Icon(
                      cat.icon,
                      size: 16,
                      color: selected ? Colors.white : AegisTheme.primaryTeal,
                    ),
                    label: Text(cat.label),
                    selected: selected,
                    selectedColor: AegisTheme.primaryTeal,
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : AegisTheme.inkDark,
                      fontWeight: FontWeight.w600,
                    ),
                    checkmarkColor: Colors.white,
                    onSelected: (_) {
                      setState(() => _selectedCategory = cat.id);
                      refresh();
                    },
                  );
                },
              ),
            ),

          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_error!, textAlign: TextAlign.center),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                children: [
                                  FilledButton(
                                    onPressed: () => refresh(forceDeviceGps: true),
                                    child: const Text('Retry GPS'),
                                  ),
                                  OutlinedButton(
                                    onPressed: _openSetLocationDialog,
                                    child: const Text('Enter Coordinates'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: refresh,
                        child: _tabMode == 2
                            ? (_records.isEmpty
                                ? ListView(
                                    children: const [
                                      SizedBox(height: 80),
                                      Center(
                                        child: Text(
                                          'No completed help records saved yet.',
                                          style: TextStyle(color: AegisTheme.inkMuted),
                                        ),
                                      ),
                                    ],
                                  )
                                : ListView.builder(
                                    padding: const EdgeInsets.all(14),
                                    itemCount: _records.length,
                                    itemBuilder: (_, idx) {
                                      final rec = _records[idx];
                                      return Card(
                                        margin: const EdgeInsets.only(bottom: 10),
                                        child: ListTile(
                                          leading: CircleAvatar(
                                            backgroundColor: AegisTheme.safeGreen
                                                .withValues(alpha: 0.14),
                                            child: const Icon(
                                              Icons.verified_rounded,
                                              color: AegisTheme.safeGreen,
                                            ),
                                          ),
                                          title: Text(
                                            rec.title ?? 'Completed Case',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          subtitle: Text(
                                            [
                                              'Outcome: ${rec.outcome.replaceAll('_', ' ').toUpperCase()}',
                                              if (rec.requesterName != null)
                                                'Requester: ${rec.requesterName}',
                                              if (rec.primaryHelperName != null)
                                                'Helper: ${rec.primaryHelperName}',
                                              if (rec.responseTimeMinutes != null)
                                                '${rec.responseTimeMinutes} min',
                                              if (rec.resolutionNotes != null &&
                                                  rec.resolutionNotes!.isNotEmpty)
                                                rec.resolutionNotes!,
                                            ].join(' • '),
                                          ),
                                          isThreeLine: true,
                                          onTap: () => _openDetail(rec.requestId),
                                        ),
                                      );
                                    },
                                  ))
                            : items.isEmpty
                                ? ListView(
                                    children: [
                                      const SizedBox(height: 70),
                                      Container(
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: 32,
                                        ),
                                        padding: const EdgeInsets.all(24),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(20),
                                          border: Border.all(
                                            color: const Color(0xFFDFEAEC),
                                          ),
                                        ),
                                        child: Column(
                                          children: [
                                            Icon(
                                              Icons.verified_user_rounded,
                                              size: 52,
                                              color: AegisTheme.primaryTeal
                                                  .withValues(alpha: 0.65),
                                            ),
                                            const SizedBox(height: 12),
                                            Text(
                                              _tabMode == 1
                                                  ? 'No active cases yet'
                                                  : 'All quiet within 5 km',
                                              style: const TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              _tabMode == 1
                                                  ? 'Requests you create or join to help will appear here.'
                                                  : 'When someone nearby sends a help request or voice/video SOS, it appears here immediately.',
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                color: AegisTheme.inkMuted,
                                                fontSize: 13,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  )
                                : ListView.builder(
                                    padding: const EdgeInsets.only(bottom: 24, top: 4),
                                    itemCount: items.length,
                                    itemBuilder: (_, i) => CalmFadeSlide(
                                      index: i,
                                      child: RequestCard(
                                        request: items[i],
                                        onTap: () => _openDetail(items[i].id),
                                      ),
                                    ),
                                  ),
                      ),
          ),
        ],
      ),
      ),
    );
  }
}

class _SereneRadarPainter extends CustomPainter {
  final double progress;
  _SereneRadarPainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = size.width / 2;

    for (var i = 0; i < 3; i++) {
      final phase = (progress + i / 3.0) % 1.0;
      final r = 12 + (maxR - 12) * phase;
      final paint = Paint()
        ..color = Colors.white.withValues(alpha: (1 - phase) * 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      canvas.drawCircle(center, r, paint);
    }

    final sweepPaint = Paint()
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi * 0.65,
        colors: [
          Colors.white.withValues(alpha: 0.0),
          Colors.white.withValues(alpha: 0.28),
        ],
        transform: GradientRotation(progress * 2 * math.pi),
      ).createShader(Rect.fromCircle(center: center, radius: maxR));
    canvas.drawCircle(center, maxR - 2, sweepPaint);

    canvas.drawCircle(
      center,
      16,
      Paint()..color = Colors.white.withValues(alpha: 0.22),
    );
  }

  @override
  bool shouldRepaint(covariant _SereneRadarPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _ModePill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            color: selected ? AegisTheme.primaryTeal : Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 12.5,
          ),
        ),
      ),
    );
  }
}
