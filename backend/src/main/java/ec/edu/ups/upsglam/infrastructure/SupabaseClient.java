package ec.edu.ups.upsglam.infrastructure;

import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import ec.edu.ups.upsglam.config.AppProperties;
import ec.edu.ups.upsglam.web.ApiException;
import java.util.List;
import java.util.Map;
import java.net.URI;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.core.io.ByteArrayResource;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Component;
import org.springframework.web.reactive.function.client.ClientResponse;
import org.springframework.web.reactive.function.client.WebClient;
import org.springframework.web.util.UriBuilder;
import reactor.core.publisher.Mono;

@Component
public class SupabaseClient {
    private static final TypeReference<List<Map<String, Object>>> ROWS = new TypeReference<>() {};
    private static final Logger LOGGER = LoggerFactory.getLogger(SupabaseClient.class);
    private final WebClient webClient;
    private final AppProperties properties;
    private final ObjectMapper mapper;

    public SupabaseClient(@Qualifier("supabaseWebClient") WebClient webClient, AppProperties properties, ObjectMapper mapper) {
        this.webClient = webClient;
        this.properties = properties;
        this.mapper = mapper;
    }

    public Mono<List<Map<String, Object>>> select(String table, String query) {
        return webClient.get().uri(builder -> restUri(builder, table, query))
                .headers(this::serviceHeaders)
                .retrieve().onStatus(status -> status.isError(), this::supabaseError)
                .bodyToMono(JsonNode.class).map(node -> mapper.convertValue(node, ROWS));
    }

    public Mono<Map<String, Object>> insert(String table, Object body) {
        return mutate("POST", table, "", body).map(this::firstRow);
    }

    public Mono<Map<String, Object>> upsert(String table, String query, Object body) {
        return mutate("POST", table, query, body).map(this::firstRow);
    }

    public Mono<Map<String, Object>> update(String table, String query, Object body) {
        return mutate("PATCH", table, query, body).map(this::firstRow);
    }

    public Mono<Void> delete(String table, String query) {
        return webClient.delete().uri(builder -> restUri(builder, table, query))
                .headers(this::serviceHeaders)
                .header("Prefer", "return=minimal")
                .retrieve().onStatus(status -> status.isError(), this::supabaseError)
                .bodyToMono(Void.class);
    }

    public Mono<Void> upload(String bucket, String path, byte[] content, String contentType) {
        return upload(bucket, path, content, contentType, false);
    }

    public Mono<Void> uploadIdempotent(String bucket, String path, byte[] content, String contentType) {
        return upload(bucket, path, content, contentType, true);
    }

    private Mono<Void> upload(String bucket, String path, byte[] content, String contentType, boolean upsert) {
        return webClient.post().uri(builder -> storageUri(builder, "object", bucket, path))
                .headers(this::serviceHeaders)
                .header("x-upsert", Boolean.toString(upsert))
                .contentType(MediaType.parseMediaType(contentType))
                .bodyValue(content)
                .retrieve().onStatus(status -> status.isError(), this::supabaseError)
                .bodyToMono(Void.class);
    }

    public Mono<Void> removeObject(String bucket, String path) {
        return webClient.method(org.springframework.http.HttpMethod.DELETE)
                .uri("/storage/v1/object/{bucket}", bucket)
                .headers(this::serviceHeaders)
                .contentType(MediaType.APPLICATION_JSON)
                .bodyValue(Map.of("prefixes", List.of(path)))
                .retrieve().onStatus(status -> status.isError(), this::supabaseError)
                .bodyToMono(Void.class);
    }

    public Mono<byte[]> download(String bucket, String path) {
        return webClient.get().uri(builder -> storageUri(builder, "object/authenticated", bucket, path))
                .headers(this::serviceHeaders)
                .retrieve().onStatus(status -> status.isError(), this::supabaseError)
                .bodyToMono(byte[].class);
    }

    public Mono<String> signedUrl(String bucket, String path) {
        return webClient.post().uri(builder -> storageUri(builder, "object/sign", bucket, path))
                .headers(this::serviceHeaders)
                .contentType(MediaType.APPLICATION_JSON)
                .bodyValue(Map.of("expiresIn", 3600))
                .retrieve().onStatus(status -> status.isError(), this::supabaseError)
                .bodyToMono(JsonNode.class)
                .map(node -> properties.supabaseUrl() + "/storage/v1" + node.path("signedURL").asText());
    }

    private Mono<List<Map<String, Object>>> mutate(String method, String table, String query, Object body) {
        var request = webClient.method(org.springframework.http.HttpMethod.valueOf(method))
                .uri(builder -> restUri(builder, table, query))
                .headers(this::serviceHeaders)
                .header("Prefer", "return=representation,resolution=merge-duplicates")
                .contentType(MediaType.APPLICATION_JSON)
                .bodyValue(body);
        return request.retrieve().onStatus(status -> status.isError(), this::supabaseError)
                .bodyToMono(JsonNode.class).map(node -> mapper.convertValue(node, ROWS));
    }

    private Map<String, Object> firstRow(List<Map<String, Object>> rows) {
        if (rows.isEmpty()) throw new ApiException(HttpStatus.NOT_FOUND, "RESOURCE_NOT_FOUND", "No se encontró el recurso solicitado.");
        return rows.getFirst();
    }

    private URI restUri(UriBuilder builder, String table, String query) {
        var result = builder.pathSegment("rest", "v1", table);
        if (query != null && !query.isBlank()) {
            for (var parameter : query.split("&")) {
                var parts = parameter.split("=", 2);
                result.queryParam(parts[0], parts.length == 2 ? parts[1] : "");
            }
        }
        return result.build();
    }

    private URI storageUri(UriBuilder builder, String operation, String bucket, String path) {
        var result = builder.path("/storage/v1/").path(operation).pathSegment(bucket);
        for (var segment : path.split("/")) {
            if (!segment.isBlank()) result.pathSegment(segment);
        }
        return result.build();
    }

    private void serviceHeaders(HttpHeaders headers) {
        var key = properties.supabaseServiceRoleKey();
        headers.set("apikey", key);
        if (!key.startsWith("sb_secret_")) {
            // Las claves legacy service_role son JWT y requieren Authorization.
            headers.setBearerAuth(key);
        }
    }

    /** El detalle queda en el log del servidor; al cliente solo le llega un mensaje seguro. */
    private Mono<? extends Throwable> supabaseError(ClientResponse response) {
        var status = response.statusCode().value();
        var path = response.request().getURI().getPath();
        return response.bodyToMono(String.class).defaultIfEmpty("").map(body -> {
            LOGGER.warn("supabase.error status={} path={} body={}", status, path,
                    body.substring(0, Math.min(body.length(), 300)).replaceAll("\\R", " "));
            if (status == 401 || status == 403) {
                // Es un fallo de la clave del servidor, no de la sesión de la persona.
                return new ApiException(HttpStatus.BAD_GATEWAY, "SUPABASE_ERROR", "El servidor no pudo autenticarse con Supabase.");
            }
            if (status == 409) {
                return new ApiException(HttpStatus.CONFLICT, "CONFLICT", "Ya existe un registro con esos datos.");
            }
            var httpStatus = HttpStatus.resolve(status);
            return new ApiException(httpStatus == null ? HttpStatus.BAD_GATEWAY : httpStatus,
                    "SUPABASE_ERROR", "Supabase rechazó la operación.");
        });
    }
}
