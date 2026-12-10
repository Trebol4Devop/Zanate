import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:comunidad_universitaria/core/config/app_theme.dart';
import 'package:comunidad_universitaria/core/config/supabase_config.dart';
import 'package:comunidad_universitaria/core/models/marketplace_item.dart';
import 'package:comunidad_universitaria/core/services/cache_service.dart';
import 'package:comunidad_universitaria/core/services/supabase_service.dart';
import 'package:comunidad_universitaria/features/forum/models/discord_forum_models.dart';
import 'package:comunidad_universitaria/features/forum/screens/forum_screen.dart';
import 'package:comunidad_universitaria/features/forum/widgets/discord/discord_media_attachment.dart';
import 'package:comunidad_universitaria/features/forum/widgets/discord/forum_carrera_picker_dialog.dart';
import 'package:comunidad_universitaria/features/forum/widgets/discord/forum_server_rail.dart';
import 'package:comunidad_universitaria/features/forum/widgets/post_card_skeleton.dart';
import 'package:comunidad_universitaria/features/groups/widgets/group_card_skeleton.dart';
import 'package:comunidad_universitaria/features/marketplace/widgets/marketplace_card.dart';
import 'package:comunidad_universitaria/features/marketplace/widgets/marketplace_card_skeleton.dart';
import 'package:comunidad_universitaria/features/navigation/app_shell.dart';
import 'package:comunidad_universitaria/features/onboarding/screens/auth_gateway_screen.dart';
import 'package:comunidad_universitaria/features/onboarding/screens/no_institutional_email_screen.dart';
import 'package:comunidad_universitaria/features/onboarding/screens/welcome_screen.dart';
import 'package:comunidad_universitaria/features/shared/widgets/gif_picker_modal.dart';
import 'package:comunidad_universitaria/features/shared/widgets/skeleton_widgets.dart';
import '../helpers/fake_postgrest.dart';
import '../helpers/test_setup.dart';

Uint8List _encodeJpeg(int width, int height) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(38, 92, 168));
  return Uint8List.fromList(img.encodeJpg(image, quality: 75));
}

class _MockHttpClient implements HttpClient {
  final Uint8List _bytes;
  _MockHttpClient(this._bytes);

  @override
  bool autoUncompress = true;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _MockHttpRequest(_bytes);

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _MockHttpRequest(_bytes);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockHttpRequest implements HttpClientRequest {
  final Uint8List _bytes;
  _MockHttpRequest(this._bytes);

  @override
  final HttpHeaders headers = _MockHeaders();

  @override
  Future<HttpClientResponse> close() async => _MockHttpResponse(_bytes);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockHeaders implements HttpHeaders {
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockHttpResponse implements HttpClientResponse {
  final Uint8List _bytes;
  _MockHttpResponse(this._bytes);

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

void main() {
  final Map<String, dynamic> report = {};
  late Uint8List tinyJpeg;

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    tinyJpeg = _encodeJpeg(16, 16);
  });

  tearDownAll(() {
    debugPrint('BENCHMARK_C3_TEST:${jsonEncode(report)}');
  });

  setupTestLifecycle();

  setUp(() {
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    final server = FakePostgrestServer();
    SupabaseConfig.debugOverrideConfigured = true;
    SupabaseService.debugClient = server.buildClient();
  });

  testWidgets('R1: AppShell scroll móvil no reconstruye tabs ni IndexedStack', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: AppShell(
          activeAlias: 'PerfTester',
          onAliasChanged: (_) {},
          onToggleTheme: () {},
          isDarkMode: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final forumElement = tester.element(find.byType(ForumScreen));
    int appShellRebuilds = 0;
    int indexedStackRebuilds = 0;
    int forumRebuilds = 0;
    int totalRebuilds = 0;

    final prevHook = debugOnRebuildDirtyWidget;
    debugOnRebuildDirtyWidget = (Element e, bool builtOnce) {
      totalRebuilds++;
      if (e.widget is AppShell) appShellRebuilds++;
      if (e.widget is IndexedStack) indexedStackRebuilds++;
      if (e.widget is ForumScreen) forumRebuilds++;
      prevHook?.call(e, builtOnce);
    };

    try {
      for (int i = 0; i < 10; i++) {
        final hide = i.isEven;
        ScrollUpdateNotification(
          metrics: FixedScrollMetrics(
            minScrollExtent: 0,
            maxScrollExtent: 1500,
            pixels: hide ? 120 : 0,
            viewportDimension: 600,
            axisDirection: AxisDirection.down,
            devicePixelRatio: 1,
          ),
          context: forumElement,
          scrollDelta: hide ? 24 : -24,
        ).dispatch(forumElement);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 220));
      }
      await tester.pumpAndSettle();
    } finally {
      debugOnRebuildDirtyWidget = prevHook;
    }

    report['R1_app_shell_scroll'] = {
      'app_shell_rebuilds': appShellRebuilds,
      'indexed_stack_rebuilds': indexedStackRebuilds,
      'forum_rebuilds': forumRebuilds,
      'total_element_rebuilds': totalRebuilds,
    };

    expect(find.byType(AppShell), findsOneWidget);
    expect(appShellRebuilds, 0);
    expect(indexedStackRebuilds, 0);
    expect(forumRebuilds, 0);
  });

  testWidgets(
    'R2: Skeletons sin ShaderMask y Onboarding sin Opacity saveLayer',
    (tester) async {
      tester.view.physicalSize = const Size(500, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  MarketplaceCardSkeleton(),
                  PostCardSkeleton(showMedia: true),
                  GroupCardSkeleton(showImage: true),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      final shaderMaskCount = find.byType(ShaderMask).evaluate().length;
      final shimmerRepaintBoundaryCount = find
          .descendant(
            of: find.byType(ZanateShimmer),
            matching: find.byType(RepaintBoundary),
          )
          .evaluate()
          .length;

      int onboardingOpacityCount = 0;
      int onboardingFadeTransitionCount = 0;

      for (final screen in const [
        WelcomeScreen(),
        AuthGatewayScreen(),
        NoInstitutionalEmailScreen(),
      ]) {
        await tester.pumpWidget(
          MaterialApp(theme: AppTheme.lightTheme, home: screen),
        );
        await tester.pump(const Duration(milliseconds: 100));
        onboardingOpacityCount += find.byType(Opacity).evaluate().length;
        onboardingFadeTransitionCount += find
            .byType(FadeTransition)
            .evaluate()
            .length;
        await tester.pumpAndSettle();
      }

      report['R2_saveLayer_audit'] = {
        'shader_mask_in_skeletons': shaderMaskCount,
        'shimmer_repaint_boundaries': shimmerRepaintBoundaryCount,
        'onboarding_opacity_widgets': onboardingOpacityCount,
        'onboarding_fade_transitions': onboardingFadeTransitionCount,
      };

      expect(shaderMaskCount, 0);
      expect(shimmerRepaintBoundaryCount, 3);
      expect(onboardingOpacityCount, 0);
      expect(onboardingFadeTransitionCount, greaterThan(0));
    },
  );

  testWidgets('R3: MarketplaceCard sin PageView en 1 foto y assets cuantizados', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final now = DateTime(2026, 12, 1, 12);
    final items = List.generate(
      10,
      (i) => MarketplaceItem(
        id: 'single_$i',
        title: 'Producto #$i',
        description: 'Desc #$i',
        price: 50.0 + i,
        isFree: false,
        category: 'libros',
        facultad: 'ingenieria',
        sede: 'central',
        buildingCode: 'T-3',
        locationDetail: 'T-3',
        authorAlias: 'Vendedor $i',
        sellerPublicId: 's_$i',
        imageUrls: ['https://cdn.example.com/single_$i.jpg'],
        createdAt: now.subtract(Duration(minutes: i)),
      ),
    );

    await HttpOverrides.runZoned(() async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: ListView.builder(
              itemCount: items.length,
              itemBuilder: (_, i) => MarketplaceCard(
                item: items[i],
                onUpvote: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }, createHttpClient: (_) => _MockHttpClient(tinyJpeg));

    final singleCardPageViews = find
        .descendant(
          of: find.byType(MarketplaceCard),
          matching: find.byType(PageView),
        )
        .evaluate()
        .length;
    final singleCardLayoutBuilders = find
        .descendant(
          of: find.byType(MarketplaceCard),
          matching: find.byType(LayoutBuilder),
        )
        .evaluate()
        .length;

    // Asset cache bucket dedup check
    tester.view.physicalSize = const Size(1600, 1800);
    tester.view.devicePixelRatio = 2.0;
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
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
    report['R3_card_and_bucket_cache'] = {
      'single_img_pageviews': singleCardPageViews,
      'single_img_layout_builders': singleCardLayoutBuilders,
      'asset_cached_entries': cache.currentSize,
      'asset_cache_mb': double.parse(
        (cache.currentSizeBytes / (1024 * 1024)).toStringAsFixed(2),
      ),
    };

    expect(find.byType(ForumServerRail), findsOneWidget);
    expect(singleCardPageViews, 0);
    expect(singleCardLayoutBuilders, 0);
    expect(cache.currentSize, lessThanOrEqualTo(12));
  });

  testWidgets('R4: DiscordMediaAttachment GIF 200w + GifPickerModal aislado', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    const giphyUrl = 'https://media.giphy.com/media/JIX9t2j0ZTN9S/giphy.gif';
    await HttpOverrides.runZoned(() async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: DiscordMediaAttachment(imageUrl: giphyUrl, title: 'Meme GIF'),
          ),
        ),
      );
      await tester.pump();
    }, createHttpClient: (_) => _MockHttpClient(tinyJpeg));

    final mediaImg = tester.widget<Image>(find.byType(Image).first);
    var mediaProvider = mediaImg.image;
    if (mediaProvider is ResizeImage) {
      mediaProvider = mediaProvider.imageProvider;
    }
    final mediaUrlUsed = mediaProvider is NetworkImage ? mediaProvider.url : '';
    final mediaRepaintBoundary = find
        .descendant(
          of: find.byType(DiscordMediaAttachment),
          matching: find.byType(RepaintBoundary),
        )
        .evaluate()
        .length;

    await HttpOverrides.runZoned(() async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(body: GifPickerModal(onGifSelected: (_) {})),
        ),
      );
      await tester.pump();
    }, createHttpClient: (_) => _MockHttpClient(tinyJpeg));

    final searchField = find.byType(TextField);
    int gifRootRebuilds = 0;
    final prevHook = debugOnRebuildDirtyWidget;
    debugOnRebuildDirtyWidget = (Element e, bool builtOnce) {
      if (e.widget is GifPickerModal) gifRootRebuilds++;
      prevHook?.call(e, builtOnce);
    };

    try {
      const term = 'risa feliz';
      for (int i = 1; i <= term.length; i++) {
        await tester.enterText(searchField, term.substring(0, i));
        await tester.pump();
      }
    } finally {
      debugOnRebuildDirtyWidget = prevHook;
    }

    report['R4_gif_and_picker_isolation'] = {
      'discord_gif_preview_url': mediaUrlUsed,
      'discord_gif_uses_200w': mediaUrlUsed.endsWith('/200w.gif'),
      'discord_repaint_boundaries': mediaRepaintBoundary,
      'gif_picker_root_rebuilds_typing': gifRootRebuilds,
    };

    expect(find.byType(GifPickerModal), findsOneWidget);
    expect(mediaUrlUsed.endsWith('/200w.gif'), isTrue);
    expect(mediaRepaintBoundary, greaterThanOrEqualTo(1));
    expect(gifRootRebuilds, 0);
  });

  testWidgets('R5: CacheService round-trip 400 ítems (~140 KB)', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final payload = List.generate(
      400,
      (i) => {
        'id': 'item_$i',
        'title': 'Artículo Universitario #$i con título extendido para prueba de caché',
        'description':
            'Descripción completa del artículo #$i en Campus Central USAC edificio T-3 nivel 1 zona 12.',
        'price': 45.0 + i,
        'category': 'libros',
        'tags': ['usac', 'ingenieria', 'calculo', 'sistemas'],
      },
    );

    final approxKb = double.parse(
      (utf8.encode(jsonEncode(payload)).length / 1024).toStringAsFixed(1),
    );

    List<dynamic>? decoded;
    final sw = Stopwatch()..start();
    await tester.runAsync(() async {
      await CacheService.setPersisted('perf_test', 'feed_400', payload);
      decoded = await CacheService.getPersisted<List<dynamic>>(
        'perf_test',
        'feed_400',
        (raw) => raw as List<dynamic>,
      );
    });
    sw.stop();

    report['R5_cache_large_json'] = {
      'payload_kb': approxKb,
      'decoded_count': decoded?.length ?? 0,
      'roundtrip_ms': sw.elapsedMilliseconds,
    };

    expect(decoded?.length, 400);
  });
}
