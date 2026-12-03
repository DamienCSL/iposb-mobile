import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/datasources/chat_api_datasource.dart';
import '../providers/chat_providers.dart';

/// Ticket-based customer service (not live chat).
/// Customer submits an inquiry, CS replies on the ticket, then the customer
/// must submit a follow-up to continue.
class SupportTicketScreen extends ConsumerStatefulWidget {
  const SupportTicketScreen({super.key, required this.cnNo});

  final String cnNo;

  @override
  ConsumerState<SupportTicketScreen> createState() => _SupportTicketScreenState();
}

class _SupportTicketScreenState extends ConsumerState<SupportTicketScreen> {
  final _issueController = TextEditingController();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _scrollController = ScrollController();

  ChatApiDataSource? _api;
  Map<String, dynamic>? _thread;
  List<Map<String, dynamic>> _messages = [];
  Map<String, String> _categories = {};
  Map<String, List<Map<String, dynamic>>> _problemTypes = {};
  String _category = 'other';
  String _problemType = 'other';
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  Timer? _pollTimer;

  bool get _escalated => _thread?['escalated'] == true;
  String get _queue {
    final q = '${_thread?['csQueue'] ?? ''}';
    if (q == 'closed' || '${_thread?['status']}' == 'closed') return 'closed';
    if (q == 'in_progress') return 'in_progress';
    return 'waiting';
  }

  String get _turn => '${_thread?['ticketTurn'] ?? (_escalated ? 'cs' : '')}';

  bool get _canSubmit {
    if (_queue == 'closed') return false;
    if (!_escalated) return true;
    return _turn == 'customer';
  }

  int? get _threadId {
    final id = _thread?['id'];
    if (id is int) return id;
    if (id is num) return id.toInt();
    return int.tryParse('${id ?? ''}');
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _issueController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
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
      await _loadLookups();
      await _loadThread();
      _pollTimer?.cancel();
      _pollTimer = Timer.periodic(const Duration(seconds: 8), (_) => _poll());
    } catch (e) {
      _error = '$e';
    } finally {
      if (mounted) setState(() => _loading = false);
      _scrollToBottom();
    }
  }

  Future<void> _loadLookups() async {
    final cats = await _api!.listCategories();
    final rawCats = cats['categories'];
    final rawTypes = cats['problemTypes'];
    final nextCats = <String, String>{};
    if (rawCats is Map) {
      rawCats.forEach((k, v) {
        nextCats['$k'] = '$v';
      });
    }
    final nextTypes = <String, List<Map<String, dynamic>>>{};
    if (rawTypes is Map) {
      rawTypes.forEach((k, v) {
        if (v is List) {
          nextTypes['$k'] = v
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      });
    }
    if (!mounted) return;
    setState(() {
      _categories = nextCats.isEmpty
          ? {'other': 'Other'}
          : nextCats;
      _problemTypes = nextTypes;
      if (!_categories.containsKey(_category)) {
        _category = _categories.keys.first;
      }
      _syncProblemType();
    });
  }

  List<Map<String, dynamic>> _visibleMessages(dynamic msgs) {
    final mapped = (msgs is List ? msgs : const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    // Ticket model is not a real-time chat; hide help-bot messages.
    return mapped.where((m) => '${m['senderRole']}' != 'bot').toList();
  }

  Future<void> _loadThread() async {
    _thread = await _api!.openThread(cnNo: widget.cnNo, threadType: 'support');
    final threadId = _threadId;
    if (threadId != null) {
      _messages = _visibleMessages(await _api!.listMessages(threadId));
    }
    final cat = '${_thread?['inquiryCategory'] ?? ''}';
    if (cat.isNotEmpty && _categories.containsKey(cat)) {
      _category = cat;
      _syncProblemType();
    }
    final ptype = '${_thread?['problemType'] ?? ''}';
    if (ptype.isNotEmpty) {
      _problemType = ptype;
    }
  }

  void _syncProblemType() {
    final types = _problemTypes[_category] ?? const [];
    if (types.isEmpty) {
      _problemType = 'other';
      return;
    }
    final ids = types.map((e) => '${e['id']}').toList();
    if (!ids.contains(_problemType)) {
      _problemType = ids.first;
    }
  }

  Future<void> _poll() async {
    final threadId = _threadId;
    if (_api == null || threadId == null || !mounted) return;
    try {
      final thread = await _api!.openThread(
        cnNo: widget.cnNo,
        threadType: 'support',
      );
      final msgs = await _api!.listMessages(threadId);
      if (!mounted) return;
      setState(() {
        _thread = thread;
        _messages = _visibleMessages(msgs);
      });
    } catch (_) {}
  }

  Future<void> _submit() async {
    final issue = _issueController.text.trim();
    if (issue.isEmpty || _submitting || _api == null) return;
    setState(() => _submitting = true);
    try {
      final result = await _api!.submitTicket(
        cnNo: widget.cnNo,
        issue: issue,
        category: _category,
        problemType: _problemType,
        callbackName: _nameController.text.trim(),
        callbackPhone: _phoneController.text.trim(),
      );
      final ticket = result['ticket'];
      if (ticket is Map) {
        _thread = Map<String, dynamic>.from(ticket);
      }
      final msgs = result['messages'];
      if (msgs is List) {
        _messages = _visibleMessages(msgs);
      } else {
        await _loadThread();
      }
      _issueController.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Ticket submitted. Please wait for customer service to reply.',
            ),
          ),
        );
      }
      _scrollToBottom();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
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
    return Scaffold(
      appBar: AppBar(
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Customer service ticket'),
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
                        FilledButton(
                          onPressed: _bootstrap,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) => Column(
                    children: [
                      Expanded(
                        child: ListView(
                          controller: _scrollController,
                          padding: const EdgeInsets.all(16),
                          children: [
                            if (_escalated) _TicketHeader(thread: _thread!),
                            if (_messages.isEmpty && !_escalated)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 16),
                                child: Text(
                                  'This is not a live chat. Submit an inquiry and '
                                  'customer service will record a reply on the ticket. '
                                  'You can submit again after they reply.',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            if (_messages.isNotEmpty) ...[
                              Text(
                                'Recorded inquiries & replies',
                                style: theme.textTheme.titleSmall,
                              ),
                              const SizedBox(height: 8),
                              for (final m in _messages)
                                _TicketEntry(message: m, theme: theme),
                            ],
                          ],
                        ),
                      ),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: constraints.maxHeight * 0.6,
                        ),
                        child: _bottomPanel(theme),
                      ),
                    ],
                  ),
                ),
    );
  }

  Widget _bottomPanel(ThemeData theme) {
    if (_queue == 'closed') {
      return Material(
        elevation: 8,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'This ticket is processed. Submit a new ticket if you still need help.',
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ),
      );
    }
    if (_escalated && !_canSubmit) {
      return Material(
        elevation: 8,
        color: theme.colorScheme.surfaceContainerHigh,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.hourglass_top, color: theme.colorScheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Waiting for customer service to reply. '
                    'You can submit a follow-up after they record a reply.',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final types = _problemTypes[_category] ?? const [];
    return Material(
      elevation: 8,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _escalated ? 'Submit follow-up inquiry' : 'Submit inquiry',
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _categories.containsKey(_category)
                          ? _category
                          : _categories.keys.first,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Problem category',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final e in _categories.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() {
                          _category = v;
                          _syncProblemType();
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: types.any((t) => '${t['id']}' == _problemType)
                          ? _problemType
                          : (types.isNotEmpty ? '${types.first['id']}' : null),
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Problem type',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final t in types)
                          DropdownMenuItem(
                            value: '${t['id']}',
                            child: Text('${t['label']}'),
                          ),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() => _problemType = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _issueController,
                minLines: 3,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Issue description',
                  hintText: 'Describe the problem…',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _nameController,
                      decoration: const InputDecoration(
                        labelText: 'Call back person',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Call back number',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _submitting ? null : _submit,
                child: _submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(_escalated ? 'Submit follow-up' : 'Submit ticket'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TicketHeader extends StatelessWidget {
  const _TicketHeader({required this.thread});

  final Map<String, dynamic> thread;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final queue = '${thread['csQueue'] ?? ''}';
    final status = queue == 'closed' || '${thread['status']}' == 'closed'
        ? 'Processed'
        : queue == 'in_progress'
            ? 'Processing'
            : 'Pending';
    final turn = '${thread['ticketTurn'] ?? 'cs'}';
    final ticketNo = '${thread['ticketNo'] ?? thread['id'] ?? ''}';
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Ticket $ticketNo',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                Chip(
                  label: Text(status),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              turn == 'customer'
                  ? 'Awaiting your follow-up'
                  : 'Awaiting customer service reply',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _TicketEntry extends StatelessWidget {
  const _TicketEntry({required this.message, required this.theme});

  final Map<String, dynamic> message;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final role = '${message['senderRole'] ?? ''}';
    final kind = role == 'cs'
        ? 'CS reply'
        : role == 'customer'
            ? 'Customer inquiry'
            : 'System note';
    final border = role == 'cs'
        ? theme.colorScheme.primary
        : role == 'customer'
            ? theme.colorScheme.outline
            : theme.colorScheme.surfaceContainerHighest;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(kind, style: theme.textTheme.labelLarge),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '${message['senderName'] ?? ''} · ${message['createdAt'] ?? ''}',
                  textAlign: TextAlign.end,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text('${message['body'] ?? ''}'),
        ],
      ),
    );
  }
}
