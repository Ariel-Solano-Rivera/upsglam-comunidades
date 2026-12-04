import 'package:flutter/material.dart';

import '../core/app_services.dart';
import '../models/app_models.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/people.dart';
import 'user_screen.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, required this.onOpenCommunity});

  final ValueChanged<Community> onOpenCommunity;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _activity = AppServices.instance.activity;
  final _answering = <String>{};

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

  Future<void> _answer(
    GroupInvitation invitation, {
    required bool accept,
  }) async {
    final id = invitation.communityId;
    if (!_answering.add(id)) return;
    setState(() {});
    await _run(
      () => accept
          ? _activity.acceptInvitation(id)
          : _activity.rejectInvitation(id),
    );
    _answering.remove(id);
    if (mounted) setState(() {});
  }

  Future<void> _clearAll() async {
    final confirmed = await confirmAction(
      context,
      title: 'Eliminar notificaciones',
      message: 'Se borrarán todas. No se puede deshacer.',
      action: 'Eliminar',
    );
    if (confirmed) await _run(_activity.clearAll);
  }

  Future<void> _open(AppNotification item) async {
    if (!item.isRead) await _run(() => _activity.markRead(item.id));
    if (!mounted) return;
    final communityId = item.communityId;
    if (item.kind == 'follow' || communityId == null) {
      openUser(context, item.actorId);
      return;
    }
    await _run(() async {
      final row = await AppServices.instance.api.community(communityId);
      if (mounted) widget.onOpenCommunity(Community.fromApi(row));
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _activity,
      builder: (context, _) {
        final items = _activity.notifications;
        final invitations = _activity.invitations;
        return Scaffold(
          backgroundColor: Colors.white,
          appBar: AppBar(
            title: const Text('Notificaciones'),
            actions: [
              IconButton(
                tooltip: 'Marcar todas como vistas',
                onPressed: _activity.unreadNotifications == 0
                    ? null
                    : () => _run(_activity.markAllRead),
                icon: const Icon(Icons.done_all_rounded),
              ),
              IconButton(
                tooltip: 'Eliminar todas',
                onPressed: items.isEmpty ? null : _clearAll,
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
                else if (items.isEmpty && invitations.isEmpty)
                  const EmptyState(
                    icon: Icons.notifications_none_rounded,
                    title: 'Sin notificaciones',
                    message: 'Aquí verás likes, comentarios y seguidores.',
                  ),
                for (final invitation in invitations)
                  _buildInvitation(context, invitation),
                for (final item in items) _buildItem(context, item),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildInvitation(BuildContext context, GroupInvitation invitation) {
    final answering = _answering.contains(invitation.communityId);
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.goldSoft,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Avatar(url: invitation.avatarUrl, size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${invitation.inviterName} te invitó a ${invitation.communityName}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      invitation.timeAgo,
                      style: Theme.of(context).textTheme.bodySmall,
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
                child: OutlinedButton(
                  onPressed: answering
                      ? null
                      : () => _answer(invitation, accept: false),
                  child: const Text('Rechazar'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: answering
                      ? null
                      : () => _answer(invitation, accept: true),
                  child: const Text('Aceptar'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildItem(BuildContext context, AppNotification item) {
    return Dismissible(
      key: ValueKey(item.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: Theme.of(context).colorScheme.error,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
      ),
      onDismissed: (_) => _run(() => _activity.remove(item.id)),
      child: ListTile(
        tileColor: item.isRead ? Colors.white : AppColors.goldSoft,
        contentPadding: const EdgeInsets.fromLTRB(18, 4, 6, 4),
        leading: PersonAvatar(name: item.actorName, url: item.actorAvatarUrl),
        title: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: item.actorName,
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
              TextSpan(text: ' ${item.text}'),
            ],
          ),
          style: const TextStyle(fontSize: 14),
        ),
        subtitle: Text(item.timeAgo),
        onTap: () => _open(item),
        trailing: PopupMenuButton<String>(
          tooltip: 'Opciones',
          onSelected: (action) => _run(
            () => action == 'read'
                ? _activity.markRead(item.id)
                : _activity.remove(item.id),
          ),
          itemBuilder: (_) => [
            if (!item.isRead)
              const PopupMenuItem(
                value: 'read',
                child: Text('Marcar como vista'),
              ),
            const PopupMenuItem(value: 'delete', child: Text('Eliminar')),
          ],
        ),
      ),
    );
  }
}
