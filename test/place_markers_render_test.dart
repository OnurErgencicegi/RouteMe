// 📁 test/place_markers_render_test.dart
//
// Harita işaretlerinin ve önizleme kartının hatasız çizildiğini denetler
// (taşma, eksik boyut vb.). Göz kontrolü için çizimi
// build/ss/_parcalar_test.png dosyasına da yazar.
//
// Çalıştırma:  flutter test test/place_markers_render_test.dart
//
// Not: testte ağ yoktur; fotoğrafların yerinde bekleme görünümü çıkar.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:routeappyeni/map+directions/map/custom_markers.dart';
import 'package:routeappyeni/map+directions/map/marker_layout.dart';
import 'package:routeappyeni/map+directions/map/place_markers.dart';
import 'package:routeappyeni/map+directions/map/place_preview.dart';

/// Testlerde varsayılan yazı tipi kare kutulardır; gerçek görünüm için
/// Flutter'ın kendi Roboto ve simge dosyaları yüklenir (varsa).
Future<void> loadFonts() async {
  final Directory artifacts = File(Platform.resolvedExecutable).parent.parent.parent;
  final Directory fonts = Directory('${artifacts.path}/material_fonts');
  if (!fonts.existsSync()) return;
  Future<ByteData> read(String name) async {
    final bytes = await File('${fonts.path}/$name').readAsBytes();
    return ByteData.view(bytes.buffer);
  }

  final roboto = FontLoader('Roboto');
  for (final f in ['regular', 'medium', 'bold', 'black']) {
    roboto.addFont(read('roboto-$f.ttf'));
  }
  await roboto.load();
  final icons = FontLoader('MaterialIcons')
    ..addFont(read('materialicons-regular.otf'));
  await icons.load();
}

Widget at(double x, double y, Widget child) =>
    Positioned(left: x, top: y, child: child);

void main() {
  testWidgets('işaretler ve kart hatasız çizilir', (tester) async {
    await tester.runAsync(loadFonts);
    await tester.runAsync(CustomMarkers.loadIcons);
    // Fotoğraf önbelleği telefonun geçici klasörünü sorar; testte yerini
    // geçici bir klasör tutar.
    final Directory tmp = Directory.systemTemp.createTempSync('isaret_test');
    addTearDown(() {
      try {
        tmp.deleteSync(recursive: true);
      } catch (_) {}
    });
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (MethodCall call) async => tmp.path,
    );
    debugDisableShadows = false;

    tester.view.physicalSize = const Size(1080, 2760);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    const wiki = 'http://commons.wikimedia.org/wiki/Special:FilePath/A.jpg';
    final key = GlobalKey();

    PlacePreviewCard card(PlacePreviewData d) =>
        PlacePreviewCard(data: d, onOpen: () {}, onToggleWish: () {});

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: 'Roboto'),
      home: Scaffold(
        backgroundColor: const Color(0xFFE6ECE9),
        body: RepaintBoundary(
          key: key,
          child: ColoredBox(
            color: const Color(0xFFE6ECE9),
            child: Stack(
              children: [
                // Simgeler
                at(8, 8, PlaceCoin.get(typeId: 46, size: LayoutSpec.coinSize)),
                at(52, 8, PlaceCoin.get(typeId: 43, size: LayoutSpec.coinSize)),
                at(96, 8,
                    PlaceCoin.get(typeId: 9, size: LayoutSpec.coinSize, gold: true)),
                at(140, 8,
                    PlaceCoin.get(typeId: 11, size: LayoutSpec.coinSize, visited: true)),
                at(184, 8,
                    PlaceCoin.get(typeId: 1, size: LayoutSpec.featureSize, gold: true)),
                at(236, 8,
                    PlaceCoin.get(typeId: 18, size: LayoutSpec.featureSize, wish: true)),
                at(288, 8,
                    PlaceCoin.get(typeId: 7, size: LayoutSpec.featureSize, gold: true, visited: true)),
                // Noktalar ve kalp
                at(8, 60, const PlaceDot()),
                at(30, 60, const PlaceDot()),
                at(60, 58, const WishHeart()),
                // Kümeler
                at(100, 52, GlassCluster.get(7, hasMustSee: false)),
                at(150, 50, GlassCluster.get(23, hasMustSee: true)),
                at(206, 48, GlassCluster.get(86, hasMustSee: false)),
                at(266, 44, GlassCluster.get(1240, hasMustSee: true)),
                // Adlar
                at(8, 118, HaloLabel(spec: LabelSpec('Hadrian Kapısı'))),
                at(110, 118,
                    HaloLabel(spec: LabelSpec('Antalya Atatürk Evi ve Müzesi'))),
                at(230, 118,
                    HaloLabel(
                        spec: LabelSpec('Suna ve İnan Kıraç Kaleiçi Müzesi',
                            align: TextAlign.left))),
                // Fotoğraflar (testte ağ yok: bekleme görünümü)
                at(4, 152,
                    const PhotoTile(imageUrl: wiki, width: 52, height: 60, typeId: 7)),
                at(84, 152,
                    const PhotoTile(
                        imageUrl: wiki, width: 52, height: 60, typeId: 1, visited: true)),
                at(164, 152,
                    const PhotoTile(
                        imageUrl: wiki, width: 52, height: 60, typeId: 18, wish: true)),
                at(244, 152,
                    const PhotoTile(
                        imageUrl: wiki,
                        width: 48,
                        height: 56,
                        typeId: 9,
                        chip: '+115',
                        stacked: true)),
                // Kartlar
                at(
                    6,
                    250,
                    SizedBox(
                      width: PlacePreviewCard.width,
                      child: card(const PlacePreviewData(
                        id: 1,
                        point: LatLng(36.88, 30.70),
                        name: 'Antalya Atatürk Evi ve Müzesi Uzun Adlı Yer',
                        imageUrl: wiki,
                        typeId: 1,
                        mustSee: true,
                        visited: true,
                        wished: false,
                        distance: '350 m uzakta',
                      )),
                    )),
                at(
                    72,
                    790,
                    SizedBox(
                      width: PlacePreviewCard.width,
                      child: card(const PlacePreviewData(
                        id: 2,
                        point: LatLng(36.88, 30.70),
                        name: 'Kahve Dünyası',
                        imageUrl: '',
                        typeId: 46,
                        mustSee: false,
                        visited: false,
                        wished: true,
                        distance: '2,4 km uzakta',
                      )),
                    )),
                at(
                    136,
                    520,
                    SizedBox(
                      width: PlacePreviewCard.width,
                      child: card(const PlacePreviewData(
                        id: 3,
                        point: LatLng(36.88, 30.70),
                        name: 'Yivli Minare',
                        imageUrl: wiki,
                        typeId: 9,
                        mustSee: true,
                        visited: false,
                        wished: true,
                      )),
                    )),
              ],
            ),
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));

    // Kart yükseklikleri, haritanın kayması için varsayılan sınırı aşmamalı
    for (final element in find.byType(PlacePreviewCard).evaluate()) {
      final PlacePreviewCard w = element.widget as PlacePreviewCard;
      final double h = (element.renderObject as RenderBox).size.height;
      expect(h, lessThanOrEqualTo(PlacePreviewCard.maxHeightFor(w.data)),
          reason: w.data.name);
    }

    final boundary =
        key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final ui.Image image = await boundary.toImage(pixelRatio: 3);
      final ByteData? bytes =
          await image.toByteData(format: ui.ImageByteFormat.png);
      final out = File('build/ss/_parcalar_test.png');
      out.parent.createSync(recursive: true);
      out.writeAsBytesSync(bytes!.buffer.asUint8List());
    });

    expect(tester.takeException(), isNull);

    // Bekleyen fotoğraf isteklerinin bitmesi için ekran boşaltılır.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    // Fotoğraf önbelleğinin temizlik sayacı (10 sn) da bitsin.
    for (int i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 11));
    }
    debugDisableShadows = true;
  });
}
