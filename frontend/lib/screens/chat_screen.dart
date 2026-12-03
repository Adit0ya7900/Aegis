import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/chat_message.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../services/socket_service.dart';
import '../theme/aegis_theme.dart';

class ChatScreen extends StatefulWidget {
  final String requestId;
  final String requestTitle;
  final ApiService api;
  final SocketService socketService;
  final LocationService locationService;

  const ChatScreen({
    super.key,
    required this.requestId,
    required this.requestTitle,
    required this.api,
    required this.socketService,
    required this.locationService,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _msgCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final List<ChatMessage> _messages = [];
  StreamSubscription<ChatMessage>? _sub;
  bool _loading = true;
  bool _sending = false;
  String? _error;

  static const _quickReplies = [
    'On my way now!',
    'Bringing water & first aid',
    'Share your exact landmark?',
    'Reached nearby, looking for you',
  ];

  @override
  void initState() {
    super.initState();
    _loadHistory();
    widget.socketService.joinRequestChat(widget.requestId);
    _sub = widget.socketService.chatMessages.listen((msg) {
      if (msg.requestId != widget.requestId) return;
      if (_messages.any((m) => m.id == msg.id)) return;
      if (!mounted) return;
      setState(() => _messages.add(msg));
      _scrollToBottom();
    });
  }

  Future<void> _loadHistory() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final msgs = await widget.api.fetchChatMessages(widget.requestId);
      if (!mounted) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(msgs);
        _loading = false;
      });
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendText([String? overrideText]) async {
    final text = (overrideText ?? _msgCtrl.text).trim();
    if (text.isEmpty || _sending) return;
    if (overrideText == null) _msgCtrl.clear();

    setState(() => _sending = true);
    try {
      final result = await widget.api.sendChatMessage(
        requestId: widget.requestId,
        text: text,
      );
      if (!mounted) return;
      setState(() {
        if (!_messages.any((m) => m.id == result.message.id)) {
          _messages.add(result.message);
        }
        if (result.ragReply != null &&
            !_messages.any((m) => m.id == result.ragReply!.id)) {
          _messages.add(result.ragReply!);
        }
      });
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to send: $e')),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _askRagGuide() async {
    final qCtrl = TextEditingController(text: _msgCtrl.text.trim());
    final confirmed = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ask Aegis Care Guide (RAG)'),
        content: TextField(
          controller: qCtrl,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'What do you need interim guidance on?',
            hintText: 'e.g. How to keep wound clean while waiting?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, qCtrl.text.trim()),
            icon: const Icon(Icons.auto_awesome_rounded),
            label: const Text('Get Suggestion'),
          ),
        ],
      ),
    );
    if (confirmed == null) return;
    setState(() => _sending = true);
    try {
      final msg = await widget.api.askRagAssistant(
        requestId: widget.requestId,
        question: confirmed,
      );
      if (!mounted) return;
      if (!_messages.any((m) => m.id == msg.id)) {
        setState(() => _messages.add(msg));
        _scrollToBottom();
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _shareGpsPing() async {
    try {
      final gps = await widget.locationService.getCurrentGpsLocation();
      await _sendText(
        'Live GPS ping: ${gps.latitude.toStringAsFixed(5)}, ${gps.longitude.toStringAsFixed(5)}',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    widget.socketService.leaveRequestChat(widget.requestId);
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final myId = widget.api.currentUser?.id;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Helpers Coordination Chat', style: TextStyle(fontSize: 16)),
            Text(
              widget.requestTitle,
              style: const TextStyle(fontSize: 12, color: AegisTheme.inkMuted),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Ask Aegis Care Guide (RAG)',
            onPressed: _sending ? null : _askRagGuide,
            icon: const Icon(Icons.auto_awesome_rounded, color: AegisTheme.warmAmber),
          ),
          IconButton(
            tooltip: 'Share GPS Location Ping',
            onPressed: _shareGpsPing,
            icon: const Icon(Icons.my_location_rounded, color: AegisTheme.primaryTeal),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(_error!, textAlign: TextAlign.center),
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        itemCount: _messages.length,
                        itemBuilder: (context, index) {
                          final msg = _messages[index];
                          if (msg.messageType == 'rag_suggestion') {
                            return Container(
                              margin: const EdgeInsets.symmetric(vertical: 8),
                              padding: const EdgeInsets.all(15),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    AegisTheme.mintTint,
                                    const Color(0xFFF6FCF8),
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(18),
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
                                        padding: const EdgeInsets.all(6),
                                        decoration: BoxDecoration(
                                          color: AegisTheme.primaryGreen,
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: const Icon(
                                          Icons.auto_awesome_rounded,
                                          size: 14,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      const Text(
                                        'Aegis Care Guide (RAG Suggestion)',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: AegisTheme.primaryGreen,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 9),
                                  Text(
                                    msg.messageText,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      height: 1.45,
                                      color: AegisTheme.inkDark,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }
                          if (msg.messageType == 'system') {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AegisTheme.mintTint,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    msg.messageText,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AegisTheme.primaryTeal,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }

                          final isMe = msg.senderId == myId;
                          final timeStr = DateFormat('h:mm a').format(
                            msg.createdAt.toLocal(),
                          );
                          final initial = msg.senderName.isNotEmpty
                              ? msg.senderName[0].toUpperCase()
                              : 'H';
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              mainAxisAlignment: isMe
                                  ? MainAxisAlignment.end
                                  : MainAxisAlignment.start,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                if (!isMe) ...[
                                  CircleAvatar(
                                    radius: 14,
                                    backgroundColor: AegisTheme.mintTint,
                                    child: Text(
                                      initial,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: AegisTheme.primaryTeal,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  constraints: const BoxConstraints(maxWidth: 285),
                                  decoration: BoxDecoration(
                                    gradient: isMe ? AegisTheme.heroGradient : null,
                                    color: isMe ? null : Colors.white,
                                    borderRadius: BorderRadius.only(
                                      topLeft: const Radius.circular(16),
                                      topRight: const Radius.circular(16),
                                      bottomLeft: Radius.circular(isMe ? 16 : 4),
                                      bottomRight: Radius.circular(isMe ? 4 : 16),
                                    ),
                                    border: isMe
                                        ? null
                                        : Border.all(
                                            color: const Color(0xFFDDE6E8),
                                          ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      if (!isMe)
                                        Padding(
                                          padding: const EdgeInsets.only(bottom: 3),
                                          child: Text(
                                            msg.senderName,
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                              color: AegisTheme.primaryTeal,
                                            ),
                                          ),
                                        ),
                                      Text(
                                        msg.messageText,
                                        style: TextStyle(
                                          color: isMe
                                              ? Colors.white
                                              : AegisTheme.inkDark,
                                          fontSize: 14,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        timeStr,
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: isMe
                                              ? Colors.white70
                                              : Colors.black45,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
          ),
          // Prominent Ask Care Guide + One-tap quick replies for helpers
          Container(
            color: Colors.white,
            height: 46,
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              scrollDirection: Axis.horizontal,
              children: [
                ActionChip(
                  avatar: const Icon(
                    Icons.auto_awesome_rounded,
                    size: 15,
                    color: AegisTheme.primaryGreen,
                  ),
                  backgroundColor: AegisTheme.mintTint,
                  label: const Text(
                    'Ask Care Guide (RAG)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AegisTheme.primaryGreen,
                    ),
                  ),
                  onPressed: _sending ? null : _askRagGuide,
                ),
                const SizedBox(width: 6),
                ..._quickReplies.map(
                  (reply) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ActionChip(
                      label: Text(
                        reply,
                        style: const TextStyle(fontSize: 12),
                      ),
                      onPressed: _sending ? null : () => _sendText(reply),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Color(0xFFE1E8EA))),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _msgCtrl,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendText(),
                      decoration: const InputDecoration(
                        hintText: 'Message people coming to help...',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : () => _sendText(),
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
