package ec.edu.ups.upsglam.processing;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import ec.edu.ups.upsglam.web.ApiException;
import java.util.Map;
import org.junit.jupiter.api.Test;

class FilterCatalogTest {
    private final FilterCatalog catalog = new FilterCatalog();

    @Test
    void exposesTheSixRequiredFiltersAndValdok() {
        assertThat(catalog.all()).extracting(FilterCatalog.FilterDefinition::code)
                .containsExactly("mean", "sharpen", "laplacian", "thermal", "duotone", "ups_prism", "valdok");
    }

    @Test
    void rejectsUnknownParameter() {
        assertThatThrownBy(() -> catalog.normalize("mean", Map.of("radius", 1, "unknown", true)))
                .isInstanceOf(ApiException.class)
                .extracting("code").isEqualTo("INVALID_FILTER_PARAMETERS");
    }

    @Test
    void appliesInstitutionalEffectDefault() {
        assertThat(catalog.normalize("ups_prism", Map.of())).containsEntry("intensity", 0.75);
    }

    @Test
    void rejectsFractionalOrBooleanRadiusInsteadOfTruncatingIt() {
        for (Object radius : new Object[] {1.5, 2.0, true, "1"}) {
            assertThatThrownBy(() -> catalog.normalize("mean", Map.of("radius", radius)))
                    .isInstanceOf(ApiException.class)
                    .extracting("code").isEqualTo("INVALID_FILTER_PARAMETERS");
        }
        assertThat(catalog.normalize("mean", Map.of("radius", 2))).containsEntry("radius", 2);
    }

    @Test
    void rejectsUnknownFilterAndOutOfRangeIntensity() {
        assertThatThrownBy(() -> catalog.normalize("sepia", Map.of()))
                .isInstanceOf(ApiException.class).extracting("code").isEqualTo("INVALID_FILTER");
        assertThatThrownBy(() -> catalog.normalize("sharpen", Map.of("intensity", 2.5)))
                .isInstanceOf(ApiException.class).extracting("code").isEqualTo("INVALID_FILTER_PARAMETERS");
        assertThatThrownBy(() -> catalog.normalize("duotone", Map.of("lowColor", "#12_345")))
                .isInstanceOf(ApiException.class).extracting("code").isEqualTo("INVALID_FILTER_PARAMETERS");
    }
}
