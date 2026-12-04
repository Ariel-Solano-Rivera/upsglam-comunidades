package ec.edu.ups.upsglam.infrastructure;

import static org.assertj.core.api.Assertions.assertThat;

import ec.edu.ups.upsglam.config.AppProperties;
import ec.edu.ups.upsglam.config.WebClientConfig;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.web.reactive.function.client.WebClient;
import reactor.core.publisher.Mono;
import reactor.netty.DisposableServer;
import reactor.netty.http.server.HttpServer;
import reactor.test.StepVerifier;

class GpuClientTest {
    private DisposableServer server;

    @AfterEach
    void stop() {
        if (server != null) server.disposeNow();
    }

    @Test
    void sendsTheImageAsAFilePartWithFilename() {
        var body = new AtomicReference<String>();
        server = HttpServer.create().port(0).route(routes -> routes.post("/v1/jobs", (request, response) ->
                request.receive().aggregate().asString(StandardCharsets.ISO_8859_1).doOnNext(body::set)
                        .then(response.status(202).header("Content-Type", "application/json")
                                .sendString(Mono.just("{\"status\":\"queued\"}")).then()))).bindNow();

        StepVerifier.create(client().enqueue(UUID.randomUUID(), UUID.randomUUID(), "mean", "{}",
                        new byte[]{1, 2, 3}, "original.jpg", "image/jpeg"))
                .expectNextCount(1)
                .verifyComplete();

        // Sin filename FastAPI interpreta la parte como texto y responde 422.
        assertThat(body.get()).contains("name=\"image\"").contains("filename=\"original.jpg\"").contains("image/jpeg");
    }

    @Test
    void downloadsResultsLargerThanTheDefaultWebClientBuffer() {
        var large = new byte[1024 * 1024];
        server = HttpServer.create().port(0).route(routes -> routes.get("/v1/jobs/{id}/result", (request, response) ->
                response.header("Content-Type", "image/png").sendByteArray(Mono.just(large)))).bindNow();

        StepVerifier.create(client().result(UUID.randomUUID()))
                .expectNextMatches(bytes -> bytes.length == large.length)
                .verifyComplete();
    }

    private GpuClient client() {
        var uri = URI.create("http://127.0.0.1:" + server.port());
        var properties = new AppProperties(uri, "key", uri, "x".repeat(32), Duration.ofSeconds(5), 10_485_760, List.of("*"), false);
        WebClient webClient = ReflectionTestUtils.invokeMethod(new WebClientConfig(), "gpuWebClient", properties);
        return new GpuClient(webClient, properties);
    }
}
