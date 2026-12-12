import 'dart:typed_data';

import 'package:pdfrx/pdfrx.dart';

import '../parsing/statement_layout.dart';

/// Extrait les caractères positionnés de toutes les pages d'un PDF.
/// Remplaçable dans les tests, pour ne pas dépendre de PDFium.
typedef StatementGlyphExtractor = Future<List<StatementGlyph>> Function(Uint8List pdf);

/// Extraction réelle via PDFium (pdfrx), partagée par les imports de
/// relevés (MTN MoMo, Afriland).
Future<List<StatementGlyph>> extraireGlyphesPdf(Uint8List pdf) async {
  await pdfrxFlutterInitialize();
  final doc = await PdfDocument.openData(pdf);
  try {
    final glyphs = <StatementGlyph>[];
    for (final page in doc.pages) {
      final texte = await page.loadText();
      if (texte == null) continue;
      for (var i = 0; i < texte.fullText.length; i++) {
        final r = texte.charRects[i];
        glyphs.add(StatementGlyph(
          page: page.pageNumber,
          char: texte.fullText[i],
          left: r.left,
          top: r.top,
          right: r.right,
          bottom: r.bottom,
        ));
      }
    }
    return glyphs;
  } finally {
    await doc.dispose();
  }
}
