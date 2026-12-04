package ec.edu.ups.upsglam.config;

import java.net.URI;
import java.time.Duration;
import java.util.List;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Positive;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

@ConfigurationProperties("upsglam")
@Validated
public record AppProperties(
        @NotNull URI supabaseUrl,
        @NotBlank String supabaseServiceRoleKey,
        @NotNull URI gpuServiceBaseUrl,
        @NotBlank @jakarta.validation.constraints.Size(min = 32) String gpuInternalToken,
        @NotNull Duration gpuTimeout,
        @Positive long maxImageBytes,
        @NotEmpty List<String> allowedOrigins,
        boolean guestPreviewEnabled) {
}
