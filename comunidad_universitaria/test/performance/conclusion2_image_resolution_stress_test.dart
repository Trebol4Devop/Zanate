import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image/image.dart' as img;
import 'package:comunidad_universitaria/core/config/app_theme.dart';
import 'package:comunidad_universitaria/core/config/supabase_config.dart';
import 'package:comunidad_universitaria/core/models/marketplace_item.dart';
import 'package:comunidad_universitaria/core/models/seller_profile.dart';
import 'package:comunidad_universitaria/core/services/supabase_service.dart';
import 'package:comunidad_universitaria/features/forum/models/discord_forum_models.dart';
import 'package:comunidad_universitaria/features/forum/widgets/discord/discord_media_attachment.dart';
import 'package:comunidad_universitaria/features/forum/widgets/discord/forum_carrera_picker_dialog.dart';
import 'package:comunidad_universitaria/features/forum/widgets/discord/forum_server_rail.dart';
import 'package:comunidad_universitaria/features/marketplace/screens/store_profile_screen.dart';
import 'package:comunidad_universitaria/features/marketplace/widgets/marketplace_card.dart';
import 'package:comunidad_universitaria/features/marketplace/widgets/sponsor_carousel.dart';
import 'package:comunidad_universitaria/features/onboarding/screens/welcome_screen.dart';
import 'package:comunidad_universitaria/features/shared/widgets/gif_picker_modal.dart';
import 'package:comunidad_universitaria/features/shared/widgets/image_viewer_dialog.dart';
import 'package:comunidad_universitaria/features/shared/widgets/square_image_crop_dialog.dart';
import '../helpers/fake_postgrest.dart';
import '../helpers/test_setup.dart';

Uint8List _encodeTestJpeg(int width, int height) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(42, 95, 165));
  return Uint8List.fromList(img.encodeJpg(image, quality: 75));
}

class _MockImageHttpClient implements HttpClient {
  final Uint8List _bytes;
  _MockImageHttpClient(this._bytes);

  @override
  bool autoUncompress = true;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async =>
      _MockHttpClientRequest(_bytes);

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _MockHttpClientRequest(_bytes);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockHttpClientRequest implements HttpClientRequest {
  final Uint8List _bytes;
  _MockHttpClientRequest(this._bytes);

  @override
  final HttpHeaders headers = _MockHttpHeaders();

  @override
  Future<HttpClientResponse> close() async => _MockHttpClientResponse(_bytes);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockHttpHeaders implements HttpHeaders {
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockHttpClientResponse implements HttpClientResponse {
  final Uint8List _bytes;
  _MockHttpClientResponse(this._bytes);

  @override
  int get statusCode => HttpStatus.ok;

  @override
  int get contentLength => _bytes.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.fromIterable([_bytes]).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

List<MarketplaceItem> _buildImageItems(int count, {String prefix = 'img'}) {
  final now = DateTime(2026, 12, 1, 12);
  return List.generate(count, (i) {
    return MarketplaceItem(
      id: '${prefix}_$i',
      title: 'Producto con Foto #$i',
      description: 'Descripción de artículo #$i con fotografía HD.',
      price: 50.0 + i,
      isFree: false,
      category: 'libros',
      facultad: 'ingenieria',
      sede: 'central',
      buildingCode: 'T-3',
      locationDetail: 'Edificio T-3',
      authorAlias: 'Vendedor #$i',
      sellerPublicId: 'seller_$i',
      imageUrls: ['https://cdn.example.com/item_$i.jpg'],
      isSponsored: true,
      createdAt: now.subtract(Duration(minutes: i)),
    );
  });
}

Future<void> _drainImageCache(WidgetTester tester) async {
  await tester.runAsync(() async {
    final deadline = DateTime.now().add(const Duration(seconds: 3));
    while (PaintingBinding.instance.imageCache.pendingImageCount > 0 &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  });
  await tester.pump();
}

Map<String, int> _countResizeProviders(WidgetTester tester) {
  final images = tester.widgetList<Image>(find.byType(Image)).toList();
  int resized = 0;
  for (final w in images) {
    if (w.image is ResizeImage) resized++;
  }
  return {'total_images': images.length, 'resized_images': resized};
}

void main() {
  final Map<String, dynamic> report = {};
  late Uint8List cameraJpeg2400x1800;
  late Uint8List tinyNetworkJpeg;

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    cameraJpeg2400x1800 = _encodeTestJpeg(2400, 1800);
    tinyNetworkJpeg = _encodeTestJpeg(16, 16);
  });

  tearDownAll(() {
    debugPrint('BENCHMARK_C2_TEST:${jsonEncode(report)}');
  });

  setupTestLifecycle();

  setUp(() {
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    final server = FakePostgrestServer();
    SupabaseConfig.debugOverrideConfigured = true;
    SupabaseService.debugClient = server.buildClient();
  });

  testWidgets('I1: Assets de facultades y marca en DPR 2.0', (tester) async {
    tester.view.physicalSize = const Size(1600, 1800);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final servers = ForumServer.defaultServers;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Row(
            children: [
              ForumServerRail(
                servers: servers,
                activeServer: servers.first,
                onSelectServer: (_) {},
                onAddServer: (_) {},
              ),
              Expanded(
                child: ForumCarreraPickerDialog(
                  servers: servers,
                  onServerSelected: (_) {},
                ),
              ),
              const Expanded(child: WelcomeScreen()),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await _drainImageCache(tester);

    final cache = PaintingBinding.instance.imageCache;
    final counts = _countResizeProviders(tester);

    report['I1_assets_dpr2'] = {
      ...counts,
      'image_cache_bytes': cache.currentSizeBytes,
      'image_cache_mb': double.parse(
        (cache.currentSizeBytes / (1024 * 1024)).toStringAsFixed(2),
      ),
      'cached_entries': cache.currentSize,
    };

    expect(counts['total_images'], greaterThan(0));
    expect(counts['resized_images'], counts['total_images']);
    expect(cache.currentSizeBytes, lessThan(2 * 1024 * 1024));
  });

  testWidgets('I2: Image.memory 2400x1800 en SquareImageCropDialog', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: SquareImageCropDialog(
          imageBytes: cameraJpeg2400x1800,
          imageWidth: 2400,
          imageHeight: 1800,
        ),
      ),
    );
    await tester.pump();
    await _drainImageCache(tester);

    final cache = PaintingBinding.instance.imageCache;
    final counts = _countResizeProviders(tester);

    report['I2_memory_crop_2400x1800'] = {
      ...counts,
      'image_cache_bytes': cache.currentSizeBytes,
      'image_cache_mb': double.parse(
        (cache.currentSizeBytes / (1024 * 1024)).toStringAsFixed(2),
      ),
      'input_jpg_kb': double.parse(
        (cameraJpeg2400x1800.lengthInBytes / 1024).toStringAsFixed(1),
      ),
    };

    expect(counts['total_images'], 1);
    expect(counts['resized_images'], 1);
    expect(cache.currentSizeBytes, lessThan(6 * 1024 * 1024));
  });

  testWidgets('I3: Proveedores de red con ResizeImage en Marketplace/Foro/Visor', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final items = _buildImageItems(4, prefix: 'net');
    const profile = SellerProfile(
      publicId: 'seller_1',
      displayName: 'Librería Campus',
      businessName: 'Librería Campus',
      businessLogoUrl: 'https://cdn.example.com/logo.jpg',
      businessBannerUrl: 'https://cdn.example.com/banner.jpg',
      isVerified: true,
    );

    await HttpOverrides.runZoned(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    MarketplaceCard(item: items[0], onUpvote: () {}),
                    SponsorCarousel(
                      sponsoredItems: items,
                      onRequestSponsor: () {},
                      onHideSponsored: (_) {},
                      onReportSponsored: (_, _) {},
                    ),
                    const DiscordMediaAttachment(
                      imageUrl: 'https://cdn.example.com/forum_media.jpg',
                      title: 'Foto foro',
                    ),
                    const SizedBox(
                      height: 220,
                      child: ImageViewerDialog(
                        imageUrl: 'https://cdn.example.com/viewer_hd.jpg',
                      ),
                    ),
                    SizedBox(
                      height: 450,
                      child: StoreProfileScreen(
                        sellerPublicId: 'seller_1',
                        initialProfile: profile,
                        initialCatalog: items,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await _drainImageCache(tester);
      },
      createHttpClient: (_) => _MockImageHttpClient(tinyNetworkJpeg),
    );

    final counts = _countResizeProviders(tester);

    int bannerDecorations = 0;
    int resizedBannerDecorations = 0;
    final decoContainers = tester.widgetList<Container>(
      find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).image != null,
      ),
    );
    for (final c in decoContainers) {
      final imgDeco = (c.decoration as BoxDecoration).image!;
      bannerDecorations++;
      if (imgDeco.image is ResizeImage) {
        resizedBannerDecorations++;
      }
    }

    report['I3_network_providers'] = {
      ...counts,
      'banner_decorations': bannerDecorations,
      'resized_banner_decorations': resizedBannerDecorations,
    };

    expect(counts['total_images'], greaterThan(0));
    expect(counts['resized_images'], counts['total_images']);
    expect(bannerDecorations, greaterThan(0));
    expect(resizedBannerDecorations, bannerDecorations);
  });

  testWidgets('I4: GifPickerModal usa miniatura 200w.gif y retorna giphy.gif', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 900);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    String? emittedUrl;
    await HttpOverrides.runZoned(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: GifPickerModal(onGifSelected: (url) => emittedUrl = url),
            ),
          ),
        );
        await tester.pump();
      },
      createHttpClient: (_) => _MockImageHttpClient(tinyNetworkJpeg),
    );

    final images = tester.widgetList<Image>(find.byType(Image)).toList();
    int preview200w = 0;
    int previewFullGiphy = 0;
    int resized = 0;

    for (final w in images) {
      var provider = w.image;
      if (provider is ResizeImage) {
        resized++;
        provider = provider.imageProvider;
      }
      if (provider is NetworkImage) {
        if (provider.url.endsWith('/200w.gif')) preview200w++;
        if (provider.url.endsWith('/giphy.gif')) previewFullGiphy++;
      }
    }

    await tester.tap(
      find
          .descendant(
            of: find.byType(GridView),
            matching: find.byType(InkWell),
          )
          .first,
    );
    await tester.pump();

    report['I4_gif_picker'] = {
      'visible_gifs': images.length,
      'preview_200w_count': preview200w,
      'preview_full_giphy_count': previewFullGiphy,
      'resized_images': resized,
      'emitted_url': emittedUrl,
    };

    expect(emittedUrl, isNotNull);
    expect(emittedUrl, contains('/giphy.gif'));
    expect(preview200w, images.length);
    expect(previewFullGiphy, 0);
    expect(resized, images.length);
  });
}
