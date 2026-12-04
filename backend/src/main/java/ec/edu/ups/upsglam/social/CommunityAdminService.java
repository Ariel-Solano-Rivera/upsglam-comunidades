package ec.edu.ups.upsglam.social;

import ec.edu.ups.upsglam.infrastructure.SupabaseClient;
import ec.edu.ups.upsglam.social.SocialDtos.CreateCommunityRequest;
import ec.edu.ups.upsglam.social.SocialDtos.UpdateCommunityRequest;
import ec.edu.ups.upsglam.web.ApiException;
import java.text.Normalizer;
import java.util.LinkedHashMap;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import reactor.core.publisher.Flux;
import reactor.core.publisher.Mono;

/**
 * Gestión de grupos. Cualquier persona con sesión puede crear uno, sin aprobación previa.
 * El owner lo administra todo; un admin edita el grupo y gestiona a los miembros comunes.
 */
@Service
public class CommunityAdminService {
    private static final String DEFAULT_CATEGORY = "General";
    /** Las mismas categorías que ofrece la app; no se aceptan otras. */
    private static final Set<String> CATEGORIES = Set.of(
            "Tecnología", "Deportes", "Salud", "Arte", "Gaming", "Impacto", DEFAULT_CATEGORY);
    private static final int MAX_SLUG = 50;
    private final SupabaseClient supabase;
    private final SocialService social;

    public CommunityAdminService(SupabaseClient supabase, SocialService social) {
        this.supabase = supabase;
        this.social = social;
    }

    public Mono<Map<String, Object>> create(UUID userId, CreateCommunityRequest request) {
        var name = validName(request.name());
        var values = new LinkedHashMap<String, Object>();
        values.put("name", name);
        values.put("description", request.description() == null ? "" : request.description().trim());
        values.put("category", request.category() == null ? DEFAULT_CATEGORY : validCategory(request.category()));
        values.put("visibility", request.visibility() == null ? "public" : request.visibility());
        values.put("owner_id", userId);
        // El trigger community_owner_membership registra al creador como owner activo.
        return availableSlug(name).flatMap(slug -> {
            values.put("slug", slug);
            return supabase.insert("communities", values);
        }).flatMap(row -> social.community(userId, UUID.fromString(String.valueOf(row.get("id")))));
    }

    public Mono<Map<String, Object>> update(UUID userId, UUID communityId, UpdateCommunityRequest request) {
        var values = new LinkedHashMap<String, Object>();
        if (request.name() != null) values.put("name", validName(request.name()));
        if (request.description() != null) values.put("description", request.description().trim());
        if (request.category() != null) values.put("category", validCategory(request.category()));
        if (request.visibility() != null) values.put("visibility", request.visibility());
        return social.requireModerator(userId, communityId)
                .then(Mono.defer(() -> values.isEmpty()
                        ? Mono.just(Map.<String, Object>of())
                        : supabase.update("communities", "id=eq." + communityId, values)))
                .then(Mono.defer(() -> social.community(userId, communityId)));
    }

    public Mono<Void> delete(UUID userId, UUID communityId) {
        return requireOwner(userId, communityId)
                .then(Mono.defer(() -> supabase.delete("communities", "id=eq." + communityId)));
    }

    /** Quien administra ve también las invitaciones que esperan respuesta. */
    public Flux<Map<String, Object>> members(UUID userId, UUID communityId) {
        return social.community(userId, communityId).flatMapMany(group -> {
            var role = String.valueOf(group.get("my_role"));
            var manages = "owner".equals(role) || "admin".equals(role);
            var query = "community_id=eq." + communityId
                    + (manages ? "&status=in.(active,pending)" : "&status=eq.active")
                    + "&select=user_id,role,status,joined_at,profiles!community_members_user_id_fkey(username,display_name,avatar_path)"
                    + "&order=joined_at.asc&limit=200";
            return supabase.select("community_members", query)
                    .flatMapMany(Flux::fromIterable)
                    .flatMapSequential(this::member, 8);
        });
    }

    private Mono<Map<String, Object>> member(Map<String, Object> row) {
        var member = new LinkedHashMap<String, Object>(profile(row));
        member.put("user_id", row.get("user_id"));
        member.put("role", row.get("role"));
        member.put("status", row.get("status"));
        member.put("joined_at", row.get("joined_at"));
        return social.enrichProfile(member);
    }

    /** Invita: la persona entra al grupo solo cuando acepta. */
    public Mono<Map<String, Object>> invite(UUID userId, UUID communityId, UUID memberId) {
        Map<String, Object> invitation = Map.of(
                "community_id", communityId, "user_id", memberId, "role", "member",
                "status", "pending", "invited_by", userId);
        return social.requireModerator(userId, communityId)
                .then(Mono.defer(() -> social.required("profiles", "id=eq." + memberId + "&select=id", "Persona no encontrada.")))
                .then(Mono.defer(() -> supabase.select("community_members",
                        SocialService.memberQuery(communityId, memberId) + "&status=in.(active,pending)&select=*")))
                .flatMap(rows -> rows.isEmpty()
                        ? ActivityService.ready(supabase.upsert("community_members", "on_conflict=community_id,user_id", invitation))
                        : Mono.just(rows.getFirst()));
    }

    public Mono<Map<String, Object>> setRole(UUID userId, UUID communityId, UUID memberId, String role) {
        return requireOwner(userId, communityId)
                .then(Mono.defer(() -> memberRole(communityId, memberId, "eq.active")))
                .flatMap(current -> {
                    if ("owner".equals(current)) return Mono.error(ownerIsFixed());
                    return supabase.update("community_members",
                            SocialService.memberQuery(communityId, memberId) + "&role=neq.owner", Map.of("role", role));
                });
    }

    public Mono<Void> removeMember(UUID userId, UUID communityId, UUID memberId) {
        return social.requireModerator(userId, communityId)
                .zipWhen(actor -> memberRole(communityId, memberId, "in.(active,pending)"))
                .flatMap(result -> {
                    var target = result.getT2();
                    if ("owner".equals(target)) return Mono.error(ownerIsFixed());
                    if ("admin".equals(target) && !"owner".equals(result.getT1().get("role"))) {
                        return Mono.error(forbidden("Solo quien creó el grupo puede quitar a otro administrador."));
                    }
                    return supabase.delete("community_members",
                            SocialService.memberQuery(communityId, memberId) + "&role=eq." + target);
                });
    }

    private Mono<String> memberRole(UUID communityId, UUID memberId, String status) {
        return social.required("community_members",
                        SocialService.memberQuery(communityId, memberId) + "&status=" + status + "&select=role",
                        "Esa persona no pertenece al grupo.")
                .map(row -> String.valueOf(row.get("role")));
    }

    private Mono<Map<String, Object>> requireOwner(UUID userId, UUID communityId) {
        return supabase.select("community_members",
                        SocialService.memberQuery(communityId, userId) + "&status=eq.active&role=eq.owner&select=role")
                .map(rows -> {
                    if (rows.isEmpty()) throw forbidden("Solo quien creó el grupo puede hacer esto.");
                    return rows.getFirst();
                });
    }

    private Mono<String> availableSlug(String name) {
        var base = slug(name);
        return supabase.select("communities", "slug=eq." + base + "&select=id")
                .map(rows -> rows.isEmpty() ? base : base + "-" + UUID.randomUUID().toString().substring(0, 6));
    }

    static String slug(String name) {
        var value = Normalizer.normalize(name, Normalizer.Form.NFD)
                .replaceAll("\\p{M}", "")
                .toLowerCase(Locale.ROOT)
                .replaceAll("[^a-z0-9]+", "-");
        if (value.length() > MAX_SLUG) value = value.substring(0, MAX_SLUG);
        value = value.replaceAll("^-+|-+$", "");
        return value.length() < 3 ? "grupo-" + UUID.randomUUID().toString().substring(0, 6) : value;
    }

    private static String validName(String raw) {
        var name = raw.trim();
        if (name.length() < 3) throw invalid("El nombre debe tener al menos 3 caracteres.");
        return name;
    }

    private static String validCategory(String raw) {
        var category = raw.trim();
        if (!CATEGORIES.contains(category)) throw invalid("Elige una de las categorías disponibles.");
        return category;
    }

    @SuppressWarnings("unchecked")
    private static Map<String, Object> profile(Map<String, Object> row) {
        return row.get("profiles") instanceof Map<?, ?> value ? (Map<String, Object>) value : Map.of();
    }

    private static ApiException invalid(String message) {
        return new ApiException(HttpStatus.UNPROCESSABLE_ENTITY, "INVALID_REQUEST", message);
    }

    private static ApiException forbidden(String message) {
        return new ApiException(HttpStatus.FORBIDDEN, "FORBIDDEN", message);
    }

    private static ApiException ownerIsFixed() {
        return new ApiException(HttpStatus.CONFLICT, "OWNER_IS_FIXED", "No se puede quitar ni cambiar a quien creó el grupo.");
    }
}
