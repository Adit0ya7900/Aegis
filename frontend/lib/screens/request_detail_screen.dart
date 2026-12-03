import 'package:material_ui/material_ui.dart';

import '../models/chat_message.dart';
import '../models/help_request.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../services/socket_service.dart';
import '../theme/aegis_theme.dart';
import '../widgets/media_player_card.dart';
import 'chat_screen.dart';

class RequestDetailScreen extends StatefulWidget {
  final String requestId;
  final ApiService api;
  final SocketService socketService;
  final LocationService locationService;

  const RequestDetailScreen({
    super.key,
    required this.requestId,
    required this.api,
    required this.socketService,
    required this.locationService,
  });

  @override
  State<RequestDetailScreen> createState() => _RequestDetailScreenState();
}

class _RequestDetailScreenState extends State<RequestDetailScreen> {
  HelpRequest? _request;
  List<HelpResponseItem> _helpers = [];
  HelpCompletionRecord? _completion;
  ChatMessage? _ragSuggestion;
  bool _loading = true;
  bool _actionLoading = false;
  bool _refreshingRag = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await widget.api.fetchRequestDetail(widget.requestId);
      if (!mounted) return;
      setState(() {
        _request = detail.request;
        _helpers = detail.helpers;
        _completion = detail.completion;
        _ragSuggestion = detail.ragSuggestion;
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

  Future<void> _joinToHelp() async {
    final etaCtrl = TextEditingController(text: '15');
    final noteCtrl = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("I'm Coming to Help"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'You will be connected to the shared text chatbox with the requester and other helpers.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: etaCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Estimated Arrival (minutes)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(
                labelText: 'Note (e.g. Bringing first aid kit)',
              ),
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
            child: const Text('Join & Open Chat'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    setState(() => _actionLoading = true);

    try {
      double? lat;
      double? lon;
      try {
        final gps = await widget.locationService.getCurrentGpsLocation();
        lat = gps.latitude;
        lon = gps.longitude;
      } catch (_) {}

      await widget.api.joinToHelp(
        requestId: widget.requestId,
        etaMinutes: int.tryParse(etaCtrl.text.trim()),
        note: noteCtrl.text.trim(),
        latitude: lat,
        longitude: lon,
      );
      await _load();
      if (mounted) _openChat();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) setState(() => _actionLoading = false);
    }
  }

  void _openChat() {
    final req = _request;
    if (req == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          requestId: req.id,
          requestTitle: req.title,
          api: widget.api,
          socketService: widget.socketService,
          locationService: widget.locationService,
        ),
      ),
    );
  }

  Future<void> _refreshRagSuggestion() async {
    setState(() => _refreshingRag = true);
    try {
      final msg = await widget.api.askRagAssistant(requestId: widget.requestId);
      if (!mounted) return;
      setState(() => _ragSuggestion = msg);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) setState(() => _refreshingRag = false);
    }
  }

  Future<void> _markResolved() async {
    String outcome = 'helped';
    final notesCtrl = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Save Helped / Completed Record'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: outcome,
                decoration: const InputDecoration(labelText: 'Outcome'),
                items: const [
                  DropdownMenuItem(value: 'helped', child: Text('Person Helped')),
                  DropdownMenuItem(value: 'completed', child: Text('Help Completed')),
                  DropdownMenuItem(
                    value: 'referred_to_clinic',
                    child: Text('Referred to Clinic / Hospital'),
                  ),
                  DropdownMenuItem(value: 'partial_aid', child: Text('Partial Aid Given')),
                ],
                onChanged: (v) {
                  if (v != null) setDlgState(() => outcome = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Resolution Notes (Optional)',
                  hintText: 'e.g. Delivered medical kit and clean water',
                ),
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
              child: const Text('Save Record'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return;
    setState(() => _actionLoading = true);
    try {
      await widget.api.completeHelpRequest(
        requestId: widget.requestId,
        outcome: outcome,
        resolutionNotes: notesCtrl.text,
      );
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Help completion record saved to database.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) setState(() => _actionLoading = false);
    }
  }

  Future<void> _markArrived() async {
    setState(() => _actionLoading = true);
    try {
      await widget.api.updateHelperStatus(
        requestId: widget.requestId,
        status: 'arrived',
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) setState(() => _actionLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final myId = widget.api.currentUser?.id;
    final req = _request;
    final isRequester = req != null && req.requesterId == myId;
    final canOpenChat = req != null && (isRequester || req.iAmHelping);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Help Case & Responders'),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null || req == null
              ? Center(child: Text(_error ?? 'Not found'))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              AegisTheme.urgencyColor(req.urgency),
                              AegisTheme.urgencyColor(req.urgency)
                                  .withValues(alpha: 0.8),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    '${req.urgency.toUpperCase()} • ${AegisTheme.categoryLabel(req.category)}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    req.status.replaceAll('_', ' ').toUpperCase(),
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: AegisTheme.urgencyColor(req.urgency),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              req.title,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Requested by ${req.requesterName}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                color: Colors.white70,
                              ),
                            ),
                            if (req.description.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text(
                                req.description,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                const Icon(
                                  Icons.location_on_rounded,
                                  size: 16,
                                  color: Colors.white70,
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    req.locationLabel?.isNotEmpty == true
                                        ? '${req.locationLabel} (${req.latitude.toStringAsFixed(4)}, ${req.longitude.toStringAsFixed(4)})'
                                        : 'GPS: ${req.latitude.toStringAsFixed(5)}, ${req.longitude.toStringAsFixed(5)}',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: Colors.white70,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (req.mediaType != 'none' &&
                          req.mediaUrl != null &&
                          req.mediaUrl!.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        MediaPlayerCard(
                          mediaType: req.mediaType,
                          mediaUrl: widget.api.resolveMediaUrl(req.mediaUrl),
                        ),
                      ],
                      if (_ragSuggestion != null) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFE6F5ED), Color(0xFFF6FCF8)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: AegisTheme.primaryGreen.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(7),
                                    decoration: BoxDecoration(
                                      color: AegisTheme.primaryGreen,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Icon(
                                      Icons.auto_awesome_rounded,
                                      size: 16,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  const Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Aegis Care Guide (LLM + RAG)',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13.5,
                                            color: AegisTheme.primaryGreen,
                                          ),
                                        ),
                                        Text(
                                          'Interim guidance while nearby help is on the way',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: AegisTheme.inkMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (canOpenChat)
                                    IconButton(
                                      tooltip: 'Regenerate AI Suggestion',
                                      onPressed: _refreshingRag
                                          ? null
                                          : _refreshRagSuggestion,
                                      icon: _refreshingRag
                                          ? const SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            )
                                          : const Icon(
                                              Icons.refresh_rounded,
                                              color: AegisTheme.primaryGreen,
                                            ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                _ragSuggestion!.messageText,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  height: 1.45,
                                  color: AegisTheme.inkDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          const Text(
                            'People Coming to Help',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(width: 8),
                          CircleAvatar(
                            radius: 12,
                            backgroundColor: AegisTheme.mintTint,
                            child: Text(
                              '${_helpers.length}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: AegisTheme.primaryTeal,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (_helpers.isEmpty)
                        const Card(
                          child: Padding(
                            padding: EdgeInsets.all(16),
                            child: Text(
                              'No helpers have joined yet. Nearby people within 5 km have been alerted.',
                            ),
                          ),
                        )
                      else
                        ..._helpers.map(
                          (h) => Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: AegisTheme.mintTint,
                                child: Text(
                                  h.fullName.isNotEmpty
                                      ? h.fullName[0].toUpperCase()
                                      : 'H',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: AegisTheme.primaryTeal,
                                  ),
                                ),
                              ),
                              title: Text(
                                h.fullName,
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              subtitle: Text(
                                [
                                  h.status.toUpperCase(),
                                  if (h.etaMinutes != null)
                                    'ETA ${h.etaMinutes} min',
                                  if (h.note != null && h.note!.isNotEmpty) h.note!,
                                ].join(' • '),
                              ),
                              trailing: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: h.status == 'arrived'
                                      ? AegisTheme.safeGreen.withValues(alpha: 0.14)
                                      : AegisTheme.mintTint,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  h.status.toUpperCase(),
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: h.status == 'arrived'
                                        ? AegisTheme.safeGreen
                                        : AegisTheme.primaryTeal,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (_completion != null) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AegisTheme.safeGreen.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: AegisTheme.safeGreen.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(
                                    Icons.verified_rounded,
                                    color: AegisTheme.safeGreen,
                                  ),
                                  SizedBox(width: 8),
                                  Text(
                                    'Saved Help Completion Record',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: AegisTheme.safeGreen,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Outcome: ${_completion!.outcome.replaceAll('_', ' ').toUpperCase()} • Helpers: ${_completion!.helpersCount}'
                                '${_completion!.responseTimeMinutes != null ? ' • Response: ${_completion!.responseTimeMinutes} min' : ''}',
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              if (_completion!.resolutionNotes != null &&
                                  _completion!.resolutionNotes!.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(_completion!.resolutionNotes!),
                              ],
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      if (canOpenChat) ...[
                        FilledButton.icon(
                          onPressed: _openChat,
                          icon: const Icon(Icons.forum_rounded),
                          label: const Text('Open Helpers Chat & Care Guide'),
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (!isRequester && !req.iAmHelping && req.status != 'resolved')
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AegisTheme.sosCoral,
                          ),
                          onPressed: _actionLoading ? null : _joinToHelp,
                          icon: const Icon(Icons.directions_run_rounded),
                          label: const Text("I'm Coming to Help"),
                        ),
                      if (!isRequester && req.iAmHelping && req.status != 'resolved') ...[
                        OutlinedButton.icon(
                          onPressed: _actionLoading ? null : _markArrived,
                          icon: const Icon(Icons.check_circle_outline_rounded),
                          label: const Text('Mark Myself as Arrived'),
                        ),
                        const SizedBox(height: 8),
                      ],
                      if ((isRequester || req.iAmHelping) && req.status != 'resolved')
                        OutlinedButton.icon(
                          onPressed: _actionLoading ? null : _markResolved,
                          icon: const Icon(Icons.verified_rounded),
                          label: const Text('Mark Helped & Save Record'),
                        ),
                    ],
                  ),
                ),
    );
  }
}
