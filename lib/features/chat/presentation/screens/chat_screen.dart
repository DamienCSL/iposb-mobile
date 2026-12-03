import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/datasources/chat_api_datasource.dart';
import '../providers/chat_providers.dart';

/// In-app chat for pickup or delivery coordination with the assigned driver.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({
    super.key,
    required this.cnNo,
    required this.threadType,
    this.title,
  });

  final String cnNo;
  final String threadType;
  final String? title;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();

  ChatApiDataSource? _api;
  Map<String, dynamic>? _thread;
  List<Map<String, dynamic>> _messages = [];
  List<Map<String, dynamic>> _faq = [];
  bool _loading = true;
  bool _sending = false;
  String? _error;
  Timer? _pollTimer;
  int _lastMessageId = 0;

  bool get _isSupport => widget.threadType == 'support';

  String get _screenTitle {
    if (widget.title != null && widget.title!.isNotEmpty) {
      return widget.title!;
    }
    return switch (widget.threadType) {
      'pickup' => 'Pickup chat',
      'delivery' => 'Delivery chat',
      _ => 'Help & support',
    };
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    _api = ref.read(chatApiDataSourceProvider);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_isSupport) {
        _faq = await _api!.listFaq();
      }
      _thread = await _api!.openThread(
        cnNo: widget.cnNo,
        threadType: widget.threadType,
      );
      final threadId = _threadId;
      if (threadId != null) {
        _messages = await _api!.listMessages(threadId);
        _syncLastId();
      }
      _pollTimer?.cancel();
      _pollTimer = Timer.periodic(const Duration(seconds: 6), (_) => _poll());
    } catch (e) {
      _error = '$e';
    } finally {
      if (mounted) setState(() => _loading = false);
      _scrollToBottom();
    }
  }

  int? get _threadId {
    final id = _thread?['id'];
    if (id is int) return id;
    if (id is num) return id.toInt();
    return int.tryParse('${id ?? ''}');
  }

  void _syncLastId() {
    for (final m in _messages) {
      final id = m['id'];
      final n = id is int ? id : int.tryParse('$id') ?? 0;
      if (n > _lastMessageId) _lastMessageId = n;
    }
  }

  Future<void> _poll() async {
    final threadId = _threadId;
    if (_api == null || threadId == null || !mounted) return;
    try {
      final newer = await _api!.listMessages(threadId, afterId: _lastMessageId);
      if (newer.isEmpty || !mounted) return;
      setState(() {
        _messages = [..._messages, ...newer];
        _syncLastId();
      });
      _scrollToBottom();
    } catch (_) {}
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    final threadId = _threadId;
    if (_api == null || threadId == null) return;

    setState(() => _sending = true);
    _controller.clear();
    try {
      await _api!.sendMessage(threadId: threadId, body: text);
      final refreshed = await _api!.listMessages(threadId);
      if (mounted) {
        setState(() {
          _messages = refreshed;
          _syncLastId();
        });
      }
      _scrollToBottom();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not send: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _askFaq(String questionId) async {
    if (_api == null) return;
    setState(() => _sending = true);
    try {
      final result = await _api!.helpAsk(
        cnNo: widget.cnNo,
        questionId: questionId,
      );
      final thread = result['thread'];
      if (thread is Map) {
        _thread = Map<String, dynamic>.from(thread);
      }
      final msgs = result['messages'];
      if (msgs is List) {
        _messages = msgs.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        _syncLastId();
      }
      _scrollToBottom();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not load answer: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _escalate() async {
    final threadId = _threadId;
    if (_api == null || threadId == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Talk to customer service?'),
        content: const Text(
          'A customer service agent will reply in this chat for refund, '
          'cancel after pickup, or other issues.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not now')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Continue')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _api!.escalate(threadId);
      final refreshed = await _api!.listMessages(threadId);
      setState(() {
        _thread = {...?_thread, 'escalated': true};
        _messages = refreshed;
        _syncLastId();
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not escalate: $e')),
        );
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final escalated = _thread?['escalated'] == true;

    return Scaffold(
      appBar: AppBar(
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_screenTitle),
              Text(
                widget.cnNo,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(onPressed: _bootstrap, child: const Text('Retry')),
                      ],
                    ),
                  ),
                )
              : Column(
                  children: [
                    if (_isSupport && _faq.isNotEmpty) ...[
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        child: Row(
                          children: [
                            for (var i = 0; i < _faq.length; i++) ...[
                              if (i > 0) const SizedBox(width: 8),
                              ActionChip(
                                label: Text(
                                  '${_faq[i]['question']}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                                onPressed: _sending
                                    ? null
                                    : () => _askFaq('${_faq[i]['id']}'),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                    ],
                    Expanded(
                      child: ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.all(16),
                        itemCount: _messages.length,
                        itemBuilder: (context, i) => _MessageBubble(
                          message: _messages[i],
                          theme: theme,
                        ),
                      ),
                    ),
                    if (_isSupport && !escalated)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: _escalate,
                            icon: const Icon(Icons.support_agent),
                            label: const Text('Talk to customer service'),
                          ),
                        ),
                      ),
                    Material(
                      elevation: 8,
                      child: SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _controller,
                                  minLines: 1,
                                  maxLines: 4,
                                  textInputAction: TextInputAction.send,
                                  onSubmitted: (_) => _send(),
                                  decoration: InputDecoration(
                                    hintText: _isSupport
                                        ? 'Ask a question…'
                                        : 'Type a message…',
                                    border: const OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.filled(
                                onPressed: _sending ? null : _send,
                                icon: _sending
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Icon(Icons.send),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.theme});

  final Map<String, dynamic> message;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final role = '${message['senderRole'] ?? ''}';
    final isMine = role == 'customer' || role == 'driver';
    final isBot = role == 'bot';
    final isCs = role == 'cs';
    final align = isMine ? Alignment.centerRight : Alignment.centerLeft;
    final bg = isMine
        ? theme.colorScheme.primaryContainer
        : isCs
            ? theme.colorScheme.tertiaryContainer
            : isBot
                ? theme.colorScheme.surfaceContainerHighest
                : theme.colorScheme.surfaceContainerLow;

    return Align(
      alignment: align,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.82),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment:
              isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Text(
              '${message['senderName'] ?? role}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text('${message['body'] ?? ''}'),
          ],
        ),
      ),
    );
  }
}
