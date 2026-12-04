package ec.edu.ups.upsglam.social;

import ec.edu.ups.upsglam.web.CurrentUser;
import ec.edu.ups.upsglam.social.SocialDtos.AddMemberRequest;
import ec.edu.ups.upsglam.social.SocialDtos.CreateCommentRequest;
import ec.edu.ups.upsglam.social.SocialDtos.CreateCommunityRequest;
import ec.edu.ups.upsglam.social.SocialDtos.CreatePostRequest;
import ec.edu.ups.upsglam.social.SocialDtos.UpdateCommunityRequest;
import ec.edu.ups.upsglam.social.SocialDtos.UpdateMemberRequest;
import ec.edu.ups.upsglam.social.SocialDtos.UpdatePostRequest;
import ec.edu.ups.upsglam.social.SocialDtos.UpdateProfileRequest;
import jakarta.validation.Valid;
import java.util.Map;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import reactor.core.publisher.Flux;
import reactor.core.publisher.Mono;

@RestController
@RequestMapping("/api/v1")
public class SocialController {
    private final SocialService service;
    private final CommunityAdminService admin;

    public SocialController(SocialService service, CommunityAdminService admin) {
        this.service = service;
        this.admin = admin;
    }

    @GetMapping("/me") Mono<Map<String, Object>> me(@AuthenticationPrincipal Jwt jwt) { return service.me(user(jwt)); }
    @PatchMapping("/me") Mono<Map<String, Object>> updateMe(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody UpdateProfileRequest body) { return service.updateMe(user(jwt), body); }

    @GetMapping("/communities") Flux<Map<String, Object>> communities(@AuthenticationPrincipal Jwt jwt, @RequestParam(required = false) String search) { return service.communities(user(jwt), search); }
    @GetMapping("/communities/{id}") Mono<Map<String, Object>> community(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) { return service.community(user(jwt), id); }
    @PostMapping("/communities/{id}/memberships") @ResponseStatus(HttpStatus.CREATED)
    Mono<Map<String, Object>> join(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) { return service.join(user(jwt), id); }
    @DeleteMapping("/communities/{id}/memberships/me") @ResponseStatus(HttpStatus.NO_CONTENT)
    Mono<Void> leave(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) { return service.leave(user(jwt), id); }
    @PostMapping("/communities") @ResponseStatus(HttpStatus.CREATED)
    Mono<Map<String, Object>> createCommunity(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody CreateCommunityRequest body) { return admin.create(user(jwt), body); }
    @PatchMapping("/communities/{id}")
    Mono<Map<String, Object>> updateCommunity(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id, @Valid @RequestBody UpdateCommunityRequest body) { return admin.update(user(jwt), id, body); }
    @DeleteMapping("/communities/{id}") @ResponseStatus(HttpStatus.NO_CONTENT)
    Mono<Void> deleteCommunity(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) { return admin.delete(user(jwt), id); }

    @GetMapping("/communities/{id}/members")
    Flux<Map<String, Object>> members(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) { return admin.members(user(jwt), id); }
    @PostMapping("/communities/{id}/members") @ResponseStatus(HttpStatus.CREATED)
    Mono<Map<String, Object>> inviteMember(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id, @Valid @RequestBody AddMemberRequest body) { return admin.invite(user(jwt), id, body.userId()); }
    @PatchMapping("/communities/{id}/members/{memberId}")
    Mono<Map<String, Object>> updateMember(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id, @PathVariable UUID memberId, @Valid @RequestBody UpdateMemberRequest body) { return admin.setRole(user(jwt), id, memberId, body.role()); }
    @DeleteMapping("/communities/{id}/members/{memberId}") @ResponseStatus(HttpStatus.NO_CONTENT)
    Mono<Void> removeMember(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id, @PathVariable UUID memberId) { return admin.removeMember(user(jwt), id, memberId); }

    @GetMapping("/users") Flux<Map<String, Object>> users(@RequestParam(required = false) String search) { return service.searchUsers(search); }
    @GetMapping("/users/{id}") Mono<Map<String, Object>> profile(@PathVariable UUID id) { return service.user(id); }
    @GetMapping("/users/{id}/posts") Flux<Map<String, Object>> userPosts(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) { return service.userPosts(user(jwt), id); }

    @GetMapping("/communities/{id}/posts") Flux<Map<String, Object>> communityPosts(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) { return service.feed(user(jwt), id); }

    @GetMapping("/feed") Flux<Map<String, Object>> feed(@AuthenticationPrincipal Jwt jwt) { return service.feed(user(jwt), null); }
    @PostMapping("/posts") @ResponseStatus(HttpStatus.CREATED)
    Mono<Map<String, Object>> createPost(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody CreatePostRequest body) { return service.createPost(user(jwt), body); }
    @PatchMapping("/posts/{id}") Mono<Map<String, Object>> updatePost(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id, @Valid @RequestBody UpdatePostRequest body) { return service.updatePost(user(jwt), id, body); }
    @DeleteMapping("/posts/{id}") @ResponseStatus(HttpStatus.NO_CONTENT)
    Mono<Void> deletePost(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) { return service.deletePost(user(jwt), id); }

    @PostMapping("/posts/{id}/likes") @ResponseStatus(HttpStatus.CREATED)
    Mono<Map<String, Object>> like(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) { return service.like(user(jwt), id); }
    @DeleteMapping("/posts/{id}/likes/me") @ResponseStatus(HttpStatus.NO_CONTENT)
    Mono<Void> unlike(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) { return service.unlike(user(jwt), id); }
    @GetMapping("/posts/{id}/comments") Flux<Map<String, Object>> comments(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) { return service.comments(user(jwt), id); }
    @PostMapping("/posts/{id}/comments") @ResponseStatus(HttpStatus.CREATED)
    Mono<Map<String, Object>> comment(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id, @Valid @RequestBody CreateCommentRequest body) { return service.comment(user(jwt), id, body); }
    @DeleteMapping("/comments/{id}") @ResponseStatus(HttpStatus.NO_CONTENT)
    Mono<Void> deleteComment(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) { return service.deleteComment(user(jwt), id); }

    private UUID user(Jwt jwt) { return CurrentUser.id(jwt); }
}
