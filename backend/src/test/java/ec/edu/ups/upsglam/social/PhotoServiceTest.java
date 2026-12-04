package ec.edu.ups.upsglam.social;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.UUID;
import org.junit.jupiter.api.Test;

class PhotoServiceTest {
    private final UUID owner = UUID.fromString("11111111-1111-1111-1111-111111111111");
    private final UUID other = UUID.fromString("22222222-2222-2222-2222-222222222222");

    @Test
    void onlyFilesInsideTheOwnFolderCanBeDiscarded() {
        assertThat(PhotoService.ownedBy(owner, owner + "/" + UUID.randomUUID() + ".png")).isTrue();
        // Una ruta manipulada hacia la carpeta de otro usuario nunca se borra con service_role.
        assertThat(PhotoService.ownedBy(owner, other + "/" + UUID.randomUUID() + ".png")).isFalse();
        assertThat(PhotoService.ownedBy(owner, owner + "/../" + other + "/a.png")).isFalse();
        assertThat(PhotoService.ownedBy(owner, owner + "/nested/a.png")).isFalse();
        assertThat(PhotoService.ownedBy(owner, owner + "-evil/a.png")).isFalse();
        assertThat(PhotoService.ownedBy(owner, null)).isFalse();
    }
}
