package ec.edu.ups.upsglam.processing;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import ec.edu.ups.upsglam.config.AppProperties;
import ec.edu.ups.upsglam.infrastructure.GpuClient;
import ec.edu.ups.upsglam.web.ApiException;
import java.time.Duration;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.TimeoutException;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.http.codec.multipart.FilePart;
import org.springframework.stereotype.Service;
import reactor.core.publisher.Mono;

/**
 * Vista previa del editor. Ejecuta el mismo kernel PyCUDA que el procesamiento definitivo,
 * pero no escribe en Supabase: ni historial, ni Storage, ni métricas persistidas.
 */
@Service
public class PreviewService {
    /** Identidad técnica de un invitado ante el servicio GPU; no corresponde a ningún perfil. */
    static final UUID GUEST_ID = new UUID(0L, 0L);
    private static final Logger LOGGER = LoggerFactory.getLogger(PreviewService.class);
    private static final TypeReference<Map<String, Object>> MAP = new TypeReference<>() {};
    private static final Duration POLL_INTERVAL = Duration.ofMillis(30);

    private final GpuClient gpu;
    private final FilterCatalog catalog;
    private final ObjectMapper mapper;
    private final AppProperties properties;

    public PreviewService(GpuClient gpu, FilterCatalog catalog, ObjectMapper mapper, AppProperties properties) {
        this.gpu = gpu;
        this.catalog = catalog;
        this.mapper = mapper;
        this.properties = properties;
    }

    public record Preview(UUID requestId, byte[] png, double gpuTimeMs, long threads, int width, int height) {}

    public Mono<Preview> render(UUID userId, FilePart file, String filter, String rawParameters) {
        if (userId == null && !properties.guestPreviewEnabled()) {
            return Mono.error(new ApiException(HttpStatus.UNAUTHORIZED, "AUTH_REQUIRED", "Se requiere una sesión válida."));
        }
        var parameters = json(catalog.normalize(filter, parse(rawParameters)));
        var owner = userId == null ? GUEST_ID : userId;
        var requestId = UUID.randomUUID();
        return ImageUpload.read(file, properties.maxImageBytes())
                .flatMap(image -> gpu.enqueue(requestId, owner, filter, parameters, image.bytes(), image.filename(), image.contentType()))
                .then(Mono.defer(() -> awaitResult(requestId)))
                .flatMap(status -> gpu.result(requestId).map(png -> toPreview(requestId, status, png)))
                .doOnNext(preview -> LOGGER.info("preview.succeeded requestId={} filter={} guest={} gpuTimeMs={}",
                        requestId, filter, userId == null, preview.gpuTimeMs()))
                .doOnError(error -> LOGGER.warn("preview.failed requestId={} filter={} cause={}", requestId, filter, error.toString()))
                .flatMap(preview -> discard(requestId).thenReturn(preview));
    }

    private Mono<JsonNode> awaitResult(UUID requestId) {
        return Mono.defer(() -> gpu.status(requestId))
                .filter(status -> isTerminal(status.path("status").asText()))
                .repeatWhenEmpty(Integer.MAX_VALUE, attempts -> attempts.delayElements(POLL_INTERVAL))
                .timeout(properties.gpuTimeout())
                .onErrorMap(TimeoutException.class, error -> new ApiException(
                        HttpStatus.GATEWAY_TIMEOUT, "PROCESSING_TIMEOUT", "La vista previa superó el tiempo de espera."))
                .flatMap(status -> "succeeded".equals(status.path("status").asText())
                        ? Mono.just(status)
                        : discard(requestId).then(Mono.error(failure(status))));
    }

    private ApiException failure(JsonNode status) {
        var code = status.path("error_code").asText("GPU_EXECUTION_FAILED");
        // Una foto sin rostro es un problema de la entrada, no del servicio.
        var http = "NO_FACE_DETECTED".equals(code) ? HttpStatus.UNPROCESSABLE_ENTITY : HttpStatus.BAD_GATEWAY;
        return new ApiException(http, code, status.path("error_message").asText("El procesamiento GPU falló."));
    }

    /** El temporal también caduca por TTL, así que un fallo al borrarlo no invalida la vista previa. */
    private Mono<Void> discard(UUID requestId) {
        return gpu.discard(requestId).onErrorResume(error -> {
            LOGGER.warn("preview.cleanup_failed requestId={} cause={}", requestId, error.toString());
            return Mono.empty();
        });
    }

    private Preview toPreview(UUID requestId, JsonNode status, byte[] png) {
        var metrics = status.path("metrics");
        return new Preview(requestId, png, metrics.path("gpu_time_ms").asDouble(),
                metrics.path("threads_launched").asLong(), metrics.path("width").asInt(), metrics.path("height").asInt());
    }

    private boolean isTerminal(String state) {
        return "succeeded".equals(state) || "failed".equals(state) || "rejected".equals(state);
    }

    private Map<String, Object> parse(String raw) {
        if (raw == null || raw.isBlank()) return Map.of();
        try {
            return mapper.readValue(raw, MAP);
        } catch (JsonProcessingException error) {
            throw new ApiException(HttpStatus.UNPROCESSABLE_ENTITY, "INVALID_FILTER_PARAMETERS", "parameters debe ser JSON válido.");
        }
    }

    private String json(Object value) {
        try { return mapper.writeValueAsString(value); }
        catch (JsonProcessingException error) { throw new IllegalStateException(error); }
    }
}
