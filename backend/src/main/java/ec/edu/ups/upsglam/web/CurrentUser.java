package ec.edu.ups.upsglam.web;

import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.security.oauth2.jwt.Jwt;

/** Identidad derivada solo del JWT validado; nunca de un userId enviado por el cliente. */
public final class CurrentUser {
    private CurrentUser() {}

    public static UUID id(Jwt jwt) {
        var subject = jwt == null ? null : jwt.getSubject();
        try {
            if (subject != null) return UUID.fromString(subject);
        } catch (IllegalArgumentException ignored) {
            // Un sub que no es UUID no corresponde a un usuario de Supabase Auth.
        }
        throw new ApiException(HttpStatus.UNAUTHORIZED, "AUTH_REQUIRED", "El token no identifica a un usuario válido.");
    }
}
