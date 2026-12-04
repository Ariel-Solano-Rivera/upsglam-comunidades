import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_services.dart';
import '../models/app_models.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Conversaciones de los grupos a los que pertenece la persona.
class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({super.key});

  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  final _activity = AppServices.instance.activity;

  @override
  void initState() {
    super.initState();
    _activity.load();
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _clear(Conversation? conversation) async {
    final confirmed = await confirmAction(
      context,
      title: conversation == null
          ? 'Vaciar conversaciones'
          : 'Vaciar ${conversation.name}',
      message:
          'Los mensajes dejarán de verse en tu cuenta. El resto del grupo los conserva.',
      action: 'Vaciar',
    );
    if (!confirmed) return;
    await _run(
      () => conversation == null
          ? _activity.clearConversations()
          : _activity.clearConversation(conversation.communityId),
    );
  }

  Future<void> _open(Conversation conversation) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatScreen(
          communityId: conversation.communityId,
          name: conversation.name,
        ),
      ),
    );
    await _activity.load();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _activity,
      builder: (context, _) {
        final items = _activity.conversations;
        return Scaffold(
          backgroundColor: Colors.white,
          appBar: AppBar(
            title: const Text('Conversaciones'),
            actions: [
              IconButton(
                tooltip: 'Marcar todas como leídas',
                onPressed: _activity.unreadMessages == 0
                    ? null
                    : () => _run(_activity.markConversationsRead),
                icon: const Icon(Icons.done_all_rounded),
              ),
              IconButton(
                tooltip: 'Vaciar todas',
                onPressed: items.every((item) => item.lastBody == null)
                    ? null
                    : () => _clear(null),
                icon: const Icon(Icons.delete_sweep_outlined),
              ),
              const SizedBox(width: 6),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: _activity.load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (_activity.loading && items.isEmpty)
                  const LinearProgressIndicator(minHeight: 2),
                if (_activity.error != null)
                  EmptyState(
                    icon: Icons.cloud_off_rounded,
                    title: 'No se pudieron cargar',
                    message: _activity.error!,
                  )
                else if (items.isEmpty)
                  const EmptyState(
                    icon: Icons.forum_outlined,
                    title: 'Sin conversaciones',
                    message: 'Únete a un grupo para conversar con su gente.',
                  ),
                for (final item in items) _buildItem(item),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildItem(Conversation item) {
    final unread = item.unread > 0;
    return ListTile(
      contentPadding: const EdgeInsets.fromLTRB(18, 4, 6, 4),
      onTap: () => _open(item),
      leading: Badge(
        isLabelVisible: unread,
        label: Text('${item.unread}'),
        child: Avatar(url: item.avatarUrl, size: 48),
      ),
      title: Text(
        item.name,
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Text(
        item.lastBody == null
            ? 'Sin mensajes'
            : '${item.lastAuthor}: ${item.lastBody}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: unread ? FontWeight.w800 : FontWeight.w400,
        ),
      ),
      trailing: PopupMenuButton<String>(
        tooltip: 'Opciones',
        onSelected: (action) => action == 'read'
            ? _run(() => _activity.markConversationRead(item.communityId))
            : _clear(item),
        itemBuilder: (_) => [
          PopupMenuItem(
            value: 'read',
            enabled: unread,
            child: const Text('Marcar como leída'),
          ),
          PopupMenuItem(
            value: 'clear',
            enabled: item.lastBody != null,
            child: const Text('Vaciar conversación'),
          ),
        ],
      ),
    );
  }
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.communityId, required this.name});

  final String communityId;
  final String name;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _controller = TextEditingController();

  /// Del más reciente al más antiguo, igual que los entrega la API.
  List<ChatMessage> _messages = const [];
  bool _loading = true;
  bool _sending = false;
  String? _error;
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _load();
    if (AppServices.instance.hasSession) {
      _channel = Supabase.instance.client
          .channel('chat-${widget.communityId}')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'community_messages',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'community_id',
              value: widget.communityId,
            ),
            callback: (_) => _load(),
          )
          .subscribe();
    }
  }

  @override
  void dispose() {
    final channel = _channel;
    if (channel != null) Supabase.instance.client.removeChannel(channel);
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final api = AppServices.instance.api;
    try {
      final rows = await api.messages(widget.communityId);
      if (!mounted) return;
      setState(() {
        _messages = rows.map(ChatMessage.fromApi).toList();
        _loading = false;
        _error = null;
      });
      await api.readConversation(widget.communityId);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _send() async {
    final body = _controller.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await AppServices.instance.api.sendMessage(widget.communityId, body);
      _controller.clear();
      await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.name)),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: _buildMessages()),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      maxLength: 1000,
                      minLines: 1,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        hintText: 'Escribe un mensaje…',
                        counterText: '',
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Enviar',
                    onPressed: _sending ? null : _send,
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessages() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_messages.isEmpty) {
      return SingleChildScrollView(
        child: EmptyState(
          icon: _error == null
              ? Icons.chat_bubble_outline_rounded
              : Icons.cloud_off_rounded,
          title: _error == null ? 'Sin mensajes' : 'No se pudo cargar',
          message: _error ?? 'Escribe el primero.',
        ),
      );
    }
    final me = AppServices.instance.currentUserId;
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      itemCount: _messages.length,
      itemBuilder: (context, index) {
        final message = _messages[index];
        final mine = message.authorId == me;
        return Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.78,
            ),
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: mine ? AppColors.navy : Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!mine)
                  Text(
                    message.authorName,
                    style: const TextStyle(
                      color: AppColors.gold,
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                    ),
                  ),
                Text(
                  message.body,
                  style: TextStyle(color: mine ? Colors.white : AppColors.ink),
                ),
                const SizedBox(height: 3),
                Text(
                  message.timeAgo,
                  style: TextStyle(
                    color: mine ? Colors.white70 : AppColors.muted,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
