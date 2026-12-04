/// Catálogo móvil de los kernels PyCUDA: seis exigidos y Valdok como adicional. Los rangos deben coincidir con
/// `FilterCatalog.java` y `gpu-service/app/validation.py`.
class PhotoFilter {
  const PhotoFilter({
    required this.code,
    required this.name,
    required this.defaultStrength,
    this.maxIntensity = 1,
    this.needsFace = false,
  });

  final String code;
  final String name;

  /// Posición inicial del control, de 0 a 1.
  final double defaultStrength;

  /// Intensidad que recibe el kernel cuando el control está al máximo.
  final double maxIntensity;

  /// Requiere un rostro visible; si no lo hay el servidor responde
  /// `NO_FACE_DETECTED`.
  final bool needsFace;

  /// El kernel de media solo admite radio 1 o 2, así que su control es discreto.
  bool get isDiscrete => code == 'mean';

  /// El duotono admite elegir sus dos colores; los demás ignoran [palette].
  bool get hasPalette => code == 'duotone';

  Map<String, dynamic> parameters(double strength, {int palette = 0}) =>
      switch (code) {
        'mean' => {'radius': strength < 0.5 ? 1 : 2},
        'duotone' => {
          'intensity': strength,
          'lowColor': duotonePalettes[palette].low,
          'highColor': duotonePalettes[palette].high,
        },
        _ => {'intensity': strength * maxIntensity},
      };

  String strengthLabel(double strength) => isDiscrete
      ? 'Radio ${strength < 0.5 ? 1 : 2}'
      : '${(strength * 100).round()}';
}

/// Pares de colores permitidos para el duotono (sombras -> luces), en #RRGGBB.
class DuotonePalette {
  const DuotonePalette(this.name, this.low, this.high);

  final String name;
  final String low;
  final String high;
}

const duotonePalettes = <DuotonePalette>[
  DuotonePalette('UPS', '#001F54', '#FFC629'),
  DuotonePalette('Atardecer', '#2B0A3D', '#FF8C42'),
  DuotonePalette('Océano', '#03045E', '#90E0EF'),
  DuotonePalette('Bosque', '#081C15', '#B7E4C7'),
  DuotonePalette('Clásico', '#111111', '#F5F5F5'),
];

const photoFilters = <PhotoFilter>[
  PhotoFilter(code: 'ups_prism', name: 'UPS Prisma', defaultStrength: 0.75),
  PhotoFilter(
    code: 'valdok',
    name: 'Valdok',
    defaultStrength: 1,
    needsFace: true,
  ),
  PhotoFilter(
    code: 'sharpen',
    name: 'Nitidez',
    defaultStrength: 0.5,
    maxIntensity: 2,
  ),
  PhotoFilter(code: 'duotone', name: 'Duotono', defaultStrength: 1),
  PhotoFilter(code: 'thermal', name: 'Térmico', defaultStrength: 1),
  PhotoFilter(code: 'mean', name: 'Media', defaultStrength: 1),
  PhotoFilter(
    code: 'laplacian',
    name: 'Laplaciano',
    defaultStrength: 0.5,
    maxIntensity: 2,
  ),
];

/// Nombre visible de un código persistido; conserva el código si es desconocido.
String photoFilterName(String code) {
  for (final filter in photoFilters) {
    if (filter.code == code) return filter.name;
  }
  return code;
}
