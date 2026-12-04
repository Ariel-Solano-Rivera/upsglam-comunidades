package ec.edu.ups.upsglam.social;

import ec.edu.ups.upsglam.web.CurrentUser;
import ec.edu.ups.upsglam.social.SocialDtos.CreateCommentRequest;
import jakarta.validation.Valid;
import java.util.Map;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import reactor.core.publisher.Flux;
import reactor.core.publisher.Mono;

@RestController
@RequestMapping("/api/v1")
public class ActivityController {
    private final ActivityService service;

    public ActivityController(ActivityService service) { this.service = service; }

    @GetMapping("/users/{id}/stats")
    Mono<Map<String, Object>> stats(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) { return service.stats(user(jwt), id); }
    @PostMapping("/users/{id}/follow") @ResponseStatus(HttpStatus.NO_CONTENT)
    Mono<Void> follow(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) { return service.follow(user(jwt), id); }
    @DeleteMapping("/users/{id}/follow") @ResponseStatus(HttpStatus.NO_CONTENT)
    Mono<Void> unfollow(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) { return service.unfollow(user(jwt), id); }

    @GetMapping("/invitations")
    Flux<Map<String, Object>> invitations(@AuthenticationPrincipal Jwt jwt) { return service.invitations(user(jwt)); }
    @PostMapping("/invitations/{communityId}/accept") @ResponseStatus(HttpStatus.NO_CONTENT)
    Mono<Void> accept(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID communityId) { return service.acceptInvitation(user(jwt), communityId); }
    @DeleteMapping("/invitations/{communityId}") @ResponseStatus(HttpStatus.NO_CONTENT)
    Mono<Void> reject(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID communityId) { return service.rejectInvitation(user(jwt), communityId); }

    @GetMapping("/notifications")
    Flux<Map<String, Object>> notifications(@AuthenticationPrincipal Jwt jwt) { return service.notifications(user(jwt)); }
    @PostMapping("/notifications/read") @ResponseStatus(HttpStatus.NO_CONTENT)
    Mono<Void> readAll(@AuthenticationPrincipal Jwt jwt) { return service.readNotifications(user(jwt)); }
    @PostMapping("/notifications/{id}/read") @ResponseStatus(HttpStatus.NO_CONTENT)
    Mono<Void> read(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) { return service.readNotification(user(jwt), id); }
    @DeleteMapping("/notifications") @ResponseStatus(HttpStatus.NO_CONTENT)
    Mono<Void> clear(@AuthenticationPrincipal Jwt jwt) { return service.clearNotifications(user(jwt)); }
    @DeleteMapping("/notifications/{id}") @ResponseStatus(HttpStatus.NO_CONTENT)
    Mono<Void> delete(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) { return service.deleteNotification(user(jwt), id); }

    @GetMapping("/conversations")
    Flux<Map<String, Object>> conversations(@AuthenticationPrincipal Jwt jwt) { return service.conversations(user(jwt)); }
    @PostMapping("/conversations/read") @ResponseStatus(HttpStatus.NO_CONTENT)
    Mono<Void> readConversations(@AuthenticationPrincipal Jwt jwt) { return service.readConversations(user(jwt)); }
    @DeleteMapping("/conversations") @ResponseStatus(HttpStatus.NO_CONTENT)
    Mono<Void> clearConversations(@AuthenticationPrincipal Jwt jwt) { return service.clearConversations(user(jwt)); }
    @PostMapping("/conversations/{communityId}/read") @ResponseStatus(HttpStatus.NO_CONTENT)
    Mono<Void> readConversation(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID communityId) { return service.readConversation(user(jwt), communityId); }
    @DeleteMapping("/conversations/{communityId}") @ResponseStatus(HttpStatus.NO_CONTENT)
    Mono<Void> clearConversation(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID communityId) { return service.clearConversation(user(jwt), communityId); }

    @GetMapping("/communities/{id}/messages")
    Flux<Map<String, Object>> messages(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) { return service.messages(user(jwt), id); }
    @PostMapping("/communities/{id}/messages") @ResponseStatus(HttpStatus.CREATED)
    Mono<Map<String, Object>> send(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id, @Valid @RequestBody CreateCommentRequest body) { return service.sendMessage(user(jwt), id, body.body()); }

    private UUID user(Jwt jwt) { return CurrentUser.id(jwt); }
}
