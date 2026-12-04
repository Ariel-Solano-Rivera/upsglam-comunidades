package ec.edu.ups.upsglam.processing;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import ec.edu.ups.upsglam.config.AppProperties;
import ec.edu.ups.upsglam.infrastructure.GpuClient;
import ec.edu.ups.upsglam.infrastructure.SupabaseClient;
import ec.edu.ups.upsglam.processing.ProcessingDtos.ProcessingResponse;
import ec.edu.ups.upsglam.web.ApiException;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import java.time.Instant;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.http.codec.multipart.FilePart;
import org.springframework.stereotype.Service;
import reactor.core.publisher.Flux;
import reactor.core.publisher.Mono;

@Service
public class ProcessingService {
    private static final Logger LOGGER = LoggerFactory.getLogger(ProcessingService.class);
    private static final TypeReference<Map<String, Object>> MAP = new TypeReference<>() {};
    private final SupabaseClient supabase;
    private final GpuClient gpu;
    private final FilterCatalog catalog;
    private final ObjectMapper mapper;
    private final AppProperties properties;

    public ProcessingService(SupabaseClient supabase, GpuClient gpu, FilterCatalog catalog, ObjectMapper mapper, AppProperties properties) {
        this.supabase = supabase;
        this.gpu = gpu;
        this.catalog = catalog;
        this.mapper = mapper;
        this.properties = properties;
    }

    public Mono<ProcessingResponse> create(UUID userId, FilePart file, String filter, String rawParameters) {
        var parameters = catalog.normalize(filter, parseParameters(rawParameters));
        return ImageUpload.read(file, properties.maxImageBytes())
                .flatMap(image -> submitNew(userId, filter, parameters, image));
    }

    public Mono<ProcessingResponse> retry(UUID userId, UUID sourceRequestId) {
        return ownRow(userId, sourceRequestId).flatMap(source -> {
            var state = String.valueOf(source.get("status"));
            if (!List.of("failed", "rejected").contains(state)) {
                throw new ApiException(HttpStatus.CONFLICT, "RETRY_NOT_ALLOWED", "Solo se pueden reintentar solicitudes fallidas o rechazadas.");
            }
            var originalPath = String.valueOf(source.get("original_path"));
            var filter = String.valueOf(source.get("filter_code"));
            var parameters = catalog.normalize(filter, mapValue(source.get("parameters")));
            return supabase.download("originals", originalPath)
                    .flatMap(bytes -> submitNew(userId, filter, parameters, ImageUpload.of(bytes, properties.maxImageBytes())));
        });
    }

    public Mono<ProcessingResponse> get(UUID userId, UUID requestId) {
        return ownRow(userId, requestId).flatMap(row -> {
            var state = String.valueOf(row.get("status"));
            if (List.of("accepted", "queued", "processing").contains(state)) {
                return synchronizeGpu(row, requestId);
            }
            return metrics(requestId).flatMap(metric -> toResponse(row, metric));
        });
    }

    public Flux<ProcessingResponse> history(UUID userId) {
        return supabase.select("processing_requests", "user_id=eq." + userId + "&select=*&order=created_at.desc&limit=50")
                .flatMapMany(Flux::fromIterable)
                .flatMapSequential(row -> {
                    var requestId = UUID.fromString(String.valueOf(row.get("id")));
                    var state = String.valueOf(row.get("status"));
                    if (List.of("accepted", "queued", "processing").contains(state)) {
                        return synchronizeGpu(row, requestId);
                    }
                    return metrics(requestId).flatMap(metric -> toResponse(row, metric));
                }, 8);
    }

    private Mono<ProcessingResponse> synchronizeGpu(Map<String, Object> row, UUID requestId) {
        return gpu.status(requestId).flatMap(status -> {
            var state = status.path("status").asText();
            if ("succeeded".equals(state)) return finalizeSuccess(row, requestId, status);
            if ("failed".equals(state) || "rejected".equals(state)) {
                var update = new LinkedHashMap<String, Object>();
                update.put("status", state);
                update.put("error_code", status.path("error_code").asText("GPU_EXECUTION_FAILED"));
                update.put("error_message", status.path("error_message").asText("El procesamiento GPU falló."));
                update.put("completed_at", Instant.now().toString());
                // Métricas solo si el kernel llegó a lanzarse; si no, quedan como no disponibles.
                Mono<Map<String, Object>> metric = Mono.empty();
                if (status.path("metrics").isObject()) {
                    var metricRow = new LinkedHashMap<String, Object>(mapper.convertValue(status.path("metrics"), MAP));
                    metricRow.put("request_id", requestId);
                    metric = supabase.upsert("gpu_metrics", "on_conflict=request_id", metricRow).thenReturn(metricRow);
                }
                return metric.map(Optional::of).defaultIfEmpty(Optional.empty())
                        .flatMap(saved -> supabase.update("processing_requests", "id=eq." + requestId, update)
                                .flatMap(updated -> toResponse(updated, saved.orElse(null))));
            }
            if (!state.equals(String.valueOf(row.get("status")))) {
                var update = new LinkedHashMap<String, Object>();
                update.put("status", state);
                if ("processing".equals(state) && row.get("started_at") == null) update.put("started_at", Instant.now().toString());
                return supabase.update("processing_requests", "id=eq." + requestId, update).flatMap(updated -> toResponse(updated, null));
            }
            return toResponse(row, null);
        }).onErrorResume(ApiException.class, error -> {
            if (!"RESOURCE_NOT_FOUND".equals(error.code())) return Mono.error(error);
            var update = Map.<String, Object>of(
                    "status", "failed",
                    "error_code", "GPU_JOB_NOT_FOUND",
                    "error_message", "El servicio GPU perdió el trabajo; utiliza el reintento controlado.",
                    "completed_at", Instant.now().toString());
            return supabase.update("processing_requests", "id=eq." + requestId, update)
                    .flatMap(updated -> toResponse(updated, null));
        });
    }

    private Mono<ProcessingResponse> finalizeSuccess(Map<String, Object> row, UUID requestId, JsonNode gpuStatus) {
        if (row.get("result_path") != null) return metrics(requestId).flatMap(metric -> toResponse(row, metric));
        var userId = String.valueOf(row.get("user_id"));
        var resultPath = userId + "/" + requestId + "/result.png";
        var metric = mapper.convertValue(gpuStatus.path("metrics"), MAP);
        var metricRow = new LinkedHashMap<String, Object>(metric);
        metricRow.put("request_id", requestId);
        return gpu.result(requestId)
                .flatMap(bytes -> supabase.uploadIdempotent("results", resultPath, bytes, "image/png"))
                .then(supabase.upsert("gpu_metrics", "on_conflict=request_id", metricRow))
                .then(supabase.update("processing_requests", "id=eq." + requestId,
                        Map.of("status", "succeeded", "result_path", resultPath, "completed_at", Instant.now().toString())))
                .flatMap(updated -> toResponse(updated, metricRow));
    }

    private Mono<ProcessingResponse> submitNew(
            UUID userId, String filter, Map<String, Object> parameters, ImageUpload image) {
        var requestId = UUID.randomUUID();
        var originalPath = userId + "/" + requestId + "/" + image.filename();
        var record = new LinkedHashMap<String, Object>();
        record.put("id", requestId);
        record.put("user_id", userId);
        record.put("filter_code", filter);
        record.put("original_path", originalPath);
        record.put("parameters", parameters);
        record.put("status", "accepted");
        LOGGER.info("processing.accepted requestId={} filter={} bytes={}", requestId, filter, image.bytes().length);
        return supabase.upload("originals", originalPath, image.bytes(), image.contentType())
                .then(supabase.insert("processing_requests", record)
                        .onErrorResume(error -> supabase.removeObject("originals", originalPath)
                                .onErrorResume(cleanupError -> Mono.empty())
                                .then(Mono.error(error))))
                .flatMap(row -> dispatch(requestId, userId, filter, parameters, image));
    }

    private Mono<ProcessingResponse> dispatch(
            UUID requestId, UUID userId, String filter, Map<String, Object> parameters, ImageUpload image) {
        return gpu.enqueue(requestId, userId, filter, json(parameters), image.bytes(), image.filename(), image.contentType())
                .then(supabase.update("processing_requests", "id=eq." + requestId, Map.of("status", "queued")))
                .doOnSuccess(ignored -> LOGGER.info("processing.queued requestId={} filter={}", requestId, filter))
                .flatMap(row -> toResponse(row, null))
                .onErrorResume(error -> markDispatchFailure(requestId, error).then(Mono.error(error)));
    }

    private Mono<Map<String, Object>> markDispatchFailure(UUID requestId, Throwable error) {
        var apiError = error instanceof ApiException value ? value : null;
        var code = apiError == null ? "GPU_SERVICE_ERROR" : apiError.code();
        var state = "QUEUE_FULL".equals(code) ? "rejected" : "failed";
        var message = apiError == null ? "No se pudo enviar la solicitud al servicio GPU." : apiError.getMessage();
        var update = Map.<String, Object>of(
                "status", state,
                "error_code", code,
                "error_message", message,
                "completed_at", Instant.now().toString());
        LOGGER.warn("processing.dispatch_failed requestId={} code={}", requestId, code);
        return supabase.update("processing_requests", "id=eq." + requestId, update)
                .onErrorResume(persistenceError -> Mono.empty());
    }

    private Mono<Map<String, Object>> ownRow(UUID userId, UUID requestId) {
        return supabase.select("processing_requests", "id=eq." + requestId + "&user_id=eq." + userId + "&select=*")
                .map(rows -> {
                    if (rows.isEmpty()) throw new ApiException(HttpStatus.NOT_FOUND, "RESOURCE_NOT_FOUND", "Solicitud no encontrada.");
                    return rows.getFirst();
                });
    }

    private Mono<Map<String, Object>> metrics(UUID requestId) {
        return supabase.select("gpu_metrics", "request_id=eq." + requestId + "&select=*")
                .map(rows -> rows.isEmpty() ? Map.of() : rows.getFirst());
    }

    private Mono<ProcessingResponse> toResponse(Map<String, Object> row, Map<String, Object> metric) {
        var originalPath = String.valueOf(row.get("original_path"));
        var resultPath = row.get("result_path") == null ? null : String.valueOf(row.get("result_path"));
        var originalUrl = supabase.signedUrl("originals", originalPath);
        var resultUrl = resultPath == null ? Mono.just("") : supabase.signedUrl("results", resultPath);
        return Mono.zip(originalUrl, resultUrl).map(urls -> new ProcessingResponse(
                UUID.fromString(String.valueOf(row.get("id"))),
                String.valueOf(row.get("status")),
                String.valueOf(row.get("filter_code")),
                mapValue(row.get("parameters")),
                urls.getT1(),
                urls.getT2().isBlank() ? null : urls.getT2(),
                metric == null || metric.isEmpty() ? null : metric,
                nullable(row.get("error_code")),
                nullable(row.get("error_message")),
                row.get("created_at")));
    }

    private Map<String, Object> parseParameters(String raw) {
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
    @SuppressWarnings("unchecked") private Map<String, Object> mapValue(Object value) { return value instanceof Map<?, ?> ? (Map<String, Object>) value : Map.of(); }
    private String nullable(Object value) { return value == null ? null : String.valueOf(value); }
}
