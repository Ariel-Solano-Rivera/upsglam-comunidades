package ec.edu.ups.upsglam.web;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Instant;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.security.oauth2.jwt.Jwt;

class CurrentUserTest {
    private Jwt token(String subject) {
        var builder = Jwt.withTokenValue("t").header("alg", "ES256")
                .issuedAt(Instant.now()).expiresAt(Instant.now().plusSeconds(60)).claim("aud", "authenticated");
        if (subject != null) builder.subject(subject);
        return builder.build();
    }

    @Test
    void userComesFromTheTokenSubject() {
        var id = UUID.randomUUID();
        assertThat(CurrentUser.id(token(id.toString()))).isEqualTo(id);
    }

    @Test
    void missingOrMalformedSubjectIsUnauthorizedNotAServerError() {
        for (String subject : new String[] {null, "service_role", "not-a-uuid"}) {
            assertThatThrownBy(() -> CurrentUser.id(token(subject)))
                    .isInstanceOf(ApiException.class)
                    .extracting("code").isEqualTo("AUTH_REQUIRED");
        }
    }
}
