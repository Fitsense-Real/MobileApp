import 'package:material_ui/material_ui.dart';
import '../../../core/api/json.dart';

/// Whether the app may build media addresses from the catalog paths (copy of
/// the third-party dataset on GitHub, `hasaneyldrm/exercises-dataset`).
///
/// M-06: that media is © Gym visual and the dataset's licence does not cover
/// Kora, so it is OFF in production builds (`KORA_ENV=production`, the builds
/// for participants) unless the build says otherwise, and ON in development
/// builds. With it off there is no route to the dataset: the address builder
/// below is unreachable and the compiler drops it.
const legacyMediaSource = bool.fromEnvironment('EXERCISE_MEDIA_LEGACY_SOURCE',
    defaultValue: String.fromEnvironment('KORA_ENV') != 'production');

/// Hosts whose `https` addresses (`gifUrl`/`imageUrl` from the backend) may be
/// shown when [legacyMediaSource] is off: storage of media Kora has a
/// documented licence for, set at build time
/// (`--dart-define=EXERCISE_MEDIA_HOSTS=medios.example.org,otro.example.org`).
/// Empty (the default): no exercise media at all.
const _authorisedHostsDefine = String.fromEnvironment('EXERCISE_MEDIA_HOSTS');

class ExerciseMediaPolicy {
  ExerciseMediaPolicy._();

  /// Replaces the build-time host list in tests.
  @visibleForTesting
  static Set<String>? debugAuthorisedHosts;

  static Set<String> get authorisedHosts => debugAuthorisedHosts ?? {
        for (final host in _authorisedHostsDefine.split(','))
          if (host.trim().isNotEmpty) host.trim().toLowerCase(),
      };
}

String? _legacyUrl(Object? path, String folder, String extension) {
  final value = path?.toString().trim();
  if (value == null || value.isEmpty) return null;
  final uri = Uri.tryParse(value.replaceAll('\\', '/'));
  if (uri == null) return null;
  if (uri.hasScheme && uri.scheme != 'https' && uri.scheme != 'http') return null;
  if (uri.hasScheme && uri.host != 'github.com') return uri.toString();
  final name = uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull;
  if (name == null || !name.toLowerCase().endsWith(extension)) return null;
  return Uri.https('raw.githubusercontent.com', '/hasaneyldrm/exercises-dataset/main/$folder/$name').toString();
}

/// Address of the animation built from a catalog `gifPath` (development source).
String? exerciseGifUrl(Object? path) => _legacyUrl(path, 'videos', '.gif');

/// Address of the still image built from a catalog `imagePath` (development source).
String? exerciseImageUrl(Object? path) => _legacyUrl(path, 'images', '.jpg');

/// An `https` address the build allows: any host in development builds; only
/// [ExerciseMediaPolicy.authorisedHosts] when the legacy source is off.
String? _authorised(Object? value) {
  final uri = Uri.tryParse('${value ?? ''}'.trim());
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  if (!legacyMediaSource && !ExerciseMediaPolicy.authorisedHosts.contains(uri.host.toLowerCase())) return null;
  return uri.toString();
}

/// Animation, still image and attribution of an exercise: authorised
/// addresses from the backend first, the current construction otherwise.
class ExerciseMediaSource {
  const ExerciseMediaSource({this.gifUrl, this.imageUrl, this.attribution});
  final String? gifUrl, imageUrl, attribution;

  /// [legacy] can only turn the dataset source off: a build without it
  /// ([legacyMediaSource] false) never builds those addresses.
  factory ExerciseMediaSource.of(Json exercise, {bool legacy = true}) => ExerciseMediaSource(
        gifUrl: _authorised(exercise['gifUrl']) ?? (legacyMediaSource && legacy ? exerciseGifUrl(exercise['gifPath']) : null),
        imageUrl: _authorised(exercise['imageUrl']) ?? (legacyMediaSource && legacy ? exerciseImageUrl(exercise['imagePath']) : null),
        attribution: (exercise['mediaAttribution'] as String?)?.trim().isEmpty == true ? null : exercise['mediaAttribution'] as String?,
      );

  bool get isEmpty => gifUrl == null && imageUrl == null;
}

/// The exercise animation. Paused with [paused] (and by Flutter itself when
/// the system asks to reduce motion). If the animation cannot be loaded it
/// falls back to the still image of the same exercise, then to a text.
class ExerciseMedia extends StatefulWidget {
  const ExerciseMedia({super.key, required this.source, this.height = 220, this.paused = false, this.showAttribution = true, this.onTap});
  final ExerciseMediaSource source;
  final double height;
  final bool paused;
  final bool showAttribution;
  final VoidCallback? onTap;
  @override
  State<ExerciseMedia> createState() => _ExerciseMediaState();
}

class _ExerciseMediaState extends State<ExerciseMedia> {
  int attempt = 0;
  bool gifFailed = false, imageFailed = false;

  Future<void> retry() async {
    for (final url in [widget.source.gifUrl, widget.source.imageUrl]) {
      if (url != null) await NetworkImage(url).evict();
    }
    if (mounted) setState(() { attempt++; gifFailed = false; imageFailed = false; });
  }

  // Minimum height only: with large text the message grows instead of overflowing.
  Widget _message(String text) => ConstrainedBox(
        constraints: BoxConstraints(minHeight: widget.height * .64),
        child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15)),
          if (!widget.source.isEmpty) TextButton(onPressed: retry, child: const Text('Reintentar')),
        ])),
      );

  Widget _image(String url, {required bool still}) => Image.network(
        url, key: ValueKey('$url-$attempt'), height: widget.height, width: double.infinity, fit: BoxFit.contain,
        // Accessibility: the media only illustrates what the card already says
        // in text, so screen readers do not announce the card as an image.
        excludeFromSemantics: true,
        frameBuilder: (context, child, frame, synchronous) => frame != null || synchronous
            ? child
            : SizedBox(height: widget.height, child: const Center(child: ExcludeSemantics(child: CircularProgressIndicator()))),
        errorBuilder: (_, __, ___) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) setState(() => still ? imageFailed = true : gifFailed = true);
          });
          return SizedBox(height: widget.height);
        },
      );

  @override
  Widget build(BuildContext context) {
    final source = widget.source;
    final Widget body;
    if (source.isEmpty) {
      // Without media (M-06) the card stays compact: name, prescription and
      // instructions carry the exercise.
      return Container(
        key: const Key('exercise-no-media'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: const Color(0xFFF3F6F1), borderRadius: BorderRadius.circular(12)),
        child: const Row(children: [
          ExcludeSemantics(child: Icon(Icons.image_not_supported_outlined, size: 20, color: Color(0xFF5E7865))),
          SizedBox(width: 10),
          Expanded(child: Text('Este ejercicio no tiene animación disponible.', style: TextStyle(fontSize: 15))),
        ]),
      );
    } else if (source.gifUrl != null && !gifFailed) {
      body = TickerMode(enabled: !widget.paused, child: _image(source.gifUrl!, still: false));
    } else if (source.imageUrl != null && !imageFailed) {
      body = Column(children: [
        _image(source.imageUrl!, still: true),
        if (source.gifUrl != null) ...[
          const Text('No se pudo cargar la animación; se muestra la imagen del ejercicio.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13)),
          TextButton(onPressed: retry, child: const Text('Reintentar animación')),
        ],
      ]);
    } else {
      body = _message('No se pudo cargar la imagen del ejercicio. Revisa tu conexión.');
    }
    final media = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ClipRRect(borderRadius: BorderRadius.circular(16), child: body),
      // M-06: the rights holder requires the notice on EVERY use of the media,
      // not only in the exercise page; shown only while a medium is shown.
      if (widget.showAttribution && !source.isEmpty && source.attribution != null)
        Padding(padding: const EdgeInsets.only(top: 6), child: Text(source.attribution!, style: const TextStyle(fontSize: 12, color: Color(0xFF5E7865)))),
    ]);
    // The whole block (medium and its notice) opens the exercise.
    return widget.onTap == null ? media : InkWell(onTap: widget.onTap, borderRadius: BorderRadius.circular(16), child: media);
  }
}
