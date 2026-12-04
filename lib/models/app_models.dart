import 'package:flutter/material.dart';

import '../core/photo_filters.dart';

/// Categorías ofrecidas al crear un grupo y al explorar.
const communityCategories = [
  'Tecnología',
  'Deportes',
  'Salud',
  'Arte',
  'Gaming',
  'Impacto',
  'General',
];

class Person {
  const Person({
    required this.id,
    required this.username,
    required this.displayName,
    this.bio = '',
    this.avatarUrl = '',
    this.role = 'member',
    this.isPending = false,
  });

  final String id;
  final String username;
  final String displayName;
  final String bio;
  final String avatarUrl;

  /// Rol dentro de un grupo; solo tiene sentido en una lista de miembros.
  final String role;

  /// Invitación sin responder.
  final bool isPending;

  factory Person.fromApi(Map<String, dynamic> json) => Person(
    id: (json['user_id'] ?? json['id']) as String,
    username: json['username'] as String? ?? '',
    displayName: json['display_name'] as String? ?? 'Usuario UPSGlam',
    bio: json['bio'] as String? ?? '',
    avatarUrl: json['avatar_url'] as String? ?? '',
    role: json['role'] as String? ?? 'member',
    isPending: json['status'] == 'pending',
  );
}

class Community {
  const Community({
    required this.id,
    required this.name,
    required this.handle,
    required this.description,
    required this.category,
    required this.coverUrl,
    required this.avatarUrl,
    required this.members,
    required this.posts,
    required this.accent,
    this.isVerified = false,
    this.isJoined = false,
    this.isPrivate = false,
    this.myRole,
  });

  final String id;
  final String name;
  final String handle;
  final String description;
  final String category;
  final String coverUrl;
  final String avatarUrl;
  final int members;
  final int posts;
  final Color accent;
  final bool isVerified;
  final bool isJoined;
  final bool isPrivate;

  /// `owner`, `admin`, `member` o `null` si no pertenece al grupo.
  final String? myRole;

  bool get isOwner => myRole == 'owner';
  bool get canManage => isOwner || myRole == 'admin';

  factory Community.fromApi(Map<String, dynamic> json) {
    final slug = json['slug'] as String? ?? '';
    return Community(
      id: json['id'] as String,
      name: json['name'] as String? ?? 'Comunidad',
      handle: '@$slug',
      description: json['description'] as String? ?? '',
      category: json['category'] as String? ?? 'Comunidad',
      coverUrl: json['cover_url'] as String? ?? '',
      avatarUrl: json['avatar_url'] as String? ?? '',
      members: (json['members_count'] as num?)?.toInt() ?? 0,
      posts: (json['posts_count'] as num?)?.toInt() ?? 0,
      accent: _accentFor(slug),
      isJoined: json['is_joined'] as bool? ?? false,
      isPrivate: json['visibility'] == 'private',
      myRole: json['my_role'] as String?,
    );
  }

  static Color _accentFor(String value) {
    const palette = [
      Color(0xFF1D4A8C),
      Color(0xFF0B2A5B),
      Color(0xFF2F66B0),
      Color(0xFFB98512),
      Color(0xFFE0A81C),
    ];
    return palette[value.hashCode.abs() % palette.length];
  }
}

class CommunityPost {
  const CommunityPost({
    required this.id,
    required this.communityId,
    this.authorId = '',
    required this.author,
    required this.authorAvatar,
    required this.imageUrl,
    required this.caption,
    required this.timeAgo,
    required this.likes,
    required this.comments,
    required this.filter,
    this.isLiked = false,
    this.location,
  });

  final String id;
  final String communityId;
  final String authorId;
  final String author;
  final String authorAvatar;
  final String imageUrl;
  final String caption;
  final String timeAgo;
  final int likes;
  final int comments;
  final String filter;
  final bool isLiked;
  final String? location;

  factory CommunityPost.fromApi(Map<String, dynamic> json) {
    final published = DateTime.tryParse(json['published_at'] as String? ?? '');
    return CommunityPost(
      id: json['id'] as String,
      communityId: json['community_id'] as String,
      authorId: json['author_id'] as String? ?? '',
      author: json['author_display_name'] as String? ?? 'Usuario UPSGlam',
      authorAvatar: json['author_avatar_url'] as String? ?? '',
      imageUrl: json['image_url'] as String? ?? '',
      caption: json['caption'] as String? ?? '',
      timeAgo: relativeTime(published),
      likes: (json['likes_count'] as num?)?.toInt() ?? 0,
      comments: (json['comments_count'] as num?)?.toInt() ?? 0,
      filter: photoFilterName(json['filter_code'] as String? ?? 'GPU'),
      isLiked: json['is_liked'] as bool? ?? false,
    );
  }
}

String relativeTime(DateTime? value) {
  if (value == null) return '';
  final difference = DateTime.now().toUtc().difference(value.toUtc());
  if (difference.inMinutes < 1) return 'Ahora';
  if (difference.inHours < 1) return 'Hace ${difference.inMinutes} min';
  if (difference.inDays < 1) return 'Hace ${difference.inHours} h';
  if (difference.inDays == 1) return 'Ayer';
  return 'Hace ${difference.inDays} días';
}

DateTime? _date(Object? value) => DateTime.tryParse(value?.toString() ?? '');

class UserStats {
  const UserStats({
    this.followers = 0,
    this.following = 0,
    this.isFollowing = false,
  });

  final int followers;
  final int following;
  final bool isFollowing;

  factory UserStats.fromApi(Map<String, dynamic> json) => UserStats(
    followers: (json['followers_count'] as num?)?.toInt() ?? 0,
    following: (json['following_count'] as num?)?.toInt() ?? 0,
    isFollowing: json['is_following'] as bool? ?? false,
  );
}

class GroupInvitation {
  const GroupInvitation({
    required this.communityId,
    required this.communityName,
    required this.inviterName,
    required this.avatarUrl,
    required this.timeAgo,
  });

  final String communityId;
  final String communityName;
  final String inviterName;
  final String avatarUrl;
  final String timeAgo;

  factory GroupInvitation.fromApi(Map<String, dynamic> json) => GroupInvitation(
    communityId: json['community_id'] as String,
    communityName: json['community_name'] as String? ?? 'Grupo',
    inviterName: json['inviter_name'] as String? ?? 'Alguien',
    avatarUrl: json['avatar_url'] as String? ?? '',
    timeAgo: relativeTime(_date(json['created_at'])),
  );
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.actorId,
    required this.actorName,
    required this.actorAvatarUrl,
    required this.isRead,
    required this.timeAgo,
    this.communityId,
    this.communityName,
  });

  final String id;
  final String kind;
  final String actorId;
  final String actorName;
  final String actorAvatarUrl;
  final bool isRead;
  final String timeAgo;
  final String? communityId;
  final String? communityName;

  factory AppNotification.fromApi(Map<String, dynamic> json) => AppNotification(
    id: json['id'] as String,
    kind: json['kind'] as String? ?? '',
    actorId: json['actor_id'] as String? ?? '',
    actorName: json['actor_name'] as String? ?? 'Alguien',
    actorAvatarUrl: json['actor_avatar_url'] as String? ?? '',
    isRead: json['read_at'] != null,
    timeAgo: relativeTime(_date(json['created_at'])),
    communityId: json['community_id'] as String?,
    communityName: json['community_name'] as String?,
  );

  String get text {
    final group = communityName ?? 'un grupo';
    return switch (kind) {
      'like' => 'indicó que le gusta tu publicación en $group.',
      'comment' => 'comentó tu publicación en $group.',
      'follow' => 'empezó a seguirte.',
      'member_joined' => 'se unió a tu grupo $group.',
      'member_added' => 'te agregó al grupo $group.',
      'post' => 'publicó una foto en $group.',
      _ => 'tiene novedades.',
    };
  }
}

class Conversation {
  const Conversation({
    required this.communityId,
    required this.name,
    required this.unread,
    this.lastBody,
    this.lastAuthor = '',
    this.avatarUrl = '',
  });

  final String communityId;
  final String name;
  final int unread;

  /// `null` si no hay mensajes o la persona vació la conversación.
  final String? lastBody;
  final String lastAuthor;
  final String avatarUrl;

  factory Conversation.fromApi(Map<String, dynamic> json) => Conversation(
    communityId: json['community_id'] as String,
    name: json['name'] as String? ?? 'Grupo',
    unread: (json['unread_count'] as num?)?.toInt() ?? 0,
    lastBody: json['last_body'] as String?,
    lastAuthor: json['last_author'] as String? ?? '',
    avatarUrl: json['avatar_url'] as String? ?? '',
  );
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.body,
    required this.timeAgo,
  });

  final String id;
  final String authorId;
  final String authorName;
  final String body;
  final String timeAgo;

  factory ChatMessage.fromApi(Map<String, dynamic> json) => ChatMessage(
    id: json['id'] as String,
    authorId: json['author_id'] as String? ?? '',
    authorName: json['author_name'] as String? ?? 'Usuario UPSGlam',
    body: json['body'] as String? ?? '',
    timeAgo: relativeTime(_date(json['created_at'])),
  );
}
