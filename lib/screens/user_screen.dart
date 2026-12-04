import 'package:flutter/material.dart';

import '../core/app_services.dart';
import '../models/app_models.dart';
import '../widgets/common.dart';
import '../widgets/people.dart';
import 'post_screen.dart';

void openUser(BuildContext context, String userId) {
  if (userId.isEmpty) return;
  Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => UserScreen(userId: userId)));
}

/// Perfil público de otra persona y las publicaciones suyas que se pueden ver.
class UserScreen extends StatefulWidget {
  const UserScreen({super.key, required this.userId});

  final String userId;

  @override
  State<UserScreen> createState() => _UserScreenState();
}

class _UserScreenState extends State<UserScreen> {
  Person? _person;
  List<CommunityPost> _posts = const [];
  List<Community> _communities = const [];
  UserStats? _stats;
  bool _changing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final api = AppServices.instance.api;
      final values = await Future.wait<Object>([
        api.user(widget.userId),
        api.userPosts(widget.userId),
        api.communities(),
      ]);
      if (!mounted) return;
      setState(() {
        _person = Person.fromApi(values[0] as Map<String, dynamic>);
        _posts = (values[1] as List<Map<String, dynamic>>)
            .map(CommunityPost.fromApi)
            .toList();
        _communities = (values[2] as List<Map<String, dynamic>>)
            .map(Community.fromApi)
            .toList();
        _error = null;
      });
      await _loadStats();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _loadStats() async {
    try {
      final stats = UserStats.fromApi(
        await AppServices.instance.api.userStats(widget.userId),
      );
      if (mounted) setState(() => _stats = stats);
    } catch (error) {
      _show(error.toString());
    }
  }

  Future<void> _toggleFollow(UserStats stats) async {
    if (_changing) return;
    setState(() => _changing = true);
    try {
      final api = AppServices.instance.api;
      await (stats.isFollowing
          ? api.unfollow(widget.userId)
          : api.follow(widget.userId));
      AppServices.instance.communitiesChanged(); // Refresca «siguiendo».
      await _loadStats();
    } catch (error) {
      _show(error.toString());
    } finally {
      if (mounted) setState(() => _changing = false);
    }
  }

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final person = _person;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(person == null ? 'Perfil' : '@${person.username}'),
      ),
      body: person == null
          ? (_error == null
                ? const Center(child: CircularProgressIndicator())
                : EmptyState(
                    icon: Icons.cloud_off_rounded,
                    title: 'No se pudo abrir el perfil',
                    message: _error!,
                  ))
          : RefreshIndicator(
              onRefresh: _load,
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(child: _buildHeader(context, person)),
                  if (_posts.isEmpty)
                    const SliverToBoxAdapter(
                      child: EmptyState(
                        icon: Icons.photo_library_outlined,
                        title: 'Sin publicaciones',
                        message: 'Aún no hay publicaciones que puedas ver.',
                      ),
                    )
                  else
                    SliverToBoxAdapter(
                      child: PostGrid(
                        posts: _posts,
                        communities: _communities,
                        onChanged: _load,
                        shrinkWrap: true,
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  Widget _buildHeader(BuildContext context, Person person) {
    final stats = _stats;
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          PersonAvatar(
            name: person.displayName,
            url: person.avatarUrl,
            size: 88,
          ),
          const SizedBox(height: 12),
          Text(
            person.displayName,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          if (person.bio.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(person.bio, textAlign: TextAlign.center),
          ],
          const SizedBox(height: 6),
          Text(
            stats == null
                ? '${_posts.length} publicaciones'
                : '${_posts.length} publicaciones · ${stats.followers} seguidores · ${stats.following} siguiendo',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (stats != null &&
              widget.userId != AppServices.instance.currentUserId) ...[
            const SizedBox(height: 14),
            stats.isFollowing
                ? OutlinedButton(
                    onPressed: _changing ? null : () => _toggleFollow(stats),
                    child: const Text('Dejar de seguir'),
                  )
                : FilledButton(
                    onPressed: _changing ? null : () => _toggleFollow(stats),
                    child: const Text('Seguir'),
                  ),
          ],
        ],
      ),
    );
  }
}
