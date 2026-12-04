package ec.edu.ups.upsglam.processing;

import ec.edu.ups.upsglam.web.ApiException;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;

@Component
public class FilterCatalog {
    public record FilterDefinition(String code, String name, String kind, String description, Map<String, Object> parameterSchema) {}

    private final Map<String, FilterDefinition> filters = new LinkedHashMap<>();

    public FilterCatalog() {
        add("mean", "Filtro de media", "convolution", "Promedio cuadrado con borde replicado.",
                Map.of("radius", Map.of("type", "integer", "enum", List.of(1, 2), "default", 1)));
        add("sharpen", "Nitidez", "convolution", "Realce cruzado de cuatro vecinos.",
                intensity(0, 2, 1));
        add("laplacian", "Laplaciano", "convolution", "Magnitud del Laplaciano de cuatro vecinos.",
                intensity(0, 2, 1));
        add("thermal", "Mapa térmico", "transformation", "Mapeo térmico por luminancia.",
                intensity(0, 1, 1));
        add("duotone", "Duotono", "transformation", "Interpolación entre dos colores por luminancia.",
                Map.of(
                        "intensity", Map.of("type", "number", "minimum", 0, "maximum", 1, "default", 1),
                        "lowColor", Map.of("type", "string", "pattern", "^#[0-9A-Fa-f]{6}$", "default", "#001F54"),
                        "highColor", Map.of("type", "string", "pattern", "^#[0-9A-Fa-f]{6}$", "default", "#FFC629")));
        add("ups_prism", "UPS Prisma", "composition", "Composición diagonal azul y amarillo UPS.",
                intensity(0, 1, 0.75));
        add("valdok", "Valdok", "composition", "Cabeza de Valdok sobre cada rostro detectado con YOLOv8-face.",
                intensity(0, 1, 1));
    }

    public List<FilterDefinition> all() { return List.copyOf(filters.values()); }

    public FilterDefinition require(String code) {
        var definition = filters.get(code);
        if (definition == null) throw new ApiException(HttpStatus.UNPROCESSABLE_ENTITY, "INVALID_FILTER", "El filtro solicitado no existe.");
        return definition;
    }

    public Map<String, Object> normalize(String code, Map<String, Object> parameters) {
        var definition = require(code);
        var normalized = new LinkedHashMap<String, Object>();
        for (var entry : definition.parameterSchema().entrySet()) {
            var rules = castMap(entry.getValue());
            normalized.put(entry.getKey(), parameters.getOrDefault(entry.getKey(), rules.get("default")));
        }
        var unknown = parameters.keySet().stream().filter(key -> !definition.parameterSchema().containsKey(key)).toList();
        if (!unknown.isEmpty()) invalid("Parámetros no permitidos: " + unknown);
        definition.parameterSchema().forEach((name, rawRules) -> validate(name, normalized.get(name), castMap(rawRules)));
        return normalized;
    }

    private void validate(String name, Object value, Map<String, Object> rules) {
        if (rules.containsKey("enum")) {
            var allowed = (List<?>) rules.get("enum");
            // Solo enteros exactos: intValue() convertía 1.5 en 1 y el GPU lo rechazaba después.
            if (!(value instanceof Integer || value instanceof Long) || allowed.stream().map(Number.class::cast)
                    .noneMatch(n -> n.longValue() == ((Number) value).longValue())) {
                invalid(name + " no usa un valor permitido.");
            }
        } else if ("number".equals(rules.get("type"))) {
            if (!(value instanceof Number number)
                    || number.doubleValue() < ((Number) rules.get("minimum")).doubleValue()
                    || number.doubleValue() > ((Number) rules.get("maximum")).doubleValue()) {
                invalid(name + " está fuera del rango permitido.");
            }
        } else if ("string".equals(rules.get("type"))) {
            if (!(value instanceof String text) || !text.matches((String) rules.get("pattern"))) {
                invalid(name + " tiene formato inválido.");
            }
        }
    }

    @SuppressWarnings("unchecked")
    private Map<String, Object> castMap(Object value) { return (Map<String, Object>) value; }
    private void invalid(String message) { throw new ApiException(HttpStatus.UNPROCESSABLE_ENTITY, "INVALID_FILTER_PARAMETERS", message); }
    private Map<String, Object> intensity(double min, double max, double defaultValue) {
        return Map.of("intensity", Map.of("type", "number", "minimum", min, "maximum", max, "default", defaultValue));
    }
    private void add(String code, String name, String kind, String description, Map<String, Object> schema) {
        filters.put(code, new FilterDefinition(code, name, kind, description, schema));
    }
}
