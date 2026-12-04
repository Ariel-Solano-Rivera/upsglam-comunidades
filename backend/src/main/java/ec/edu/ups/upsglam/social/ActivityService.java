package ec.edu.ups.upsglam.social;

import ec.edu.ups.upsglam.infrastructure.SupabaseClient;
import ec.edu.ups.upsglam.web.ApiException;
import java.time.OffsetDateTime;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import reactor.core.publisher.Flux;
import reactor.core.publisher.Mono;

/** Seguidores, invitaciones, notificaciones y conversaciones de grupo. Requiere las migraciones 202612010001 y 202612010002. */
@Service
public class ActivityService {
    /** PostgreSQL resuelve el literal `now` con su propio reloj, así no depende del contenedor. */
    private static final String NOW = "now";
    private final SupabaseClient supabase;
    private final SocialService social;

    public ActivityService(SupabaseClient supabase, SocialService social) {
        this.supabase = supabase;
        this.social = social;
    }

    // ------------------------------------------------------------ Seguidores

    public Mono<Map<String, Object>> stats(UUID userId, UUID personId) {
        var counts = supabase.select("profile_stats", "id=eq." + personId + "&select=followers_count,following_count");
        var own = supabase.select("follows", followQuery(userId, personId) + "&select=followed_id");
        Mono<Map<String, Object>> result = Mono.zip(counts, own).map(rows -> {
            if (rows.getT1().isEmpty()) {
                throw new ApiException(HttpStatus.NOT_FOUND, "RESOURCE_NOT_FOUND", "Persona no encontrada.");
            }
            Map<String, Object> value = new LinkedHashMap<>(rows.getT1().getFirst());
            value.put("is_following", !rows.getT2().isEmpty());
            return value;
        });
        return ready(result);
    }

    public Mono<Void> follow(UUID userId, UUID personId) {
        if (userId.equals(personId)) {
            return Mono.error(new ApiException(HttpStatus.UNPROCESSABLE_ENTITY, "INVALID_REQUEST", "No puedes seguirte a ti."));
        }
        Mono<Map<String, Object>> person = social.required("profiles", "id=eq." + personId + "&select=id", "Persona no encontrada.");
        Map<String, Object> row = Map.of("follower_id", userId, "followed_id", personId);
        return person.flatMap(found -> ready(supabase.upsert("follows", "on_conflict=follower_id,followed_id", row))).then();
    }

    public Mono<Void> unfollow(UUID userId, UUID personId) {
        return ready(supabase.delete("follows", followQuery(userId, personId)));
    }

    // ---------------------------------------------------------- Invitaciones

    public Flux<Map<String, Object>> invitations(UUID userId) {
        var query = "user_id=eq." + userId + "&status=eq.pending&select=community_id,joined_at,"
                + "community:communities!community_members_community_id_fkey(name,category,avatar_path),"
                + "inviter:profiles!community_members_invited_by_fkey(id,display_name)"
                + "&order=joined_at.desc&limit=50";
        return ready(supabase.select("community_members", query))
                .flatMapMany(Flux::fromIterable)
                .flatMapSequential(row -> {
                    var group = nested(row, "community");
                    Map<String, Object> item = new LinkedHashMap<>();
                    item.put("community_id", row.get("community_id"));
                    item.put("community_name", group.get("name"));
                    item.put("category", group.get("category"));
                    item.put("inviter_name", nested(row, "inviter").get("display_name"));
                    item.put("created_at", row.get("joined_at"));
                    return withGroupPhoto(item, group.get("avatar_path"));
                }, 8);
    }

    public Mono<Void> acceptInvitation(UUID userId, UUID communityId) {
        Map<String, Object> values = Map.of("status", "active", "joined_at", NOW, "chat_read_at", NOW);
        return ready(supabase.update("community_members", invitationQuery(userId, communityId), values))
                .flatMap(row -> row.get("invited_by") == null
                        ? Mono.<Void>empty()
                        : social.notifyUser(UUID.fromString(String.valueOf(row.get("invited_by"))),
                                userId, "member_joined", communityId));
    }

    public Mono<Void> rejectInvitation(UUID userId, UUID communityId) {
        return ready(supabase.delete("community_members", invitationQuery(userId, communityId)));
    }

    private static String invitationQuery(UUID userId, UUID communityId) {
        return SocialService.memberQuery(communityId, userId) + "&status=eq.pending";
    }

    // -------------------------------------------------------- Notificaciones

    public Flux<Map<String, Object>> notifications(UUID userId) {
        var query = "user_id=eq." + userId
                + "&select=id,kind,post_id,community_id,read_at,created_at,"
                + "actor:profiles!notifications_actor_id_fkey(id,username,display_name,avatar_path),"
                + "community:communities(name)"
                + "&order=created_at.desc&limit=100";
        return ready(supabase.select("notifications", query))
                .flatMapMany(Flux::fromIterable)
                .concatMap(this::notification);
    }

    public Mono<Void> readNotifications(UUID userId) {
        return changed(supabase.update("notifications", "user_id=eq." + userId + "&read_at=is.null", Map.of("read_at", NOW)));
    }

    public Mono<Void> readNotification(UUID userId, UUID id) {
        return changed(supabase.update("notifications", "id=eq." + id + "&user_id=eq." + userId, Map.of("read_at", NOW)));
    }

    public Mono<Void> clearNotifications(UUID userId) {
        return ready(supabase.delete("notifications", "user_id=eq." + userId));
    }

    public Mono<Void> deleteNotification(UUID userId, UUID id) {
        return ready(supabase.delete("notifications", "id=eq." + id + "&user_id=eq." + userId));
    }

    private Mono<Map<String, Object>> notification(Map<String, Object> row) {
        Mono<Map<String, Object>> actor = social.enrichProfile(nested(row, "actor"));
        return actor.map(person -> {
            Map<String, Object> item = new LinkedHashMap<>();
            item.put("id", row.get("id"));
            item.put("kind", row.get("kind"));
            item.put("post_id", row.get("post_id"));
            item.put("community_id", row.get("community_id"));
            item.put("community_name", nested(row, "community").get("name"));
            item.put("actor_id", person.get("id"));
            item.put("actor_name", person.get("display_name"));
            item.put("actor_avatar_url", person.get("avatar_url"));
            item.put("read_at", row.get("read_at"));
            item.put("created_at", row.get("created_at"));
            return item;
        });
    }

    // -------------------------------------------------------- Conversaciones

    public Flux<Map<String, Object>> conversations(UUID userId) {
        return ready(supabase.select("conversation_inbox",
                "user_id=eq." + userId + "&select=*&order=last_at.desc.nullslast,name.asc&limit=100"))
                .flatMapMany(Flux::fromIterable)
                .flatMapSequential(row -> withGroupPhoto(row, row.get("avatar_path")), 8);
    }

    private Mono<Map<String, Object>> withGroupPhoto(Map<String, Object> row, Object path) {
        return social.signedOrEmpty("community-assets", path).map(url -> {
            Map<String, Object> item = new LinkedHashMap<>(row);
            item.put("avatar_url", url.isBlank() ? null : url);
            return item;
        });
    }

    public Mono<Void> readConversations(UUID userId) {
        return changed(supabase.update("community_members", "user_id=eq." + userId + "&status=eq.active",
                Map.of("chat_read_at", NOW)));
    }

    public Mono<Void> readConversation(UUID userId, UUID communityId) {
        return changed(supabase.update("community_members", SocialService.memberQuery(communityId, userId),
                Map.of("chat_read_at", NOW)));
    }

    /** Vacía la conversación solo para quien lo pide; el resto del grupo la conserva. */
    public Mono<Void> clearConversations(UUID userId) {
        return changed(supabase.update("community_members", "user_id=eq." + userId + "&status=eq.active",
                Map.of("chat_read_at", NOW, "chat_cleared_at", NOW)));
    }

    public Mono<Void> clearConversation(UUID userId, UUID communityId) {
        return changed(supabase.update("community_members", SocialService.memberQuery(communityId, userId),
                Map.of("chat_read_at", NOW, "chat_cleared_at", NOW)));
    }

    /** Hasta cien mensajes, del más reciente al más antiguo. */
    public Flux<Map<String, Object>> messages(UUID userId, UUID communityId) {
        var query = "community_id=eq." + communityId
                + "&select=id,author_id,body,created_at,profiles!community_messages_author_id_fkey(display_name)"
                + "&order=created_at.desc&limit=100";
        return membership(userId, communityId).flatMapMany(member -> {
            var cleared = time(member.get("chat_cleared_at"));
            return ready(supabase.select("community_messages", query))
                    .flatMapMany(Flux::fromIterable)
                    .filter(row -> cleared == null || isAfter(row.get("created_at"), cleared))
                    .map(row -> {
                        Map<String, Object> message = new LinkedHashMap<>(row);
                        message.remove("profiles");
                        message.put("author_name", nested(row, "profiles").get("display_name"));
                        return message;
                    });
        });
    }

    public Mono<Map<String, Object>> sendMessage(UUID userId, UUID communityId, String body) {
        Map<String, Object> row = Map.of("community_id", communityId, "author_id", userId, "body", body.trim());
        return membership(userId, communityId).flatMap(member -> ready(supabase.insert("community_messages", row)));
    }

    private Mono<Map<String, Object>> membership(UUID userId, UUID communityId) {
        Mono<Map<String, Object>> member = supabase.select("community_members",
                        SocialService.memberQuery(communityId, userId) + "&status=eq.active&select=role,chat_cleared_at")
                .map(rows -> {
                    if (rows.isEmpty()) {
                        throw new ApiException(HttpStatus.FORBIDDEN, "FORBIDDEN", "Debes pertenecer al grupo para conversar.");
                    }
                    return rows.getFirst();
                });
        return ready(member);
    }

    // --------------------------------------------------------------- Apoyo

    private static String followQuery(UUID follower, UUID followed) {
        return "follower_id=eq." + follower + "&followed_id=eq." + followed;
    }

    private static OffsetDateTime time(Object value) {
        return value == null ? null : OffsetDateTime.parse(String.valueOf(value));
    }

    private static boolean isAfter(Object value, OffsetDateTime limit) {
        var moment = time(value);
        return moment != null && moment.isAfter(limit);
    }

    @SuppressWarnings("unchecked")
    private static Map<String, Object> nested(Map<String, Object> row, String key) {
        return row.get(key) instanceof Map<?, ?> value ? (Map<String, Object>) value : Map.of();
    }

    /** Una actualización que no encuentra filas no es un error: ya estaba al día. */
    private static Mono<Void> changed(Mono<Map<String, Object>> update) {
        return ready(update).then().onErrorResume(
                error -> error instanceof ApiException api && "RESOURCE_NOT_FOUND".equals(api.code()),
                error -> Mono.empty());
    }

    /** Distingue una migración sin aplicar de un fallo cualquiera de Supabase. */
    static <T> Mono<T> ready(Mono<T> action) {
        return action.onErrorMap(ActivityService::missingSchema, error -> new ApiException(
                HttpStatus.SERVICE_UNAVAILABLE, "MIGRATION_REQUIRED",
                "Falta ejecutar las migraciones 202612010001 y 202612010002 en Supabase."));
    }

    private static boolean missingSchema(Throwable error) {
        return error instanceof ApiException api
                && "SUPABASE_ERROR".equals(api.code())
                && List.of(HttpStatus.NOT_FOUND, HttpStatus.BAD_REQUEST).contains(api.status());
    }
}
