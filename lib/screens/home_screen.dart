import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_services.dart';
import '../models/app_models.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/people.dart';
import 'conversations_screen.dart';
import 'notifications_screen.dart';
import 'user_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onOpenCommunity,
    required this.onOpenDiscover,
  });

  final ValueChanged<Community> onOpenCommunity;
  final VoidCallback onOpenDiscover;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Community> _communities = const [];
  List<CommunityPost> _posts = const [];
  bool _loading = false;
  String? _error;
  final List<RealtimeChannel> _channels = [];
  Timer? _realtimeReload;

  @override
  void initState() {
    super.initState();
    AppServices.instance.feedRevision.addListener(_reloadAfterPublishing);
    AppServices.instance.communitiesRevision.addListener(
      _reloadAfterPublishing,
    );
    _load();
    if (AppServices.instance.hasSession) {
      // Un like, un comentario o una foto nueva de otra persona actualiza el feed
      // sin deslizar. RLS limita los eventos a lo que la persona puede ver.
      _listen('upsglam-feed', const ['likes', 'comments']);
      // Canal aparte: si falta la migración 202612030001, `posts` no está en
      // Realtime y Supabase rechaza el canal entero; así no arrastra a los likes.
      _listen('upsglam-feed-posts', const ['posts']);
    }
  }

  void _listen(String name, List<String> tables) {
    final channel = Supabase.instance.client.channel(name);
    for (final table in tables) {
      channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        callback: (_) => _scheduleRealtimeReload(),
      );
    }
    _channels.add(channel.subscribe());
  }

  void _reloadAfterPublishing() => _load(silent: true);

  /// Agrupa una ráfaga de eventos en una sola consulta.
  void _scheduleRealtimeReload() {
    _realtimeReload?.cancel();
    _realtimeReload = Timer(
      const Duration(milliseconds: 300),
      () => _load(silent: true),
    );
  }

  @override
  void dispose() {
    _realtimeReload?.cancel();
    AppServices.instance.feedRevision.removeListener(_reloadAfterPublishing);
    AppServices.instance.communitiesRevision.removeListener(
      _reloadAfterPublishing,
    );
    for (final channel in _channels) {
      Supabase.instance.client.removeChannel(channel);
    }
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!mounted) return;
    if (!silent) setState(() => _loading = true);
    try {
      final responses = await Future.wait([
        AppServices.instance.api.communities(),
        AppServices.instance.api.feed(),
      ]);
      if (!mounted) return;
      setState(() {
        _communities = responses[0].map(Community.fromApi).toList();
        _posts = responses[1].map(CommunityPost.fromApi).toList();
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        bottom: false,
        child: ColoredBox(
          color: AppColors.canvas,
          child: RefreshIndicator(
            onRefresh: _load,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(child: _buildTopBar(context)),
                const SliverToBoxAdapter(child: SizedBox(height: 8)),
                if (_loading)
                  const SliverToBoxAdapter(
                    child: LinearProgressIndicator(minHeight: 2),
                  ),
                if (_error != null)
                  SliverToBoxAdapter(
                    child: EmptyState(
                      icon: Icons.cloud_off_rounded,
                      title: 'No se pudo cargar el feed',
                      message: _error!,
                    ),
                  )
                else if (_posts.isEmpty)
                  SliverToBoxAdapter(
                    child: Column(
                      children: [
                        EmptyState(
                          icon: Icons.photo_library_outlined,
                          title: 'Aún no hay publicaciones',
                          message: _hasGroups
                              ? 'Aquí verás lo que se publique en tus grupos.'
                              : 'Únete a un grupo para ver sus publicaciones.',
                        ),
                        if (!_hasGroups)
                          TextButton(
                            onPressed: widget.onOpenDiscover,
                            child: const Text('Ir a Explorar'),
                          ),
                      ],
                    ),
                  )
                else
                  SliverList.separated(
                    itemCount: _posts.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final post = _posts[index];
                      final matchingCommunities = _communities
                          .where((item) => item.id == post.communityId)
                          .toList();
                      if (matchingCommunities.isEmpty) {
                        return const SizedBox.shrink();
                      }
                      final community = matchingCommunities.first;
                      return PostCard(
                        key: ValueKey(post.id),
                        post: post,
                        community: community,
                        onOpenCommunity: widget.onOpenCommunity,
                        onChanged: () => _load(silent: true),
                      );
                    },
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 96)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// «UPSGlam» a la izquierda y accesos a notificaciones y conversaciones a la
  /// derecha, como el feed de Instagram; sin saludo ni fecha.
  Widget _buildTopBar(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(18, 4, 10, 4),
      child: Row(
        children: [
          const Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wordmark(size: 26),
            ),
          ),
          ListenableBuilder(
            listenable: AppServices.instance.activity,
            builder: (context, _) {
              final activity = AppServices.instance.activity;
              return Row(
                children: [
                  _ActivityButton(
                    tooltip: 'Notificaciones',
                    icon: Icons.notifications_none_rounded,
                    count: activity.pendingNotifications,
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => NotificationsScreen(
                          onOpenCommunity: widget.onOpenCommunity,
                        ),
                      ),
                    ),
                  ),
                  _ActivityButton(
                    tooltip: 'Conversaciones',
                    icon: Icons.chat_bubble_outline_rounded,
                    count: activity.unreadMessages,
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ConversationsScreen(),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  bool get _hasGroups => _communities.any((item) => item.isJoined);
}

class _ActivityButton extends StatelessWidget {
  const _ActivityButton({
    required this.tooltip,
    required this.icon,
    required this.count,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: Badge(
      isLabelVisible: count > 0,
      label: Text(count > 99 ? '99+' : '$count'),
      child: Icon(icon, size: 27),
    ),
  );
}

class PostCard extends StatefulWidget {
  const PostCard({
    super.key,
    required this.post,
    required this.community,
    required this.onOpenCommunity,
    required this.onChanged,
  });

  final CommunityPost post;
  final Community community;
  final ValueChanged<Community> onOpenCommunity;
  final VoidCallback onChanged;

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  bool _liked = false;
  late int _likes;

  @override
  void initState() {
    super.initState();
    _likes = widget.post.likes;
    _liked = widget.post.isLiked;
  }

  @override
  void didUpdateWidget(covariant PostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post.likes != widget.post.likes ||
        oldWidget.post.isLiked != widget.post.isLiked) {
      _likes = widget.post.likes;
      _liked = widget.post.isLiked;
    }
  }

  Future<void> _toggleLike() async {
    final next = !_liked;
    setState(() {
      _liked = next;
      _likes += _liked ? 1 : -1;
    });
    try {
      if (next) {
        await AppServices.instance.api.like(widget.post.id);
      } else {
        await AppServices.instance.api.unlike(widget.post.id);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _liked = !next;
        _likes += next ? -1 : 1;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    final community = widget.community;
    return Container(
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(15, 14, 8, 12),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () => widget.onOpenCommunity(community),
                  child: Avatar(
                    url: community.avatarUrl,
                    size: 46,
                    ring: true,
                    ringColors: AppColors.ringColors,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: GestureDetector(
                    onTap: () => widget.onOpenCommunity(community),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                community.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            if (community.isVerified) ...[
                              const SizedBox(width: 4),
                              const VerifiedBadge(size: 14),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        GestureDetector(
                          onTap: () => openUser(context, post.authorId),
                          child: Text(
                            '${post.author}${post.location == null ? '' : ' · ${post.location}'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(
                              context,
                            ).textTheme.bodySmall?.copyWith(fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_ownsPost || community.canManage)
                  IconButton(
                    tooltip: 'Opciones',
                    onPressed: () => _showPostOptions(context),
                    icon: const Icon(Icons.more_horiz_rounded),
                  ),
              ],
            ),
          ),
          GestureDetector(
            onDoubleTap: _toggleLike,
            child: AspectRatio(
              aspectRatio: 1,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RemoteImage(url: post.imageUrl),
                  Positioned(
                    left: 14,
                    bottom: 14,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xA6000000),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.auto_awesome_rounded,
                            color: Colors.white,
                            size: 15,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            post.filter,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(9, 6, 9, 0),
            child: Row(
              children: [
                IconButton(
                  onPressed: _toggleLike,
                  icon: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: Icon(
                      _liked
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      key: ValueKey(_liked),
                      color: _liked ? AppColors.gold : AppColors.ink,
                      size: 27,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => showCommentsSheet(context, post),
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 25),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(15, 0, 15, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$_likes Me gusta',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 7),
                Text.rich(
                  TextSpan(
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(fontSize: 13),
                    children: [
                      TextSpan(
                        text:
                            '${widget.community.handle.replaceFirst('@', '')}  ',
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                      TextSpan(text: post.caption),
                    ],
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: () => showCommentsSheet(context, post),
                  child: Text(
                    post.comments == 0
                        ? 'Sé la primera persona en comentar'
                        : 'Ver los ${post.comments} comentarios',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  post.timeAgo,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(fontSize: 10),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  bool get _ownsPost =>
      widget.post.authorId.isNotEmpty &&
      widget.post.authorId == AppServices.instance.currentUserId;

  /// Solo se abre para quien publicó o administra el grupo.
  void _showPostOptions(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_ownsPost)
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Editar descripción'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _editCaption();
                },
              ),
            ListTile(
              leading: Icon(
                Icons.delete_outline_rounded,
                color: Theme.of(sheetContext).colorScheme.error,
              ),
              title: Text(
                'Eliminar publicación',
                style: TextStyle(
                  color: Theme.of(sheetContext).colorScheme.error,
                ),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                _deletePost();
              },
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  Future<void> _editCaption() async {
    final controller = TextEditingController(text: widget.post.caption);
    final caption = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Editar publicación'),
        content: TextField(
          controller: controller,
          maxLength: 1000,
          maxLines: 4,
          decoration: const InputDecoration(labelText: 'Descripción'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (caption == null) return;
    try {
      await AppServices.instance.api.updatePost(widget.post.id, caption.trim());
      widget.onChanged();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _deletePost() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar publicación'),
        content: const Text(
          'La publicación desaparecerá del feed. El historial de procesamiento se conservará.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await AppServices.instance.api.deletePost(widget.post.id);
      widget.onChanged();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }
}

void showCommentsSheet(BuildContext context, CommunityPost post) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _RealCommentsSheet(postId: post.id),
  );
}

class _RealCommentsSheet extends StatefulWidget {
  const _RealCommentsSheet({required this.postId});
  final String postId;

  @override
  State<_RealCommentsSheet> createState() => _RealCommentsSheetState();
}

class _RealCommentsSheetState extends State<_RealCommentsSheet> {
  final _controller = TextEditingController();
  List<Map<String, dynamic>> _comments = [];
  bool _loading = true;
  bool _sending = false;
  String? _error;
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _load();
    _channel = Supabase.instance.client
        .channel('comments-${widget.postId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'comments',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'post_id',
            value: widget.postId,
          ),
          callback: (_) => _load(),
        )
        .subscribe();
  }

  @override
  void dispose() {
    if (_channel != null) {
      Supabase.instance.client.removeChannel(_channel!);
    }
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final values = await AppServices.instance.api.comments(widget.postId);
      if (!mounted) return;
      setState(() {
        _comments = values;
        _loading = false;
        _error = null;
      });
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
      await AppServices.instance.api.comment(widget.postId, body);
      _controller.clear();
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.72,
          child: Column(
            children: [
              Text(
                'Comentarios',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const Divider(),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                    ? EmptyState(
                        icon: Icons.error_outline,
                        title: 'No se pudieron cargar',
                        message: _error!,
                      )
                    : _comments.isEmpty
                    ? const EmptyState(
                        icon: Icons.chat_bubble_outline,
                        title: 'Sin comentarios',
                        message: 'Sé la primera persona en comentar.',
                      )
                    : ListView(
                        children: _comments.map((comment) {
                          final profile = (comment['profiles'] as Map?)
                              ?.cast<String, dynamic>();
                          return _Comment(
                            author:
                                profile?['display_name'] as String? ??
                                'Usuario',
                            avatarUrl: profile?['avatar_url'] as String? ?? '',
                            text: comment['body'] as String? ?? '',
                            time: relativeTime(
                              DateTime.tryParse(
                                comment['created_at']?.toString() ?? '',
                              ),
                            ),
                          );
                        }).toList(),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        maxLength: 1000,
                        decoration: const InputDecoration(
                          hintText: 'Escribe un comentario…',
                          counterText: '',
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('send-comment-button'),
                      onPressed: _sending ? null : _send,
                      icon: const Icon(Icons.send_rounded),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Comment extends StatelessWidget {
  const _Comment({
    required this.author,
    required this.avatarUrl,
    required this.text,
    required this.time,
  });

  final String author;
  final String avatarUrl;
  final String text;
  final String time;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 14, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PersonAvatar(name: author, url: avatarUrl, size: 38),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$author  ',
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                      TextSpan(text: text),
                    ],
                  ),
                  style: const TextStyle(fontSize: 13, height: 1.4),
                ),
                const SizedBox(height: 5),
                Text(
                  time,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
