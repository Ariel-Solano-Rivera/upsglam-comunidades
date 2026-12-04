package ec.edu.ups.upsglam.processing;

import java.util.Map;
import java.util.UUID;

public final class ProcessingDtos {
    private ProcessingDtos() {}

    public record ProcessingResponse(
            UUID requestId,
            String status,
            String filter,
            Map<String, Object> parameters,
            String originalUrl,
            String resultUrl,
            Map<String, Object> metrics,
            String errorCode,
            String errorMessage,
            Object createdAt) {}
}
