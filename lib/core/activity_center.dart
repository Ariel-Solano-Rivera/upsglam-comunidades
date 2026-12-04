import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/app_models.dart';
import 'app_services.dart';

/// Notificaciones y conversaciones de la sesión, con aviso en tiempo real.
class ActivityCenter extends ChangeNotifier {
  List<GroupInvitation> invitations = const [];
  List<AppNotification> notifications = const [];
  List<Conversation> conversations = const [];
  String? error;
  bool loading = false;
  RealtimeChannel? _channel;

  int get unreadNotifications =>
      notifications.where((item) => !item.isRead).length;

  /// Lo que se avisa en la campana: una invitación pide siempre una respuesta.
  int get pendingNotifications => unreadNotifications + invitations.length;
  int get unreadMessages =>
      conversations.fold(0, (total, item) => total + item.unread);

  void start() {
    final services = AppServices.instance;
    final userId = services.currentUserId;
    if (!services.hasSession || userId == null || _channel != null) return;
    _channel = Supabase.instance.client
        .channel('upsglam-activity')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (_) => load(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'community_members',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (_) => load(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'community_messages',
          callback: (_) => load(),
        )
        .subscribe();
    load();
  }

  void stop() {
    final channel = _channel;
    _channel = null;
    if (channel != null) Supabase.instance.client.removeChannel(channel);
    invitations = const [];
    notifications = const [];
    conversations = const [];
    error = null;
    loading = false;
  }

  Future<void> load() async {
    final services = AppServices.instance;
    final userId = services.currentUserId;
    if (!services.hasSession) return;
    loading = true;
    try {
      final api = services.api;
      final values = await Future.wait([
        api.notifications(),
        api.conversations(),
        api.invitations(),
      ]);
      // La sesión pudo cambiar mientras respondía el servidor.
      if (userId != services.currentUserId) return;
      notifications = values[0].map(AppNotification.fromApi).toList();
      conversations = values[1].map(Conversation.fromApi).toList();
      invitations = values[2].map(GroupInvitation.fromApi).toList();
      error = null;
    } catch (failure) {
      error = failure.toString();
    }
    loading = false;
    notifyListeners();
  }

  /// Ejecuta el cambio y vuelve a consultar, haya funcionado o no.
  Future<void> _change(Future<void> Function() action) async {
    try {
      await action();
    } finally {
      await load();
    }
  }

  Future<void> acceptInvitation(String communityId) async {
    await _change(() => AppServices.instance.api.acceptInvitation(communityId));
    AppServices.instance.communitiesChanged();
  }

  Future<void> rejectInvitation(String communityId) =>
      _change(() => AppServices.instance.api.rejectInvitation(communityId));

  Future<void> markAllRead() =>
      _change(() => AppServices.instance.api.readNotifications());

  Future<void> markRead(String id) =>
      _change(() => AppServices.instance.api.readNotification(id));

  Future<void> clearAll() =>
      _change(() => AppServices.instance.api.clearNotifications());

  Future<void> remove(String id) {
    // Se quita de inmediato para que el gesto de deslizar no la reinserte.
    notifications = notifications.where((item) => item.id != id).toList();
    notifyListeners();
    return _change(() => AppServices.instance.api.deleteNotification(id));
  }

  Future<void> markConversationsRead() =>
      _change(() => AppServices.instance.api.readConversations());

  Future<void> markConversationRead(String communityId) =>
      _change(() => AppServices.instance.api.readConversation(communityId));

  Future<void> clearConversations() =>
      _change(() => AppServices.instance.api.clearConversations());

  Future<void> clearConversation(String communityId) =>
      _change(() => AppServices.instance.api.clearConversation(communityId));
}
