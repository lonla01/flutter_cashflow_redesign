/// Briques communes aux parseurs de relevés PDF (MTN MoMo, Afriland) :
/// reconstitution de mots et de lignes de texte à partir des caractères
/// positionnés extraits du PDF.
library;

/// Un caractère d'une page de relevé, avec sa boîte englobante en
/// coordonnées PDF (origine en bas à gauche : `top` > `bottom`). Produit par
/// l'extraction PDF (voir lib/services/statement_pdf_extractor.dart), dans
/// l'ordre de lecture du texte — espaces et retours à la ligne compris.
class StatementGlyph {
  const StatementGlyph({
    required this.page,
    required this.char,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final int page;
  final String char;
  final double left;
  final double top;
  final double right;
  final double bottom;
}

/// Mot reconstitué : suite de caractères non blancs consécutifs dans
/// l'ordre de lecture et sur une même ligne.
class StatementWord {
  StatementWord(this.page, this.left, this.y);
  final int page;
  final double left;

  /// Centre vertical du premier caractère alphanumérique (les boîtes des
  /// signes de ponctuation sont décalées verticalement).
  double y;
  bool _yFromAlnum = false;
  final StringBuffer _text = StringBuffer();

  String get text => _text.toString();
}

List<StatementWord> statementWords(List<StatementGlyph> glyphs) {
  final words = <StatementWord>[];
  StatementWord? cur;
  StatementGlyph? prev;
  final alnum = RegExp(r'[0-9A-Za-zÀ-ÿ]');
  for (final g in glyphs) {
    if (g.char.trim().isEmpty) {
      cur = null;
      prev = null;
      continue;
    }
    final mid = (g.top + g.bottom) / 2;
    final rupture = cur == null ||
        prev!.page != g.page ||
        g.left < prev.left ||
        g.left - prev.right > 3 ||
        (mid - (prev.top + prev.bottom) / 2).abs() > 3.5;
    if (rupture) {
      cur = StatementWord(g.page, g.left, mid);
      words.add(cur);
    }
    if (!cur._yFromAlnum && alnum.hasMatch(g.char)) {
      cur.y = mid;
      cur._yFromAlnum = true;
    }
    cur._text.write(g.char);
    prev = g;
  }
  return words;
}

/// Regroupe des mots en lignes (de haut en bas, puis de gauche à droite) et
/// les joint par [separateur] (une espace par défaut ; '' pour recoller une
/// valeur qu'une colonne étroite a coupée sur plusieurs lignes, comme un
/// identifiant ou un montant).
String statementText(List<StatementWord> words, {String separateur = ' '}) {
  final tries = [...words]..sort((a, b) => b.y.compareTo(a.y));
  final lignes = <List<StatementWord>>[];
  for (final w in tries) {
    if (lignes.isNotEmpty && (lignes.last.first.y - w.y).abs() <= 2.5) {
      lignes.last.add(w);
    } else {
      lignes.add([w]);
    }
  }
  return lignes
      .map((l) => (l..sort((a, b) => a.left.compareTo(b.left))).map((w) => w.text).join(' '))
      .join(separateur)
      .trim();
}
