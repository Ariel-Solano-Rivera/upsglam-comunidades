import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_services.dart';
import '../models/app_models.dart';
import '../widgets/common.dart';
import 'group_detail_screen.dart';
import 'home_screen.dart';

/// Una sola publicación, abierta desde una cuadrícula. Sus likes y comentarios se
/// actualizan en tiempo real.
class PostScreen extends StatefulWidget {
  const PostScreen({super.key, required this.post, required this.community});

  final CommunityPost post;
  final Community community;

  @override
  State<PostScreen> createState() => _PostScreenState();
}

class _PostScreenState extends State<PostScreen> {
  late CommunityPost _post = widget.post;
  RealtimeChannel? _channel;
  Timer? _reload;

  @override
  void initState() {
    super.initState();
    if (!AppServices.instance.hasSession) return;
    // Supabase no filtra los borrados por columna: se escucha todo y se descarta
    // lo que es de otra publicación.
    final channel = Supabase.instance.client.channel('post-${_post.id}');
    for (final table in const ['likes', 'comments']) {
      channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        callback: (payload) {
          if (_concernsThisPost(payload)) _scheduleRefresh();
        },
      );
    }
    _channel = channel.subscribe();
  }

  /// Un like borrado trae su `post_id` (es parte de la PK); un comentario borrado
  /// solo trae su `id`, así que en ese caso se vuelve a consultar por si acaso.
  bool _concernsThisPost(PostgresChangePayload payload) {
    final postId = payload.newRecord['post_id'] ?? payload.oldRecord['post_id'];
    return postId == null || postId == _post.id;
  }

  void _scheduleRefresh() {
    _reload?.cancel();
    _reload = Timer(const Duration(milliseconds: 300), _refresh);
  }

  Future<void> _refresh() async {
    try {
      final rows = await AppServices.instance.api.communityPosts(
        _post.communityId,
      );
      final match = rows
          .map(CommunityPost.fromApi)
          .where((item) => item.id == _post.id);
      if (!mounted || match.isEmpty) return;
      setState(() => _post = match.first);
    } catch (_) {
      // Se conserva lo que ya se ve; el siguiente evento vuelve a intentarlo.
    }
  }

  @override
  void dispose() {
    _reload?.cancel();
    if (_channel != null) Supabase.instance.client.removeChannel(_channel!);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: const Text('Publicación')),
      body: ListView(
        children: [
          PostCard(
            post: _post,
            community: widget.community,
            onOpenCommunity: (value) => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => GroupDetailScreen(community: value),
              ),
            ),
            // Se editó o eliminó: la cuadrícula vuelve a consultar.
            onChanged: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}

class PostGrid extends StatelessWidget {
  const PostGrid({
    super.key,
    required this.posts,
    required this.communities,
    required this.onChanged,
    this.shrinkWrap = false,
  });

  final List<CommunityPost> posts;
  final List<Community> communities;
  final Future<void> Function() onChanged;

  /// Para incrustarla en otra lista que ya se desplaza.
  final bool shrinkWrap;

  Future<void> _open(BuildContext context, CommunityPost post) async {
    final matches = communities.where((item) => item.id == post.communityId);
    if (matches.isEmpty) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PostScreen(post: post, community: matches.first),
      ),
    );
    await onChanged();
  }

  @override
  Widget build(BuildContext context) => GridView.builder(
    shrinkWrap: shrinkWrap,
    physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
    padding: const EdgeInsets.fromLTRB(3, 3, 3, 100),
    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: 3,
      mainAxisSpacing: 3,
      crossAxisSpacing: 3,
    ),
    itemCount: posts.length,
    itemBuilder: (context, index) => GestureDetector(
      onTap: () => _open(context, posts[index]),
      child: RemoteImage(url: posts[index].imageUrl),
    ),
  );
}
