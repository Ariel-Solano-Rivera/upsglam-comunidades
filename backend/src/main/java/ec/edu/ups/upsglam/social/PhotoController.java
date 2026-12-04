package ec.edu.ups.upsglam.social;

import ec.edu.ups.upsglam.web.CurrentUser;
import java.util.Map;
import java.util.UUID;
import org.springframework.http.MediaType;
import org.springframework.http.codec.multipart.FilePart;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestPart;
import org.springframework.web.bind.annotation.RestController;
import reactor.core.publisher.Mono;

@RestController
@RequestMapping("/api/v1")
public class PhotoController {
    private final PhotoService service;

    public PhotoController(PhotoService service) { this.service = service; }

    @PostMapping(path = "/me/avatar", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    Mono<Map<String, Object>> setAvatar(@AuthenticationPrincipal Jwt jwt, @RequestPart("file") FilePart file) { return service.setProfilePhoto(user(jwt), file); }
    @DeleteMapping("/me/avatar")
    Mono<Map<String, Object>> removeAvatar(@AuthenticationPrincipal Jwt jwt) { return service.removeProfilePhoto(user(jwt)); }

    @PostMapping(path = "/communities/{id}/avatar", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    Mono<Map<String, Object>> setGroupAvatar(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id, @RequestPart("file") FilePart file) { return service.setCommunityPhoto(user(jwt), id, false, file); }
    @DeleteMapping("/communities/{id}/avatar")
    Mono<Map<String, Object>> removeGroupAvatar(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) { return service.removeCommunityPhoto(user(jwt), id, false); }
    @PostMapping(path = "/communities/{id}/cover", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    Mono<Map<String, Object>> setCover(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id, @RequestPart("file") FilePart file) { return service.setCommunityPhoto(user(jwt), id, true, file); }
    @DeleteMapping("/communities/{id}/cover")
    Mono<Map<String, Object>> removeCover(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) { return service.removeCommunityPhoto(user(jwt), id, true); }

    private UUID user(Jwt jwt) { return CurrentUser.id(jwt); }
}
