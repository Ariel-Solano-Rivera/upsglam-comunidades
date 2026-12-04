package ec.edu.ups.upsglam.social;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import ec.edu.ups.upsglam.infrastructure.SupabaseClient;
import ec.edu.ups.upsglam.web.ApiException;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import reactor.core.publisher.Mono;
import reactor.test.StepVerifier;

class SocialServiceTest {
    private final SupabaseClient supabase = mock(SupabaseClient.class);
    private final SocialService service = new SocialService(supabase);
    private final UUID userId = UUID.fromString("00000000-0000-4000-8000-000000000001");

    @Test
    void hidesPrivateCommunitiesFromNonMembersEvenWithServiceRoleClient() {
        when(supabase.select(eq("community_directory"), anyString())).thenReturn(Mono.just(List.of(
                Map.of("id", "00000000-0000-4000-8000-000000000010", "name", "Pública", "visibility", "public"),
                Map.of("id", "00000000-0000-4000-8000-000000000020", "name", "Privada", "visibility", "private"))));
        when(supabase.select(eq("community_members"), anyString())).thenReturn(Mono.just(List.of()));

        StepVerifier.create(service.communities(userId, null).collectList())
                .expectNextMatches(rows -> rows.size() == 1
                        && "Pública".equals(rows.getFirst().get("name"))
                        && Boolean.FALSE.equals(rows.getFirst().get("is_joined")))
                .verifyComplete();
    }

    @Test
    void allowsPrivateCommunityToActiveMember() {
        var communityId = "00000000-0000-4000-8000-000000000020";
        when(supabase.select(eq("community_directory"), anyString())).thenReturn(Mono.just(List.of(
                Map.of("id", communityId, "name", "Privada", "visibility", "private"))));
        when(supabase.select(eq("community_members"), anyString())).thenReturn(Mono.just(List.of(
                Map.of("community_id", communityId))));

        StepVerifier.create(service.communities(userId, null).single())
                .expectNextMatches(row -> Boolean.TRUE.equals(row.get("is_joined")))
                .verifyComplete();
    }

    @Test
    void rejectsReadingCommentsFromPrivatePostForNonMember() {
        var postId = UUID.fromString("00000000-0000-4000-8000-000000000030");
        when(supabase.select(eq("post_feed"), anyString())).thenReturn(Mono.just(List.of(
                Map.of(
                        "id", postId.toString(),
                        "community_id", "00000000-0000-4000-8000-000000000020",
                        "community_visibility", "private"))));
        when(supabase.select(eq("community_members"), anyString())).thenReturn(Mono.just(List.of()));
        when(supabase.select(eq("comments"), anyString())).thenReturn(Mono.just(List.of()));

        StepVerifier.create(service.comments(userId, postId))
                .expectErrorMatches(error -> error instanceof ApiException api
                        && "RESOURCE_NOT_FOUND".equals(api.code()))
                .verify();
    }

    @Test
    void joiningAgainKeepsOwnerRole() {
        var id = UUID.fromString("00000000-0000-4000-8000-000000000010");
        when(supabase.select(eq("communities"), anyString())).thenReturn(Mono.just(List.of(
                Map.of("id", id.toString(), "visibility", "public"))));
        when(supabase.select(eq("community_members"), anyString())).thenReturn(Mono.just(List.of(
                Map.of("role", "owner", "status", "active"))));

        StepVerifier.create(service.join(userId, id))
                .expectNextMatches(row -> "owner".equals(row.get("role")))
                .verifyComplete();
        verify(supabase, never()).upsert(anyString(), anyString(), any());
    }

    @Test
    void cannotSelfJoinPrivateCommunity() {
        var id = UUID.fromString("00000000-0000-4000-8000-000000000020");
        when(supabase.select(eq("communities"), anyString())).thenReturn(Mono.just(List.of(
                Map.of("id", id.toString(), "visibility", "private"))));
        when(supabase.select(eq("community_members"), anyString())).thenReturn(Mono.just(List.of()));

        StepVerifier.create(service.join(userId, id))
                .expectErrorMatches(error -> error instanceof ApiException api && "RESOURCE_NOT_FOUND".equals(api.code()))
                .verify();
        verify(supabase, never()).upsert(anyString(), anyString(), any());
    }

    @Test
    void ownerCannotLeaveOwnGroup() {
        var id = UUID.fromString("00000000-0000-4000-8000-000000000010");
        when(supabase.select(eq("community_members"), anyString())).thenReturn(Mono.just(List.of(Map.of("role", "owner"))));

        StepVerifier.create(service.leave(userId, id))
                .expectErrorMatches(error -> error instanceof ApiException api && "OWNER_CANNOT_LEAVE".equals(api.code()))
                .verify();
    }
}
