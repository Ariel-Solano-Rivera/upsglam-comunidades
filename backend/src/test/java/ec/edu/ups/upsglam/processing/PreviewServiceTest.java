package ec.edu.ups.upsglam.processing;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import ec.edu.ups.upsglam.config.AppProperties;
import ec.edu.ups.upsglam.infrastructure.GpuClient;
import ec.edu.ups.upsglam.web.ApiException;
import java.net.URI;
import java.time.Duration;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.springframework.core.io.buffer.DefaultDataBufferFactory;
import org.springframework.http.codec.multipart.FilePart;
import reactor.core.publisher.Flux;
import reactor.core.publisher.Mono;
import reactor.test.StepVerifier;

class PreviewServiceTest {
    private static final byte[] JPEG = {(byte) 0xFF, (byte) 0xD8, (byte) 0xFF, 0x00};
    private final ObjectMapper mapper = new ObjectMapper();
    private final GpuClient gpu = mock(GpuClient.class);

    @Test
    void waitsForTheGpuAndReturnsItsImageAndMetrics() throws Exception {
        gpuAccepts();
        var processing = node("{\"status\":\"processing\"}");
        var succeeded = node("{\"status\":\"succeeded\",\"metrics\":{\"gpu_time_ms\":0.5,\"threads_launched\":256,\"width\":4,\"height\":3}}");
        when(gpu.status(any())).thenReturn(Mono.just(processing), Mono.just(succeeded));
        when(gpu.result(any())).thenReturn(Mono.just(new byte[]{9}));

        StepVerifier.create(service(true, 1024).render(null, file(JPEG), "ups_prism", null))
                .assertNext(preview -> {
                    assertThat(preview.png()).containsExactly(9);
                    assertThat(preview.gpuTimeMs()).isEqualTo(0.5);
                    assertThat(preview.threads()).isEqualTo(256);
                    assertThat(preview.width()).isEqualTo(4);
                })
                .verifyComplete();
        verify(gpu).discard(any());
    }

    @Test
    void propagatesGpuFailureInsteadOfReturningAnImage() throws Exception {
        gpuAccepts();
        var failed = node("{\"status\":\"failed\",\"error_code\":\"GPU_EXECUTION_FAILED\",\"error_message\":\"sin memoria\"}");
        when(gpu.status(any())).thenReturn(Mono.just(failed));

        StepVerifier.create(service(true, 1024).render(null, file(JPEG), "mean", "{\"radius\":2}"))
                .expectErrorMatches(error -> hasCode(error, "GPU_EXECUTION_FAILED"))
                .verify();
        verify(gpu, never()).result(any());
    }

    @Test
    void reportsAMissingFaceAsAnInputError() throws Exception {
        gpuAccepts();
        var failed = node("{\"status\":\"failed\",\"error_code\":\"NO_FACE_DETECTED\",\"error_message\":\"sin rostro\"}");
        when(gpu.status(any())).thenReturn(Mono.just(failed));

        StepVerifier.create(service(true, 1024).render(null, file(JPEG), "valdok", null))
                .expectErrorMatches(error -> hasCode(error, "NO_FACE_DETECTED")
                        && ((ApiException) error).status().value() == 422)
                .verify();
    }

    @Test
    void rejectsGuestsUnlessExplicitlyEnabled() {
        StepVerifier.create(service(false, 1024).render(null, file(JPEG), "mean", null))
                .expectErrorMatches(error -> hasCode(error, "AUTH_REQUIRED"))
                .verify();
        verify(gpu, never()).enqueue(any(), any(), anyString(), anyString(), any(), anyString(), anyString());
    }

    @Test
    void rejectsFilesWhoseSignatureIsNotAnImage() {
        StepVerifier.create(service(true, 1024).render(null, file("hola".getBytes()), "mean", null))
                .expectErrorMatches(error -> hasCode(error, "INVALID_FILE"))
                .verify();
    }

    @Test
    void rejectsFilesOverTheConfiguredLimit() {
        StepVerifier.create(service(true, 3).render(null, file(JPEG), "mean", null))
                .expectErrorMatches(error -> hasCode(error, "IMAGE_TOO_LARGE"))
                .verify();
    }

    private void gpuAccepts() throws Exception {
        when(gpu.enqueue(any(), eq(PreviewService.GUEST_ID), anyString(), anyString(), any(), anyString(), anyString()))
                .thenReturn(Mono.just(node("{\"status\":\"queued\"}")));
        when(gpu.discard(any())).thenReturn(Mono.empty());
    }

    private PreviewService service(boolean guests, long maxBytes) {
        var uri = URI.create("http://test");
        var properties = new AppProperties(uri, "key", uri, "x".repeat(32), Duration.ofSeconds(5), maxBytes, List.of("*"), guests);
        return new PreviewService(gpu, new FilterCatalog(), mapper, properties);
    }

    private FilePart file(byte[] content) {
        var part = mock(FilePart.class);
        when(part.content()).thenReturn(Flux.just(DefaultDataBufferFactory.sharedInstance.wrap(content)));
        return part;
    }

    private JsonNode node(String json) throws Exception { return mapper.readTree(json); }

    private boolean hasCode(Throwable error, String code) {
        return error instanceof ApiException api && code.equals(api.code());
    }
}
