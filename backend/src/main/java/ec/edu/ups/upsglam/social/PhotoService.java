package ec.edu.ups.upsglam.social;

import ec.edu.ups.upsglam.infrastructure.SupabaseClient;
import ec.edu.ups.upsglam.processing.ImageUpload;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.codec.multipart.FilePart;
import org.springframework.stereotype.Service;
import reactor.core.publisher.Mono;

/** Fotos de perfil y de grupo. Cada cambio usa un nombre nuevo, así nunca se ve una copia antigua. */
@Service
public class PhotoService {
    private static final Logger LOGGER = LoggerFactory.getLogger(PhotoService.class);
    /** Límite del bucket `avatars`; también se aplica a las fotos de grupo. */
    private static final long MAX_BYTES = 5L * 1024 * 1024;
    private static final String AVATARS = "avatars";
    private static final String COMMUNITY_ASSETS = "community-assets";
    private final SupabaseClient supabase;
    private final SocialService social;

    public PhotoService(SupabaseClient supabase, SocialService social) {
        this.supabase = supabase;
        this.social = social;
    }

    public Mono<Map<String, Object>> setProfilePhoto(UUID userId, FilePart file) {
        return replace("profiles", userId, "avatar_path", AVATARS, file)
                .then(Mono.defer(() -> social.me(userId)));
    }

    public Mono<Map<String, Object>> removeProfilePhoto(UUID userId) {
        return clear("profiles", userId, "avatar_path", AVATARS)
                .then(Mono.defer(() -> social.me(userId)));
    }

    public Mono<Map<String, Object>> setCommunityPhoto(UUID userId, UUID communityId, boolean cover, FilePart file) {
        return social.requireModerator(userId, communityId)
                .then(Mono.defer(() -> replace("communities", communityId, column(cover), COMMUNITY_ASSETS, file)))
                .then(Mono.defer(() -> social.community(userId, communityId)));
    }

    public Mono<Map<String, Object>> removeCommunityPhoto(UUID userId, UUID communityId, boolean cover) {
        return social.requireModerator(userId, communityId)
                .then(Mono.defer(() -> clear("communities", communityId, column(cover), COMMUNITY_ASSETS)))
                .then(Mono.defer(() -> social.community(userId, communityId)));
    }

    private static String column(boolean cover) {
        return cover ? "cover_path" : "avatar_path";
    }

    private Mono<Void> replace(String table, UUID id, String column, String bucket, FilePart file) {
        return ImageUpload.read(file, MAX_BYTES).flatMap(image -> {
            var path = id + "/" + UUID.randomUUID() + image.extension();
            return supabase.upload(bucket, path, image.bytes(), image.contentType())
                    .then(Mono.defer(() -> assign(table, id, column, bucket, path)));
        });
    }

    private Mono<Void> clear(String table, UUID id, String column, String bucket) {
        return assign(table, id, column, bucket, null);
    }

    /** Guarda la referencia y luego borra la foto anterior; que no se pueda borrar no es un fallo. */
    private Mono<Void> assign(String table, UUID id, String column, String bucket, String path) {
        Map<String, Object> values = new LinkedHashMap<>();
        values.put(column, path);
        return social.required(table, "id=eq." + id + "&select=" + column, "No se encontró el recurso.")
                .flatMap(previous -> supabase.update(table, "id=eq." + id, values)
                        .then(Mono.defer(() -> discard(bucket, id, previous.get(column)))));
    }

    /**
     * Borra con service_role solo archivos dentro de la carpeta del propio recurso. La ruta
     * anterior viene de la base de datos y no se confía en ella: si apuntara a la carpeta de
     * otro usuario o grupo, borrarla eliminaría una imagen ajena.
     */
    static boolean ownedBy(UUID owner, Object path) {
        if (path == null) return false;
        var text = String.valueOf(path);
        return text.startsWith(owner + "/") && !text.contains("..") && text.indexOf('/', owner.toString().length() + 1) < 0;
    }

    private Mono<Void> discard(String bucket, UUID owner, Object path) {
        if (path == null || String.valueOf(path).isBlank()) return Mono.empty();
        if (!ownedBy(owner, path)) {
            LOGGER.warn("photo.discard_skipped bucket={} owner={} reason=foreign_path", bucket, owner);
            return Mono.empty();
        }
        return supabase.removeObject(bucket, String.valueOf(path)).onErrorResume(error -> Mono.empty());
    }
}
