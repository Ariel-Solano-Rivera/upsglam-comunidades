package ec.edu.ups.upsglam.processing;

import ec.edu.ups.upsglam.web.CurrentUser;
import ec.edu.ups.upsglam.processing.ProcessingDtos.ProcessingResponse;
import java.util.List;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.codec.multipart.FilePart;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestPart;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import reactor.core.publisher.Mono;

@RestController
@RequestMapping("/api/v1")
public class ProcessingController {
    private final ProcessingService service;
    private final FilterCatalog catalog;

    public ProcessingController(ProcessingService service, FilterCatalog catalog) {
        this.service = service;
        this.catalog = catalog;
    }

    @GetMapping("/filters")
    List<FilterCatalog.FilterDefinition> filters() { return catalog.all(); }

    @PostMapping(path = "/processing-requests", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    @ResponseStatus(HttpStatus.ACCEPTED)
    Mono<ProcessingResponse> create(
            @AuthenticationPrincipal Jwt jwt,
            @RequestPart("file") FilePart file,
            @RequestPart("filter") String filter,
            @RequestPart(value = "parameters", required = false) String parameters) {
        return service.create(CurrentUser.id(jwt), file, filter, parameters);
    }

    @GetMapping("/processing-requests/{id}")
    Mono<ProcessingResponse> get(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
        return service.get(CurrentUser.id(jwt), id);
    }

    @GetMapping("/processing-requests")
    reactor.core.publisher.Flux<ProcessingResponse> history(@AuthenticationPrincipal Jwt jwt) {
        return service.history(CurrentUser.id(jwt));
    }

    @PostMapping("/processing-requests/{id}/retry")
    @ResponseStatus(HttpStatus.ACCEPTED)
    Mono<ProcessingResponse> retry(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
        return service.retry(CurrentUser.id(jwt), id);
    }
}
