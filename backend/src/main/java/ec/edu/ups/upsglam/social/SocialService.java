package ec.edu.ups.upsglam.social;

import ec.edu.ups.upsglam.infrastructure.SupabaseClient;
import ec.edu.ups.upsglam.social.SocialDtos.CreateCommentRequest;
import ec.edu.ups.upsglam.social.SocialDtos.CreatePostRequest;
import ec.edu.ups.upsglam.social.SocialDtos.UpdatePostRequest;
import ec.edu.ups.upsglam.social.SocialDtos.UpdateProfileRequest;
import ec.edu.ups.upsglam.web.ApiException;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import reactor.core.publisher.Flux;
import reactor.core.publisher.Mono;

@Service
public class SocialService {
    /** Datos visibles para cualquier persona con sesión; el correo nunca sale de Supabase Auth. */
    private static final String PUBLIC_PROFILE = "id,username,display_name,bio,avatar_path";
    private static final Logger LOGGER = LoggerFactory.getLogger(SocialService.class);
    private final SupabaseClient supabase;

    public SocialService(SupabaseClient supabase) { this.supabase = supabase; }

    public Mono<Map<String, Object>> me(UUID userId) {
        return required("profiles", "id=eq." + userId + "&select=*", "Perfil no encontrado.")
                .flatMap(this::enrichProfile);
    }

    public Mono<Map<String, Object>> updateMe(UUID userId, UpdateProfileRequest request) {
        var values = new LinkedHashMap<String, Object>();
        if (request.displayName() != null) values.put("display_name", request.displayName().trim());
        if (request.username() != null) values.put("username", request.username().trim().toLowerCase());
        if (request.bio() != null) values.put("bio", request.bio().trim());
        if (values.isEmpty()) return me(userId);
        return supabase.update("profiles", "id=eq." + userId, values).flatMap(this::enrichProfile);
    }

    public Flux<Map<String, Object>> communities(UUID userId, String search) {
        var query = "select=*&order=name.asc&limit=100";
        if (search != null && !search.isBlank()) query += "&name=ilike.*" + encodeSearch(search) + "*";
        return Mono.zip(supabase.select("community_directory", query), memberships(userId))
                .flatMapMany(result -> {
                    var joined = result.getT2();
                    return Flux.fromIterable(result.getT1())
                            .filter(row -> isPublic(row) || joined.containsKey(String.valueOf(row.get("id"))))
                            .concatMap(row -> enrichCommunity(row, joined));
                });
    }

    public Mono<Map<String, Object>> community(UUID userId, UUID id) {
        return Mono.zip(
                        required("community_directory", "id=eq." + id + "&select=*", "Comunidad no encontrada."),
                        memberships(userId))
                .flatMap(result -> {
                    var row = result.getT1();
                    var joined = result.getT2();
                    if (!isPublic(row) && !joined.containsKey(id.toString())) {
                        throw new ApiException(HttpStatus.NOT_FOUND, "RESOURCE_NOT_FOUND", "Comunidad no encontrada.");
                    }
                    return enrichCommunity(row, joined);
                });
    }

    public Mono<Map<String, Object>> join(UUID userId, UUID communityId) {
        var own = memberQuery(communityId, userId);
        return Mono.zip(
                        required("communities", "id=eq." + communityId + "&select=id,visibility,owner_id", "Comunidad no encontrada."),
                        supabase.select("community_members", own + "&select=*"))
                .flatMap(result -> {
                    var existing = result.getT2();
                    if (!existing.isEmpty()) {
                        // Una membresía previa conserva su rol: unirse de nuevo no degrada al owner.
                        var row = existing.getFirst();
                        return switch (String.valueOf(row.get("status"))) {
                            case "active" -> Mono.just(row);
                            case "pending" -> supabase.update("community_members", own, Map.of("status", "active"));
                            default -> Mono.error(new ApiException(HttpStatus.FORBIDDEN, "FORBIDDEN", "No puedes unirte a este grupo."));
                        };
                    }
                    if (!isPublic(result.getT1())) {
                        return Mono.error(new ApiException(HttpStatus.NOT_FOUND, "RESOURCE_NOT_FOUND", "Comunidad no encontrada."));
                    }
                    var owner = UUID.fromString(String.valueOf(result.getT1().get("owner_id")));
                    return supabase.upsert("community_members", "on_conflict=community_id,user_id", Map.of(
                                    "community_id", communityId, "user_id", userId, "role", "member", "status", "active"))
                            .flatMap(row -> notifyUser(owner, userId, "member_joined", communityId).thenReturn(row));
                });
    }

    /** Un aviso que no se puede guardar nunca deshace la acción que lo originó. */
    Mono<Void> notifyUser(UUID userId, UUID actorId, String kind, UUID communityId) {
        if (userId.equals(actorId)) return Mono.empty();
        return supabase.insert("notifications", Map.of(
                        "user_id", userId, "actor_id", actorId, "kind", kind, "community_id", communityId))
                .then()
                .onErrorResume(error -> {
                    LOGGER.warn("notification.skipped kind={} cause={}", kind, error.getMessage());
                    return Mono.empty();
                });
    }

    public Mono<Void> leave(UUID userId, UUID communityId) {
        var own = memberQuery(communityId, userId);
        return supabase.select("community_members", own + "&status=eq.active&select=role").flatMap(rows -> {
            if (rows.isEmpty()) return Mono.empty();
            if ("owner".equals(rows.getFirst().get("role"))) {
                return Mono.error(new ApiException(HttpStatus.CONFLICT, "OWNER_CANNOT_LEAVE",
                        "Creaste este grupo: puedes eliminarlo, pero no salir de él."));
            }
            return supabase.delete("community_members", own + "&role=neq.owner");
        });
    }

    public Flux<Map<String, Object>> feed(UUID userId, UUID communityId) {
        if (communityId != null) {
            return community(userId, communityId).thenMany(feedRows(userId, "&community_id=eq." + communityId));
        }
        // El inicio solo muestra publicaciones de los grupos a los que pertenece la persona.
        return memberships(userId).flatMapMany(joined -> joined.isEmpty()
                ? Flux.<Map<String, Object>>empty()
                : feedRows(userId, "&community_id=in.(" + String.join(",", joined.keySet()) + ")"));
    }

    /** Publicaciones de una persona que quien consulta tiene permiso de ver. */
    public Flux<Map<String, Object>> userPosts(UUID userId, UUID authorId) {
        return feedRows(userId, "&author_id=eq." + authorId);
    }

    public Flux<Map<String, Object>> searchUsers(String search) {
        // Los nombres de usuario admiten punto; entre comillas PostgREST no lo toma por operador.
        var text = search == null ? "" : search.trim().replaceAll("[^\\p{L}\\p{N} ._-]", "");
        if (text.length() < 2) return Flux.empty();
        return supabase.select("profiles",
                        "or=(username.ilike.\"*" + text + "*\",display_name.ilike.\"*" + text + "*\")&select=" + PUBLIC_PROFILE + "&order=display_name.asc&limit=30")
                .flatMapMany(Flux::fromIterable)
                .concatMap(this::enrichProfile);
    }

    public Mono<Map<String, Object>> user(UUID id) {
        return required("profiles", "id=eq." + id + "&select=" + PUBLIC_PROFILE, "Persona no encontrada.")
                .flatMap(this::enrichProfile);
    }

    public Mono<Map<String, Object>> createPost(UUID userId, CreatePostRequest request) {
        var processingQuery = "id=eq." + request.processingRequestId() + "&user_id=eq." + userId + "&status=eq.succeeded&select=id";
        var memberQuery = "community_id=eq." + request.communityId() + "&user_id=eq." + userId + "&status=eq.active&select=user_id";
        return Mono.zip(supabase.select("processing_requests", processingQuery), supabase.select("community_members", memberQuery))
                .flatMap(checks -> {
                    if (checks.getT1().isEmpty()) throw new ApiException(HttpStatus.CONFLICT, "PROCESSING_NOT_READY", "El resultado no está listo o no pertenece al usuario.");
                    if (checks.getT2().isEmpty()) throw new ApiException(HttpStatus.FORBIDDEN, "FORBIDDEN", "Debes pertenecer a la comunidad para publicar.");
                    return supabase.insert("posts", Map.of(
                            "author_id", userId,
                            "community_id", request.communityId(),
                            "processing_request_id", request.processingRequestId(),
                            "caption", request.caption() == null ? "" : request.caption().trim()));
                });
    }

    public Mono<Map<String, Object>> updatePost(UUID userId, UUID postId, UpdatePostRequest request) {
        return ownPost(userId, postId).then(supabase.update("posts", "id=eq." + postId + "&author_id=eq." + userId,
                Map.of("caption", request.caption() == null ? "" : request.caption().trim())));
    }

    public Mono<Void> deletePost(UUID userId, UUID postId) {
        return required("posts", "id=eq." + postId + "&select=id,author_id,community_id", "Publicación no encontrada.")
                .flatMap(post -> {
                    if (userId.toString().equals(String.valueOf(post.get("author_id")))) {
                        return supabase.delete("posts", "id=eq." + postId);
                    }
                    return requireModerator(userId, UUID.fromString(String.valueOf(post.get("community_id"))))
                            .then(Mono.defer(() -> supabase.delete("posts", "id=eq." + postId)));
                });
    }

    public Mono<Map<String, Object>> like(UUID userId, UUID postId) {
        return canViewPost(userId, postId)
                .then(supabase.upsert("likes", "on_conflict=post_id,user_id", Map.of("post_id", postId, "user_id", userId)));
    }

    public Mono<Void> unlike(UUID userId, UUID postId) {
        return supabase.delete("likes", "post_id=eq." + postId + "&user_id=eq." + userId);
    }

    public Flux<Map<String, Object>> comments(UUID userId, UUID postId) {
        return canViewPost(userId, postId).thenMany(
                supabase.select("comments", "post_id=eq." + postId + "&select=*,profiles!comments_author_id_fkey(id,display_name,avatar_path)&order=created_at.asc&limit=100")
                        .flatMapMany(Flux::fromIterable)
                        .flatMapSequential(this::withAuthor, 8));
    }

    @SuppressWarnings("unchecked")
    private Mono<Map<String, Object>> withAuthor(Map<String, Object> row) {
        if (!(row.get("profiles") instanceof Map<?, ?> author)) return Mono.just(row);
        return enrichProfile((Map<String, Object>) author).map(profile -> {
            Map<String, Object> comment = new LinkedHashMap<>(row);
            comment.put("profiles", profile);
            return comment;
        });
    }

    public Mono<Map<String, Object>> comment(UUID userId, UUID postId, CreateCommentRequest request) {
        return canViewPost(userId, postId)
                .then(supabase.insert("comments", Map.of("post_id", postId, "author_id", userId, "body", request.body().trim())));
    }

    public Mono<Void> deleteComment(UUID userId, UUID commentId) {
        return required("comments", "id=eq." + commentId + "&select=id,author_id,post_id", "Comentario no encontrado.")
                .flatMap(comment -> {
                    if (userId.toString().equals(String.valueOf(comment.get("author_id")))) {
                        return supabase.delete("comments", "id=eq." + commentId);
                    }
                    var postId = UUID.fromString(String.valueOf(comment.get("post_id")));
                    return required("posts", "id=eq." + postId + "&select=community_id", "Publicación no encontrada.")
                            .flatMap(post -> requireModerator(userId, UUID.fromString(String.valueOf(post.get("community_id")))))
                            .then(supabase.delete("comments", "id=eq." + commentId));
                });
    }

    private Mono<Map<String, Object>> ownPost(UUID userId, UUID postId) {
        return required("posts", "id=eq." + postId + "&author_id=eq." + userId + "&select=id", "Publicación propia no encontrada.");
    }

    private Flux<Map<String, Object>> feedRows(UUID userId, String filter) {
        var query = "select=*&order=published_at.desc&limit=200" + filter;
        var likesQuery = "user_id=eq." + userId + "&select=post_id";
        return Mono.zip(supabase.select("post_feed", query), memberships(userId), supabase.select("likes", likesQuery))
                .flatMapMany(result -> {
                    var joined = result.getT2();
                    var liked = result.getT3().stream()
                            .map(row -> String.valueOf(row.get("post_id")))
                            .collect(java.util.stream.Collectors.toSet());
                    return Flux.fromIterable(result.getT1())
                            .filter(row -> isPublic(row) || joined.containsKey(String.valueOf(row.get("community_id"))))
                            .take(50)
                            .flatMapSequential(row -> enrichPost(row, liked), 8);
                });
    }

    private Mono<Map<String, Object>> canViewPost(UUID userId, UUID postId) {
        return Mono.zip(
                        required("post_feed", "id=eq." + postId + "&select=id,community_id,community_visibility", "Publicación no encontrada."),
                        memberships(userId))
                .map(result -> {
                    var row = result.getT1();
                    if (!isPublic(row) && !result.getT2().containsKey(String.valueOf(row.get("community_id")))) {
                        throw new ApiException(HttpStatus.NOT_FOUND, "RESOURCE_NOT_FOUND", "Publicación no encontrada.");
                    }
                    return row;
                });
    }

    /** Comunidades activas del usuario y su rol en cada una. */
    private Mono<Map<String, String>> memberships(UUID userId) {
        return supabase.select("community_members", "user_id=eq." + userId + "&status=eq.active&select=community_id,role")
                .map(rows -> rows.stream().collect(java.util.stream.Collectors.toMap(
                        row -> String.valueOf(row.get("community_id")),
                        row -> String.valueOf(row.getOrDefault("role", "member")),
                        (first, second) -> first)));
    }

    static String memberQuery(UUID communityId, UUID userId) {
        return "community_id=eq." + communityId + "&user_id=eq." + userId;
    }

    Mono<Map<String, Object>> requireModerator(UUID userId, UUID communityId) {
        var query = "community_id=eq." + communityId + "&user_id=eq." + userId + "&status=eq.active&role=in.(owner,admin)&select=community_id,role";
        return supabase.select("community_members", query).map(rows -> {
            if (rows.isEmpty()) throw new ApiException(HttpStatus.FORBIDDEN, "FORBIDDEN", "Solo quien administra el grupo puede hacer esto.");
            return rows.getFirst();
        });
    }

    Mono<Map<String, Object>> enrichProfile(Map<String, Object> row) {
        return signedOrEmpty("avatars", row.get("avatar_path")).map(url -> {
            var enriched = new LinkedHashMap<>(row);
            enriched.put("avatar_url", url.isBlank() ? null : url);
            return enriched;
        });
    }

    private Mono<Map<String, Object>> enrichCommunity(Map<String, Object> row, Map<String, String> joined) {
        return Mono.zip(
                        signedOrEmpty("community-assets", row.get("cover_path")),
                        signedOrEmpty("community-assets", row.get("avatar_path")))
                .map(urls -> {
                    var enriched = new LinkedHashMap<>(row);
                    var role = joined.get(String.valueOf(row.get("id")));
                    enriched.put("is_joined", role != null);
                    enriched.put("my_role", role);
                    enriched.put("cover_url", urls.getT1().isBlank() ? null : urls.getT1());
                    enriched.put("avatar_url", urls.getT2().isBlank() ? null : urls.getT2());
                    return enriched;
                });
    }

    private Mono<Map<String, Object>> enrichPost(Map<String, Object> row, Set<String> liked) {
        return Mono.zip(
                        signedOrEmpty("results", row.get("result_path")),
                        signedOrEmpty("avatars", row.get("author_avatar_path")))
                .map(urls -> {
                    var enriched = new LinkedHashMap<>(row);
                    enriched.put("image_url", urls.getT1().isBlank() ? null : urls.getT1());
                    enriched.put("author_avatar_url", urls.getT2().isBlank() ? null : urls.getT2());
                    enriched.put("is_liked", liked.contains(String.valueOf(row.get("id"))));
                    return enriched;
                });
    }

    /** Una foto que ya no existe no impide mostrar el resto; el fallo queda en el log de Supabase. */
    Mono<String> signedOrEmpty(String bucket, Object path) {
        return path == null || String.valueOf(path).isBlank()
                ? Mono.just("")
                : supabase.signedUrl(bucket, String.valueOf(path)).onErrorReturn("");
    }

    private boolean isPublic(Map<String, Object> row) {
        var visibility = row.containsKey("community_visibility") ? row.get("community_visibility") : row.get("visibility");
        return "public".equals(String.valueOf(visibility));
    }

    Mono<Map<String, Object>> required(String table, String query, String message) {
        return supabase.select(table, query).map(rows -> {
            if (rows.isEmpty()) throw new ApiException(HttpStatus.NOT_FOUND, "RESOURCE_NOT_FOUND", message);
            return rows.getFirst();
        });
    }

    private String encodeSearch(String search) { return search.trim().replaceAll("[^\\p{L}\\p{N} _-]", ""); }
}
