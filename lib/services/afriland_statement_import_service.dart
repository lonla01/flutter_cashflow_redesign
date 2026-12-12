import 'dart:typed_data';

import '../db/app_database.dart';
import '../parsing/afriland_statement_parser.dart';
import 'categorization_service.dart';
import 'statement_pdf_extractor.dart';

/// Le fichier choisi n'est pas un relevé Afriland lisible.
class AfrilandStatementFormatException implements Exception {
  @override
  String toString() =>
      "Ce fichier ne ressemble pas à un relevé Afriland : aucune transaction n'a pu y être lue.";
}

class AfrilandStatementImportSummary {
  const AfrilandStatementImportSummary({
    required this.lues,
    required this.importees,
    required this.debut,
    required this.fin,
  });

  /// Transactions lues dans le relevé.
  final int lues;

  /// Transactions nouvellement ajoutées ; les autres étaient déjà présentes
  /// (même identifiant de transaction, via un import précédent).
  final int importees;
  final DateTime debut;
  final DateTime fin;

  int get dejaPresentes => lues - importees;
}

/// Importe un relevé PDF Afriland First Bank. Chaque ligne suit le même
/// chemin qu'un SMS détecté (catégorisation, dé-duplication par
/// identifiant de transaction, mise en file de synchronisation) :
/// réimporter un relevé, ou un relevé qui chevauche le précédent, ne crée
/// aucun doublon.
class AfrilandStatementImportService {
  AfrilandStatementImportService(
    this.db,
    this.categorization, {
    StatementGlyphExtractor? extractor,
  }) : _extractor = extractor ?? extraireGlyphesPdf;

  final AppDatabase db;
  final CategorizationService categorization;
  final StatementGlyphExtractor _extractor;

  Future<AfrilandStatementImportSummary> importer(Uint8List pdf) async {
    final resultat = parseAfrilandStatement(await _extractor(pdf));
    if (resultat.rows.isEmpty) throw AfrilandStatementFormatException();

    var importees = 0;
    for (final row in resultat.rows) {
      final tx = afrilandStatementRowToTransaction(row);
      tx.categorie = await categorization.suggestCategory(tx);
      if (await db.insertTransactionIfNew(tx)) importees++;
    }
    final dates = resultat.rows.map((r) => r.date).toList()..sort();
    return AfrilandStatementImportSummary(
      lues: resultat.rows.length,
      importees: importees,
      debut: dates.first,
      fin: dates.last,
    );
  }
}
