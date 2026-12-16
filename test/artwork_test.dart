import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:podpine/core/artwork/artwork_disk_cache.dart';
import 'package:podpine/core/artwork/artwork_image.dart';
import 'package:podpine/core/l10n.dart';
import 'package:podpine/features/player/player_bar.dart';
import 'package:podpine/features/shared/artwork.dart';
import 'package:podpine/l10n/generated/app_localizations_en.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ImageCache imageCache;
  late ui.Image testImage;
  late int originalMaximumSize;
  late int originalMaximumSizeBytes;

  setUp(() async {
    imageCache = PaintingBinding.instance.imageCache;
    originalMaximumSize = imageCache.maximumSize;
    originalMaximumSizeBytes = imageCache.maximumSizeBytes;
    imageCache
      ..clear()
      ..clearLiveImages();
    testImage = await createTestImage(width: 10, height: 10, cache: false);
  });

  tearDown(() {
    imageCache
      ..maximumSize = originalMaximumSize
      ..maximumSizeBytes = originalMaximumSizeBytes
      ..clear()
      ..clearLiveImages();
    testImage.dispose();
  });

  test('decode sizes round up to shared steps', () {
    expect(Artwork.decodeSize(58 * 3), 192);
    expect(Artwork.decodeSize(96), 96);
    expect(Artwork.decodeSize(167.5 * 3), 768);
    expect(Artwork.decodeSize(4000), 1536);
  });

  test('artwork downloads once however many sizes ask for it', () async {
    final cache = _MemoryCache();
    var requests = 0;
    ArtworkImage.cache = cache;
    ArtworkImage.client = MockClient((request) async {
      requests++;
      return http.Response.bytes([1, 2, 3], 200);
    });
    addTearDown(() {
      ArtworkImage.cache = const ArtworkDiskCache();
      ArtworkImage.client = http.Client();
    });
    const url = 'https://example.test/cover.jpg';

    final both = await Future.wait([
      ArtworkImage.bytes(url),
      ArtworkImage.bytes(url),
    ]);

    // Two callers at once share one download.
    expect(requests, 1);
    expect(both.first, [1, 2, 3]);
    expect(both.last, [1, 2, 3]);
    // Nothing reaches the disk until it has decoded as an image.
    expect(cache.files, isEmpty);
  });

  testWidgets('only artwork that decodes is kept on disk', (tester) async {
    final cache = _MemoryCache();
    final png = await tester.runAsync(() async {
      final image = await createTestImage(width: 4, height: 4);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    });
    ArtworkImage.cache = cache;
    ArtworkImage.client = MockClient(
      (request) async => request.url.path.endsWith('good.png')
          ? http.Response.bytes(png!, 200)
          : http.Response('<html>Sign in to Wi-Fi</html>', 200),
    );
    addTearDown(() {
      ArtworkImage.cache = const ArtworkDiskCache();
      ArtworkImage.client = http.Client();
    });

    for (final name in ['good.png', 'portal.png']) {
      await tester.pumpWidget(
        Image(
          image: ArtworkImage('https://example.test/$name'),
          errorBuilder: (_, _, _) => const SizedBox(),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }

    expect(cache.files.keys, ['https://example.test/good.png']);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('times and lengths show hours', () {
    expect(clockTime(const Duration(minutes: 4, seconds: 5)), '4:05');
    expect(
      clockTime(const Duration(hours: 1, minutes: 4, seconds: 5)),
      '1:04:05',
    );
    final l10n = AppLocalizationsEn();
    expect(l10n.lengthShort(47), '47 min');
    expect(l10n.lengthShort(60), '1 hr');
    expect(l10n.lengthShort(125), '2 hr 5 min');
  });

  testWidgets('shows the artwork placeholder while a cold image loads', (
    tester,
  ) async {
    final provider = _ControlledImageProvider(testImage);

    await tester.pumpWidget(_artwork(provider: provider, size: 24));

    expect(find.text('P'), findsOneWidget);
    expect(provider.loadCount, 1);

    provider.complete();
    await tester.pumpAndSettle();

    expect(find.text('P'), findsNothing);
  });

  testWidgets('keeps resized artwork cached across widget disposal', (
    tester,
  ) async {
    // Room for one 96 × 96 decode, the smallest size step.
    imageCache.maximumSizeBytes = 64 * 1024;
    final provider = _ControlledImageProvider(testImage)..complete();

    await tester.pumpWidget(_artwork(provider: provider, size: 10));
    await tester.pumpAndSettle();

    final image = tester.widget<Image>(find.byType(Image));
    final resizedProvider = image.image as ResizeImage;
    expect(resizedProvider.width, 96);
    expect(resizedProvider.height, 96);
    expect(find.text('P'), findsNothing);
    expect(provider.loadCount, 1);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(_artwork(provider: provider, size: 10));

    expect(find.text('P'), findsNothing);
    expect(provider.loadCount, 1);
  });
}

Widget _artwork({
  required ImageProvider<Object> provider,
  required double size,
}) => MediaQuery(
  data: const MediaQueryData(devicePixelRatio: 1),
  child: MaterialApp(
    home: Scaffold(
      body: Artwork(
        id: 1,
        title: 'Podcast',
        imageProvider: provider,
        size: size,
      ),
    ),
  ),
);

class _ControlledImageProvider extends ImageProvider<_ControlledImageProvider> {
  _ControlledImageProvider(this.image);

  final ui.Image image;
  final Completer<void> _ready = Completer<void>();
  int loadCount = 0;

  void complete() {
    if (!_ready.isCompleted) _ready.complete();
  }

  @override
  Future<_ControlledImageProvider> obtainKey(
    ImageConfiguration configuration,
  ) => SynchronousFuture<_ControlledImageProvider>(this);

  @override
  ImageStreamCompleter loadImage(
    _ControlledImageProvider key,
    ImageDecoderCallback decode,
  ) {
    loadCount += 1;
    return OneFrameImageStreamCompleter(
      _ready.future.then((_) => ImageInfo(image: image.clone())),
    );
  }
}

class _MemoryCache implements ArtworkDiskCache {
  final files = <String, Uint8List>{};

  @override
  Future<Uint8List?> read(String url) async => files[url];

  @override
  Future<void> write(String url, Uint8List bytes) async => files[url] = bytes;

  @override
  Future<void> delete(String url) async => files.remove(url);
}
