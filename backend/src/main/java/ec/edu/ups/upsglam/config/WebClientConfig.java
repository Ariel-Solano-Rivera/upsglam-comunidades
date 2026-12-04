package ec.edu.ups.upsglam.config;

import io.netty.channel.ChannelOption;
import java.time.Duration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.client.reactive.ReactorClientHttpConnector;
import org.springframework.web.reactive.function.client.WebClient;
import reactor.netty.http.client.HttpClient;

@Configuration
public class WebClientConfig {
    /**
     * WebClient limita a 256 KiB por defecto las respuestas en memoria. Un resultado PNG sin
     * pérdida lo supera aunque el original sea pequeño, por lo que se deriva del máximo de carga.
     */
    private static final int RESULT_EXPANSION_FACTOR = 5;

    @Bean("supabaseWebClient")
    WebClient supabaseWebClient(AppProperties properties) {
        return WebClient.builder()
                .baseUrl(properties.supabaseUrl().toString())
                .codecs(codecs -> codecs.defaultCodecs().maxInMemorySize(maxResponseBytes(properties)))
                .clientConnector(connector(properties.gpuTimeout()))
                .build();
    }

    @Bean("gpuWebClient")
    WebClient gpuWebClient(AppProperties properties) {
        return WebClient.builder()
                .baseUrl(properties.gpuServiceBaseUrl().toString())
                .codecs(codecs -> codecs.defaultCodecs().maxInMemorySize(maxResponseBytes(properties)))
                .clientConnector(connector(properties.gpuTimeout()))
                .build();
    }

    private int maxResponseBytes(AppProperties properties) {
        return (int) Math.min(properties.maxImageBytes() * RESULT_EXPANSION_FACTOR, Integer.MAX_VALUE);
    }

    private ReactorClientHttpConnector connector(Duration timeout) {
        var client = HttpClient.create()
                .option(ChannelOption.CONNECT_TIMEOUT_MILLIS, 5_000)
                .responseTimeout(timeout);
        return new ReactorClientHttpConnector(client);
    }
}
