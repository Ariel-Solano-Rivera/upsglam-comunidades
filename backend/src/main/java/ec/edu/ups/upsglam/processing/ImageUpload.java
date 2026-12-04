package ec.edu.ups.upsglam.processing;

import ec.edu.ups.upsglam.web.ApiException;
import org.springframework.core.io.buffer.DataBufferLimitException;
import org.springframework.core.io.buffer.DataBufferUtils;
import org.springframework.http.HttpStatus;
import org.springframework.http.codec.multipart.FilePart;
import reactor.core.publisher.Mono;

/** Imagen recibida cuyo formato se determinó por su firma real, no por el nombre del archivo. */
public record ImageUpload(byte[] bytes, String extension, String contentType) {

    public static Mono<ImageUpload> read(FilePart file, long maxBytes) {
        var limit = (int) Math.min(maxBytes, Integer.MAX_VALUE);
        return DataBufferUtils.join(file.content(), limit)
                .onErrorMap(DataBufferLimitException.class, error -> tooLarge())
                .map(buffer -> {
                    try {
                        var bytes = new byte[buffer.readableByteCount()];
                        buffer.read(bytes);
                        return of(bytes, maxBytes);
                    } finally {
                        DataBufferUtils.release(buffer);
                    }
                })
                .switchIfEmpty(Mono.error(ImageUpload::empty));
    }

    static ImageUpload of(byte[] bytes, long maxBytes) {
        if (bytes.length == 0) throw empty();
        if (bytes.length > maxBytes) throw tooLarge();
        if (startsWith(bytes, new int[]{0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A})) {
            return new ImageUpload(bytes, ".png", "image/png");
        }
        if (startsWith(bytes, new int[]{0xFF, 0xD8, 0xFF})) {
            return new ImageUpload(bytes, ".jpg", "image/jpeg");
        }
        if (bytes.length >= 12 && ascii(bytes, 0, "RIFF") && ascii(bytes, 8, "WEBP")) {
            return new ImageUpload(bytes, ".webp", "image/webp");
        }
        throw new ApiException(HttpStatus.UNPROCESSABLE_ENTITY, "INVALID_FILE", "La firma real del archivo no corresponde a JPEG, PNG o WEBP.");
    }

    String filename() { return "original" + extension; }

    private static ApiException empty() {
        return new ApiException(HttpStatus.UNPROCESSABLE_ENTITY, "INVALID_FILE", "La imagen está vacía.");
    }

    private static ApiException tooLarge() {
        return new ApiException(HttpStatus.PAYLOAD_TOO_LARGE, "IMAGE_TOO_LARGE", "La imagen supera el límite configurado.");
    }

    private static boolean startsWith(byte[] bytes, int[] signature) {
        if (bytes.length < signature.length) return false;
        for (int index = 0; index < signature.length; index++) {
            if ((bytes[index] & 0xFF) != signature[index]) return false;
        }
        return true;
    }

    private static boolean ascii(byte[] bytes, int offset, String expected) {
        if (bytes.length < offset + expected.length()) return false;
        for (int index = 0; index < expected.length(); index++) {
            if ((char) bytes[offset + index] != expected.charAt(index)) return false;
        }
        return true;
    }
}
