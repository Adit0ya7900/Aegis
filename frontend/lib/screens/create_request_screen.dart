import 'dart:math' as math;
import 'package:flutter/foundation.dart' show Uint8List, kIsWeb;
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../services/api_service.dart';
import '../services/location_service.dart';
import '../theme/aegis_theme.dart';
import '../widgets/calm_aurora_background.dart';

class CreateRequestScreen extends StatefulWidget {
  final ApiService api;
  final LocationService locationService;
  final void Function(String requestId, int notifiedCount) onCreated;

  const CreateRequestScreen({
    super.key,
    required this.api,
    required this.locationService,
    required this.onCreated,
  });

  @override
  State<CreateRequestScreen> createState() => _CreateRequestScreenState();
}

class _CreateRequestScreenState extends State<CreateRequestScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _landmarkCtrl = TextEditingController();

  final _audioRecorder = AudioRecorder();
  final _imagePicker = ImagePicker();
  late final AnimationController _recPulseCtrl;

  String _category = 'health';
  String _urgency = 'critical';
  double _radiusKm = 5.0;

  double? _latitude;
  double? _longitude;
  bool _fetchingGps = false;
  String? _gpsError;

  bool _isRecordingAudio = false;
  Uint8List? _mediaBytes;
  String? _mediaFilename;
  String? _mediaKind; // 'audio' | 'video'
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _recPulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _refreshGps();
  }

  @override
  void dispose() {
    _recPulseCtrl.dispose();
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _landmarkCtrl.dispose();
    _audioRecorder.dispose();
    super.dispose();
  }

  Future<void> _setManualCoordinates() async {
    final latCtrl = TextEditingController(
      text: (_latitude ?? widget.api.currentUser?.latitude ?? 28.6139).toString(),
    );
    final lonCtrl = TextEditingController(
      text: (_longitude ?? widget.api.currentUser?.longitude ?? 77.2090).toString(),
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Set Help GPS Location'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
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
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    if (saved == true) {
      final lat = double.tryParse(latCtrl.text.trim());
      final lon = double.tryParse(lonCtrl.text.trim());
      if (lat != null && lon != null && lat >= -90 && lat <= 90 && lon >= -180 && lon <= 180) {
        widget.locationService.setManualLocation(lat, lon);
        if (!mounted) return;
        setState(() {
          _latitude = lat;
          _longitude = lon;
          _gpsError = null;
        });
      }
    }
  }

  Future<void> _refreshGps({bool forceDeviceGps = false}) async {
    setState(() {
      _fetchingGps = true;
      _gpsError = null;
    });
    try {
      final loc = await widget.locationService.getCurrentGpsLocation(
        forceDeviceGps: forceDeviceGps,
      );
      if (!mounted) return;
      setState(() {
        _latitude = loc.latitude;
        _longitude = loc.longitude;
        _fetchingGps = false;
      });
    } catch (e) {
      if (!mounted) return;
      final savedLat = widget.api.currentUser?.latitude;
      final savedLon = widget.api.currentUser?.longitude;
      setState(() {
        if (savedLat != null && savedLon != null) {
          _latitude = savedLat;
          _longitude = savedLon;
        } else {
          _gpsError = e.toString();
        }
        _fetchingGps = false;
      });
    }
  }

  Future<void> _toggleAudioRecording() async {
    try {
      if (_isRecordingAudio) {
        final recordedPath = await _audioRecorder.stop();
        if (!mounted) return;
        if (recordedPath != null) {
          Uint8List bytes;
          String filename;
          if (kIsWeb && recordedPath.startsWith('blob:')) {
            final res = await http.get(Uri.parse(recordedPath));
            bytes = res.bodyBytes;
            filename = 'help_audio.webm';
          } else {
            bytes = await XFile(recordedPath).readAsBytes();
            filename = recordedPath.split('/').last;
          }
          if (!mounted) return;
          setState(() {
            _isRecordingAudio = false;
            _mediaBytes = bytes;
            _mediaFilename = filename;
            _mediaKind = 'audio';
          });
        } else {
          setState(() => _isRecordingAudio = false);
        }
      } else {
        final hasPerm = await _audioRecorder.hasPermission();
        if (!hasPerm) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Microphone permission is required.')),
          );
          return;
        }
        String filePath = '';
        if (!kIsWeb) {
          final dir = await getTemporaryDirectory();
          filePath =
              '${dir.path}/aegis_help_${DateTime.now().millisecondsSinceEpoch}.m4a';
        }
        await _audioRecorder.start(
          const RecordConfig(encoder: AudioEncoder.aacLc),
          path: filePath,
        );
        if (!mounted) return;
        setState(() {
          _isRecordingAudio = true;
          _mediaBytes = null;
          _mediaFilename = null;
          _mediaKind = null;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isRecordingAudio = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Audio recording error: $e')),
      );
    }
  }

  Future<void> _pickOrRecordVideo(ImageSource source) async {
    try {
      final picked = await _imagePicker.pickVideo(
        source: source,
        maxDuration: const Duration(minutes: 2),
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _mediaBytes = bytes;
        _mediaFilename = picked.name;
        _mediaKind = 'video';
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Video capture error: $e')),
      );
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_latitude == null || _longitude == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('GPS location is required to alert people within 5 km.'),
        ),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final result = await widget.api.createHelpRequest(
        title: _titleCtrl.text,
        description: _descCtrl.text,
        category: _category,
        urgency: _urgency,
        latitude: _latitude!,
        longitude: _longitude!,
        locationLabel: _landmarkCtrl.text,
        radiusKm: _radiusKm,
        mediaBytes: _mediaBytes,
        mediaFilename: _mediaFilename,
        mediaKind: _mediaKind,
      );

      if (!mounted) return;
      _titleCtrl.clear();
      _descCtrl.clear();
      _landmarkCtrl.clear();
      setState(() {
        _mediaBytes = null;
        _mediaFilename = null;
        _mediaKind = null;
      });
      widget.onCreated(result.request.id, result.notifiedCount);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categoryItems = [
      (id: 'health', label: 'Medical', icon: Icons.medical_services_rounded),
      (id: 'food_water', label: 'Water/Food', icon: Icons.water_drop_rounded),
      (id: 'shelter', label: 'Shelter', icon: Icons.night_shelter_rounded),
      (id: 'rescue', label: 'Rescue', icon: Icons.emergency_rounded),
      (id: 'supplies', label: 'Supplies', icon: Icons.inventory_2_rounded),
      (id: 'other', label: 'Other', icon: Icons.volunteer_activism_rounded),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Send Help Beacon')),
      body: CalmAuroraBackground(
        child: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AegisTheme.mintTint,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AegisTheme.primaryTeal.withValues(alpha: 0.2),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: AegisTheme.primaryTeal,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.gps_fixed_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _fetchingGps
                        ? const Text('Fetching mobile GPS coordinates...')
                        : _latitude != null
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'GPS Beacon Locked',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                  Text(
                                    '${_latitude!.toStringAsFixed(5)}, ${_longitude!.toStringAsFixed(5)}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AegisTheme.inkMuted,
                                    ),
                                  ),
                                ],
                              )
                            : Text(
                                _gpsError ?? 'GPS location not fetched yet',
                                style: const TextStyle(color: AegisTheme.sosCoral),
                              ),
                  ),
                  IconButton(
                    tooltip: 'Set Coordinates Manually',
                    onPressed: _setManualCoordinates,
                    icon: const Icon(Icons.edit_location_alt_rounded, size: 20),
                  ),
                  TextButton.icon(
                    onPressed: _fetchingGps
                        ? null
                        : () => _refreshGps(forceDeviceGps: true),
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Sync'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Select Category',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 1.45,
              children: categoryItems.map((cat) {
                final selected = _category == cat.id;
                final color = AegisTheme.categoryColor(cat.id);
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => setState(() => _category = cat.id),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    decoration: BoxDecoration(
                      color: selected
                          ? color.withValues(alpha: 0.14)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: selected ? color : const Color(0xFFDFEAEC),
                        width: selected ? 1.8 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          cat.icon,
                          color: selected ? color : AegisTheme.inkMuted,
                          size: 22,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          cat.label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: selected ? color : AegisTheme.inkDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            const Text(
              'Urgency Level',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                ('critical', 'Critical', Icons.warning_amber_rounded),
                ('high', 'High', Icons.priority_high_rounded),
                ('medium', 'Medium', Icons.info_outline_rounded),
              ].map((u) {
                final selected = _urgency == u.$1;
                final color = AegisTheme.urgencyColor(u.$1);
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setState(() => _urgency = u.$1),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: selected ? color : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected ? color : const Color(0xFFDFEAEC),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              u.$3,
                              size: 16,
                              color: selected ? Colors.white : color,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              u.$2,
                              style: TextStyle(
                                color: selected ? Colors.white : AegisTheme.inkDark,
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _titleCtrl,
              decoration: const InputDecoration(
                labelText: 'What help do you need?',
                hintText: 'e.g. Need medical kit / clean drinking water',
              ),
              validator: (v) =>
                  (v == null || v.trim().length < 3) ? 'Describe what is needed' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Details for Nearby Helpers',
                hintText: 'Number of people, symptoms, road conditions...',
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _landmarkCtrl,
              decoration: const InputDecoration(
                labelText: 'Village / Remote Landmark (Optional)',
                hintText: 'Near Old Primary School / River Bridge',
                prefixIcon: Icon(Icons.place_outlined),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Alert Radius',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AegisTheme.mintTint,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${_radiusKm.toStringAsFixed(0)} km',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AegisTheme.primaryTeal,
                    ),
                  ),
                ),
              ],
            ),
            Slider(
              value: _radiusKm,
              min: 1,
              max: 10,
              divisions: 9,
              label: '${_radiusKm.toStringAsFixed(0)} km',
              onChanged: (v) => setState(() => _radiusKm = v),
            ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.perm_media_rounded, color: AegisTheme.primaryTeal),
                        SizedBox(width: 8),
                        Text(
                          'Voice or Video Help Message',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Send a voice recording or video clip so nearby responders immediately see or hear what is needed.',
                      style: TextStyle(fontSize: 13, color: AegisTheme.inkMuted),
                    ),
                    const SizedBox(height: 12),
                    if (_isRecordingAudio)
                      AnimatedBuilder(
                        animation: _recPulseCtrl,
                        builder: (context, _) => Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: AegisTheme.sosCoral.withValues(
                              alpha: 0.08 + 0.06 * _recPulseCtrl.value,
                            ),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.mic_rounded, color: AegisTheme.sosCoral),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  'Recording audio help message...',
                                  style: TextStyle(
                                    color: AegisTheme.sosCoral,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Row(
                                children: List.generate(5, (i) {
                                  final h = 6.0 +
                                      12.0 *
                                          (0.5 +
                                              0.5 *
                                                  math.sin(
                                                    (_recPulseCtrl.value * math.pi) +
                                                        i * 0.9,
                                                  ));
                                  return Container(
                                    width: 3,
                                    height: h,
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 1.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AegisTheme.sosCoral,
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  );
                                }),
                              ),
                            ],
                          ),
                        ),
                      ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: _toggleAudioRecording,
                          icon: Icon(
                            _isRecordingAudio
                                ? Icons.stop_circle_rounded
                                : Icons.mic_rounded,
                            color: _isRecordingAudio ? AegisTheme.sosCoral : null,
                          ),
                          label: Text(
                            _isRecordingAudio ? 'Stop Audio' : 'Record Audio',
                          ),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: () => _pickOrRecordVideo(ImageSource.camera),
                          icon: const Icon(Icons.videocam_rounded),
                          label: const Text('Record Video'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _pickOrRecordVideo(ImageSource.gallery),
                          icon: const Icon(Icons.video_library_rounded),
                          label: const Text('Pick Video'),
                        ),
                      ],
                    ),
                    if (_mediaBytes != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AegisTheme.mintTint,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _mediaKind == 'video'
                                  ? Icons.videocam_rounded
                                  : Icons.audiotrack_rounded,
                              color: AegisTheme.primaryTeal,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${_mediaKind == 'video' ? 'Video' : 'Audio'} Ready',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    _mediaFilename ?? 'Recorded media',
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () => setState(() {
                                _mediaBytes = null;
                                _mediaFilename = null;
                                _mediaKind = null;
                              }),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Container(
              decoration: BoxDecoration(
                gradient: AegisTheme.sosGradient,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: AegisTheme.sosCoral.withValues(alpha: 0.35),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: _submitting ? null : _submit,
                icon: _submitting
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.campaign_rounded),
                label: Text(
                  _submitting
                      ? 'Broadcasting Alert...'
                      : 'Send Help Alert Within ${_radiusKm.toStringAsFixed(0)} km',
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
        ),
      ),
    );
  }
}
