import 'package:flutter/material.dart';

import '../../core/artwork/artwork_image.dart';
import '../../core/theme.dart';
import '../../core/metadata_sanitizer.dart';

/// Square artwork. When a show has no image, its name is typeset as the
/// cover in one of six show colors (rule 06 in docs/ui/README.md).
class Artwork extends StatelessWidget {
  const Artwork({
    super.key,
    required this.id,
    required this.title,
    this.url = '',
    this.size = 58,
    @visibleForTesting this.imageProvider,
  });

  final int id;
  final String title;
  final String url;
  final double size;
  final ImageProvider<Object>? imageProvider;

  static const _covers = <(Color, Color)>[
    (Color(0xFFE0663A), Color(0xFF111111)),
    (Color(0xFF2F5DA8), Color(0xFFFAFAF7)),
    (Color(0xFFC9A227), Color(0xFF111111)),
    (Color(0xFF2E7D4F), Color(0xFFFAFAF7)),
    (Color(0xFF5B2A86), Color(0xFFFAFAF7)),
    (Color(0xFF111111), Color(0xFFFF4F1A)),
  ];

  /// Decoded sizes are rounded up to a few steps, so the same cover drawn
  /// at slightly different sizes shares one decoded image.
  @visibleForTesting
  static int decodeSize(double pixels) {
    for (final step in const [96, 192, 384, 768]) {
      if (pixels <= step) return step;
    }
    return 1536;
  }

  @override
  Widget build(BuildContext context) {
    final safeUrl = MetadataSanitizer.safeHttpUrl(url);
    final cacheDimension = decodeSize(
      size * MediaQuery.devicePixelRatioOf(context),
    );
    final source =
        imageProvider ?? (safeUrl.isEmpty ? null : ArtworkImage(safeUrl));
    final cachedSource = source == null
        ? null
        // `fit` keeps the aspect ratio; the default (`exact`) squashed
        // non-square art into a square before BoxFit.cover cropped it.
        : ResizeImage(
            source,
            width: cacheDimension,
            height: cacheDimension,
            policy: ResizeImagePolicy.fit,
          );
    final placeholder = TypesetCover(id: id, title: title, size: size);
    return ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size,
        child: cachedSource == null
            ? placeholder
            : Image(
                image: cachedSource,
                fit: BoxFit.cover,
                frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
                  if (wasSynchronouslyLoaded || frame != null) return child;
                  return placeholder;
                },
                errorBuilder: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}

class TypesetCover extends StatelessWidget {
  const TypesetCover({
    super.key,
    required this.id,
    required this.title,
    required this.size,
  });

  final int id;
  final String title;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) =
        Artwork._covers[id.abs() % Artwork._covers.length];
    final name = title.trim().isEmpty ? 'Podpine' : title.trim();
    final large = size >= 72;
    return Container(
      color: background,
      padding: EdgeInsets.all(size * (large ? .1 : .12)),
      alignment: Alignment.bottomLeft,
      child: Text(
        large ? name : name.characters.first.toUpperCase(),
        maxLines: 3,
        overflow: TextOverflow.clip,
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontFamily: PodpineTheme.displayFamily,
          fontWeight: FontWeight.w800,
          fontSize: large ? size * .2 : size * .46,
          height: .9,
          letterSpacing: large ? -size * .008 : 0,
          color: foreground,
        ),
      ),
    );
  }
}

/// Mono caps label above a 2px rule: the start of a section.
class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = PodpineTokens.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 22, 20, 0),
      padding: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: tokens.ink, width: 2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title.toUpperCase(),
                style: tokens.mono(
                  size: 12,
                  weight: FontWeight.w600,
                  color: tokens.ink,
                ),
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
  });
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final tokens = PodpineTokens.of(context);
    final content = Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 28, color: tokens.ink),
            const SizedBox(height: 14),
            Text(title, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              body,
              style: Theme.of(
                context,
              ).textTheme.bodyLarge?.copyWith(color: tokens.graphite),
            ),
          ],
        ),
      ),
    );
    return content;
  }
}

/// The app mark: an ink square with a signal-orange sound bar.
class PodpineMark extends StatelessWidget {
  const PodpineMark({super.key, this.size = 48});
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      color: PodpineTheme.ink,
      padding: EdgeInsets.all(size * .16),
      alignment: Alignment.bottomLeft,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (height, color) in [
            (.35, PodpineTheme.paper),
            (.7, PodpineTheme.signal),
            (.5, PodpineTheme.paper),
          ]) ...[
            Container(width: size * .12, height: size * height, color: color),
            SizedBox(width: size * .08),
          ],
        ],
      ),
    ),
  );
}
