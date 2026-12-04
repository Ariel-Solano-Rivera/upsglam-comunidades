package ec.edu.ups.upsglam.social;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import java.util.UUID;

public final class SocialDtos {
    private SocialDtos() {}

    public record UpdateProfileRequest(
            @Size(min = 2, max = 80) String displayName,
            @Pattern(regexp = "^[a-z0-9._]{3,30}$") String username,
            @Size(max = 300) String bio) {}

    public record CreateCommunityRequest(
            @NotBlank @Size(min = 3, max = 100) String name,
            @Size(max = 1000) String description,
            @Size(min = 2, max = 60) String category,
            @Pattern(regexp = "public|private") String visibility) {}

    /** Los campos nulos no se modifican. */
    public record UpdateCommunityRequest(
            @Size(min = 3, max = 100) String name,
            @Size(max = 1000) String description,
            @Size(min = 2, max = 60) String category,
            @Pattern(regexp = "public|private") String visibility) {}

    public record AddMemberRequest(@NotNull UUID userId) {}

    public record UpdateMemberRequest(@NotNull @Pattern(regexp = "admin|member") String role) {}

    public record CreatePostRequest(
            @NotNull UUID communityId,
            @NotNull UUID processingRequestId,
            @Size(max = 1000) String caption) {}

    public record UpdatePostRequest(@Size(max = 1000) String caption) {}

    public record CreateCommentRequest(@NotBlank @Size(max = 1000) String body) {}
}
