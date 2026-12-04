package ec.edu.ups.upsglam.web;

import java.time.Instant;
import java.util.Map;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.support.WebExchangeBindException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.server.ServerWebExchange;
import org.springframework.web.server.ServerWebInputException;
import org.springframework.core.io.buffer.DataBufferLimitException;
import org.springframework.web.reactive.function.client.WebClientRequestException;

@RestControllerAdvice
public class ApiErrorHandler {
    private static final Logger LOGGER = LoggerFactory.getLogger(ApiErrorHandler.class);

    @ExceptionHandler(ApiException.class)
    ResponseEntity<Map<String, Object>> api(ApiException error, ServerWebExchange exchange) {
        return response(error.status(), error.code(), error.getMessage(), error.details(), exchange);
    }

    @ExceptionHandler(WebExchangeBindException.class)
    ResponseEntity<Map<String, Object>> validation(WebExchangeBindException error, ServerWebExchange exchange) {
        var fields = error.getFieldErrors().stream().collect(
                java.util.stream.Collectors.toMap(e -> e.getField(), e -> e.getDefaultMessage(), (a, b) -> a));
        return response(HttpStatus.UNPROCESSABLE_ENTITY, "INVALID_REQUEST", "La solicitud contiene campos inválidos.", fields, exchange);
    }

    @ExceptionHandler(DataBufferLimitException.class)
    ResponseEntity<Map<String, Object>> tooLarge(DataBufferLimitException error, ServerWebExchange exchange) {
        return response(HttpStatus.PAYLOAD_TOO_LARGE, "IMAGE_TOO_LARGE", "La carga supera el límite configurado.", Map.of(), exchange);
    }

    @ExceptionHandler(ServerWebInputException.class)
    ResponseEntity<Map<String, Object>> malformed(ServerWebInputException error, ServerWebExchange exchange) {
        return response(HttpStatus.UNPROCESSABLE_ENTITY, "INVALID_REQUEST", "La solicitud no tiene el formato esperado.", Map.of(), exchange);
    }

    @ExceptionHandler(WebClientRequestException.class)
    ResponseEntity<Map<String, Object>> upstream(WebClientRequestException error, ServerWebExchange exchange) {
        return response(HttpStatus.BAD_GATEWAY, "UPSTREAM_UNAVAILABLE", "Un servicio dependiente no está disponible.", Map.of(), exchange);
    }

    @ExceptionHandler(Exception.class)
    ResponseEntity<Map<String, Object>> unexpected(Exception error, ServerWebExchange exchange) {
        LOGGER.error("api.unexpected path={}", exchange.getRequest().getPath(), error);
        return response(HttpStatus.INTERNAL_SERVER_ERROR, "INTERNAL_ERROR", "Ocurrió un error interno controlado.", Map.of(), exchange);
    }

    private ResponseEntity<Map<String, Object>> response(
            HttpStatus status, String code, String message, Map<String, ?> details, ServerWebExchange exchange) {
        var requestId = exchange.getResponse().getHeaders().getFirst(RequestIdFilter.HEADER);
        return ResponseEntity.status(status).body(Map.of(
                "timestamp", Instant.now().toString(),
                "status", status.value(),
                "code", code,
                "message", message,
                "requestId", requestId == null ? "" : requestId,
                "details", details));
    }
}
