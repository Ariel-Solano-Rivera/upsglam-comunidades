package ec.edu.ups.upsglam.infrastructure;

import com.fasterxml.jackson.databind.JsonNode;
import ec.edu.ups.upsglam.config.AppProperties;
import ec.edu.ups.upsglam.web.ApiException;
import java.util.Map;
import java.util.UUID;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.core.io.ByteArrayResource;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.client.MultipartBodyBuilder;
import org.springframework.stereotype.Component;
import org.springframework.web.reactive.function.BodyInserters;
import org.springframework.web.reactive.function.client.WebClient;
import org.springframework.web.reactive.function.client.ClientResponse;
import reactor.core.publisher.Mono;

@Component
public class GpuClient {
    private final WebClient webClient;
    private final AppProperties properties;

    public GpuClient(@Qualifier("gpuWebClient") WebClient webClient, AppProperties properties) {
        this.webClient = webClient;
        this.properties = properties;
    }

    public Mono<JsonNode> enqueue(UUID requestId, UUID userId, String filter, String parameters, byte[] image, String filename, String contentType) {
        var parts = new MultipartBodyBuilder();
        parts.part("requestId", requestId.toString());
        parts.part("userId", userId.toString());
        parts.part("filter", filter);
        parts.part("parameters", parameters);
        parts.part("image", new NamedResource(image, filename))
                .contentType(MediaType.parseMediaType(contentType));
        return webClient.post().uri("/v1/jobs")
                .header("X-Internal-Token", properties.gpuInternalToken())
                .contentType(MediaType.MULTIPART_FORM_DATA)
                .body(BodyInserters.fromMultipartData(parts.build()))
                .retrieve().onStatus(status -> status.isError(), this::gpuError)
                .bodyToMono(JsonNode.class);
    }

    public Mono<JsonNode> status(UUID requestId) {
        return webClient.get().uri("/v1/jobs/{id}", requestId)
                .header("X-Internal-Token", properties.gpuInternalToken())
                .retrieve().onStatus(status -> status.isError(), this::gpuError)
                .bodyToMono(JsonNode.class);
    }

    public Mono<byte[]> result(UUID requestId) {
        return webClient.get().uri("/v1/jobs/{id}/result", requestId)
                .header("X-Internal-Token", properties.gpuInternalToken())
                .retrieve().onStatus(status -> status.isError(), this::gpuError)
                .bodyToMono(byte[].class);
    }

    public Mono<Void> discard(UUID requestId) {
        return webClient.delete().uri("/v1/jobs/{id}", requestId)
                .header("X-Internal-Token", properties.gpuInternalToken())
                .retrieve().onStatus(status -> status.isError(), this::gpuError)
                .bodyToMono(Void.class);
    }

    private Mono<? extends Throwable> gpuError(ClientResponse response) {
        var status = response.statusCode().value();
        return response.bodyToMono(JsonNode.class).defaultIfEmpty(com.fasterxml.jackson.databind.node.NullNode.getInstance())
                .map(body -> {
                    var detail = body.path("detail");
                    var code = detail.path("code").asText(status == 429 ? "QUEUE_FULL" : "GPU_SERVICE_ERROR");
                    var message = detail.path("message").asText("El servicio GPU no pudo completar la operación.");
                    var resolved = switch (status) {
                        case 409 -> HttpStatus.CONFLICT;
                        case 422 -> HttpStatus.UNPROCESSABLE_ENTITY;
                        case 429 -> HttpStatus.TOO_MANY_REQUESTS;
                        case 503 -> HttpStatus.SERVICE_UNAVAILABLE;
                        default -> HttpStatus.BAD_GATEWAY;
                    };
                    return new ApiException(resolved, code, message);
                });
    }

    private static final class NamedResource extends ByteArrayResource {
        private final String filename;
        private NamedResource(byte[] bytes, String filename) { super(bytes); this.filename = filename; }
        @Override public String getFilename() { return filename; }
    }
}
