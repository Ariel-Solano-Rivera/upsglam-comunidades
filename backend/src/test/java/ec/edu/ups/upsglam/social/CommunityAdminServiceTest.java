package ec.edu.ups.upsglam.social;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.contains;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import ec.edu.ups.upsglam.infrastructure.SupabaseClient;
import ec.edu.ups.upsglam.social.SocialDtos.CreateCommunityRequest;
import ec.edu.ups.upsglam.social.SocialDtos.UpdateCommunityRequest;
import ec.edu.ups.upsglam.web.ApiException;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import reactor.core.publisher.Mono;
import reactor.test.StepVerifier;

class CommunityAdminServiceTest {
    private final SupabaseClient supabase = mock(SupabaseClient.class);
    private final SocialService social = new SocialService(supabase);
    private final CommunityAdminService service = new CommunityAdminService(supabase, social);
    private final UUID user = UUID.fromString("00000000-0000-4000-8000-000000000001");
    private final UUID other = UUID.fromString("00000000-0000-4000-8000-000000000002");
    private final UUID group = UUID.fromString("00000000-0000-4000-8000-000000000010");

    @Test
    void createsGroupWithoutApprovalAndReturnsCreatorAsOwner() {
        when(supabase.select(eq("communities"), anyString())).thenReturn(Mono.just(List.of()));
        when(supabase.insert(eq("communities"), any())).thenReturn(Mono.just(Map.of("id", group.toString())));
        when(supabase.select(eq("community_directory"), anyString())).thenReturn(Mono.just(List.of(
                Map.of("id", group.toString(), "name", "Robótica Ñandú", "visibility", "public"))));
        role(user, "owner");

        StepVerifier.create(service.create(user, new CreateCommunityRequest("  Robótica Ñandú ", null, null, null)))
                .expectNextMatches(row -> "owner".equals(row.get("my_role")) && Boolean.TRUE.equals(row.get("is_joined")))
                .verifyComplete();

        assertThat(insertedCommunity()).isEqualTo(Map.of(
                "name", "Robótica Ñandú", "description", "", "category", "General",
                "visibility", "public", "owner_id", user, "slug", "robotica-nandu"));
    }

    @Test
    void repeatedNameGetsAnotherSlug() {
        when(supabase.select(eq("communities"), anyString())).thenReturn(Mono.just(List.of(Map.of("id", "x"))));
        when(supabase.insert(eq("communities"), any())).thenReturn(Mono.error(new IllegalStateException("fin")));

        StepVerifier.create(service.create(user, new CreateCommunityRequest("Ajedrez", null, null, null))).verifyError();

        assertThat(String.valueOf(insertedCommunity().get("slug"))).matches("ajedrez-[0-9a-f]{6}");
    }

    @Test
    void slugAlwaysSatisfiesDatabaseCheck() {
        for (var name : List.of("¡¡¡!!!", "日本語", "A-b", "x".repeat(100), "Añ " + "palabra ".repeat(11))) {
            assertThat(CommunityAdminService.slug(name)).matches("^[a-z0-9-]{3,60}$").doesNotEndWith("-");
        }
    }

    @Test
    void rejectsBlankPaddedName() {
        assertThatThrownBy(() -> service.create(user, new CreateCommunityRequest("a   ", null, null, null)))
                .isInstanceOf(ApiException.class);
    }

    @Test
    void commonMemberCannotEditGroup() {
        role(user, "member");
        StepVerifier.create(service.update(user, group, new UpdateCommunityRequest("Nuevo", null, null, null)))
                .expectErrorMatches(error -> error instanceof ApiException api && "FORBIDDEN".equals(api.code()))
                .verify();
        verify(supabase, never()).update(anyString(), anyString(), any());
    }

    @Test
    void adminCannotDeleteGroup() {
        role(user, "admin");
        StepVerifier.create(service.delete(user, group))
                .expectErrorMatches(error -> error instanceof ApiException api && "FORBIDDEN".equals(api.code()))
                .verify();
        verify(supabase, never()).delete(anyString(), anyString());
    }

    @Test
    void adminCannotRemoveAnotherAdmin() {
        role(user, "admin");
        role(other, "admin");
        StepVerifier.create(service.removeMember(user, group, other))
                .expectErrorMatches(error -> error instanceof ApiException api && "FORBIDDEN".equals(api.code()))
                .verify();
        verify(supabase, never()).delete(anyString(), anyString());
    }

    @Test
    void nobodyCanRemoveTheOwner() {
        role(user, "admin");
        role(other, "owner");
        StepVerifier.create(service.removeMember(user, group, other))
                .expectErrorMatches(error -> error instanceof ApiException api && "OWNER_IS_FIXED".equals(api.code()))
                .verify();
    }

    @Test
    void ownerPromotesMember() {
        role(user, "owner");
        role(other, "member");
        when(supabase.update(eq("community_members"), anyString(), any())).thenReturn(Mono.just(Map.of("role", "admin")));
        StepVerifier.create(service.setRole(user, group, other, "admin"))
                .expectNextMatches(row -> "admin".equals(row.get("role")))
                .verifyComplete();
    }

    private Map<?, ?> insertedCommunity() {
        var body = ArgumentCaptor.forClass(Object.class);
        verify(supabase).insert(eq("communities"), body.capture());
        return (Map<?, ?>) body.getValue();
    }

    /** Simula el filtrado por usuario y rol que haría PostgREST. */
    private void role(UUID who, String role) {
        when(supabase.select(eq("community_members"), contains("user_id=eq." + who))).thenAnswer(call -> {
            String query = call.getArgument(1);
            var matches = (!query.contains("role=in.(owner,admin)") || !"member".equals(role))
                    && (!query.contains("role=eq.owner") || "owner".equals(role));
            return Mono.just(matches ? List.of(Map.of("community_id", group.toString(), "role", role)) : List.of());
        });
    }
}
