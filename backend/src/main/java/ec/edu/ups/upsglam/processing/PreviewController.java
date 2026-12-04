package ec.edu.ups.upsglam.processing;

import ec.edu.ups.upsglam.web.CurrentUser;
import java.util.UUID;
import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.http.codec.multipart.FilePart;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestPart;
import org.springframework.web.bind.annotation.RestController;
import reactor.core.publisher.Mono;

@RestController
@RequestMapping("/api/v1/previews")
public class PreviewController {
    private final PreviewService service;

    public PreviewController(PreviewService service) {
        this.service = service;
    }

    @PostMapping(consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    Mono<ResponseEntity<byte[]>> create(
            @AuthenticationPrincipal Jwt jwt,
            @RequestPart("file") FilePart file,
            @RequestPart("filter") String filter,
            @RequestPart(value = "parameters", required = false) String parameters) {
        var userId = jwt == null ? null : CurrentUser.id(jwt);
        return service.render(userId, file, filter, parameters).map(preview -> ResponseEntity.ok()
                .contentType(MediaType.IMAGE_PNG)
                .cacheControl(CacheControl.noStore())
                .header("X-Gpu-Request-Id", preview.requestId().toString())
                .header("X-Gpu-Time-Ms", Double.toString(preview.gpuTimeMs()))
                .header("X-Gpu-Threads", Long.toString(preview.threads()))
                .header("X-Image-Size", preview.width() + "x" + preview.height())
                .body(preview.png()));
    }
}
