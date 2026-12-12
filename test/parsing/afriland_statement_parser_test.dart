// Relevé Afriland First Bank synthétique (données fictives) reproduisant la
// mise en page de l'export PDF : colonnes étroites qui coupent identifiant,
// numéros, date, type et montant sur deux lignes, cellules d'une ligne
// centrées face aux cellules de deux, "---" quand il n'y a pas de
// contrepartie.

import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_money_tracker/db/app_database.dart';
import 'package:mobile_money_tracker/models/transaction.dart';
import 'package:mobile_money_tracker/parsing/afriland_statement_parser.dart';
import 'package:mobile_money_tracker/parsing/statement_layout.dart';
import 'package:mobile_money_tracker/services/afriland_statement_import_service.dart';
import 'package:mobile_money_tracker/services/categorization_service.dart';

const _hauteurPage = 842.0;

/// Place [texte] à partir de ([x], [yHaut]) — [yHaut] mesuré depuis le haut
/// de la page, comme on lit le relevé, puis converti en coordonnées PDF —
/// un caractère de 5 points de large, suivi d'un saut de ligne.
void _ecrire(List<StatementGlyph> out, int page, double x, double yHaut, String texte) {
  final y = _hauteurPage - yHaut;
  for (var i = 0; i < texte.length; i++) {
    final dy = '.-_,'.contains(texte[i]) ? -2.5 : 0.0;
    out.add(StatementGlyph(
      page: page,
      char: texte[i],
      left: x + i * 5,
      right: x + i * 5 + 4.4,
      top: y + dy + 3,
      bottom: y + dy - 3,
    ));
  }
  out.add(StatementGlyph(page: page, char: '\n', left: x, right: x, top: y, bottom: y));
}

void _enTete(List<StatementGlyph> g, int page, double y) {
  _ecrire(g, page, 61, y - 7, 'Trans');
  _ecrire(g, page, 61, y + 7, 'ID');
  _ecrire(g, page, 113, y, 'From');
  _ecrire(g, page, 179, y, 'To');
  _ecrire(g, page, 245, y, 'date');
  _ecrire(g, page, 329, y, 'Type');
  _ecrire(g, page, 370, y - 7, 'Amou');
  _ecrire(g, page, 370, y + 7, 'nt');
  _ecrire(g, page, 419, y, 'Reason');
}

/// Une transaction dont la première ligne est à [y] (depuis le haut) :
/// chaque colonne reçoit une ou plusieurs lignes, espacées de 11 points et
/// centrées verticalement sur la hauteur de la transaction.
void _ligne(
  List<StatementGlyph> g,
  int page,
  double y, {
  required List<String> id,
  required List<String> de,
  required List<String> vers,
  required List<String> date,
  required List<String> type,
  required List<String> montant,
  required List<String> motif,
}) {
  final cellules = [id, de, vers, date, type, montant, motif];
  final hauteur = cellules.map((c) => c.length).reduce((a, b) => a > b ? a : b);
  void colonne(double x, List<String> lignes) {
    final debut = y + (hauteur - lignes.length) * 5.5;
    for (var i = 0; i < lignes.length; i++) {
      _ecrire(g, page, x, debut + i * 11, lignes[i]);
    }
  }

  colonne(61, id);
  colonne(113, de);
  colonne(179, vers);
  colonne(245, date);
  colonne(329, type);
  colonne(370, montant);
  colonne(419, motif);
}

List<StatementGlyph> _releve() {
  final g = <StatementGlyph>[];
  _ecrire(g, 1, 56, 73, 'Transactions');
  _ecrire(g, 1, 56, 308, 'Account Number: 237600000001');
  _ecrire(g, 1, 56, 345, 'December 05, 2026-December 12, 2026');
  _enTete(g, 1, 394);
  _ligne(g, 1, 424,
      id: ['1600000', '1'],
      de: ['2376000000', '01'],
      vers: ['---'],
      date: ['December 07,', '2026'],
      type: ['Debite', 'd'],
      montant: ['90000.0'],
      motif: ['Fers de 06']);
  _ligne(g, 1, 456,
      id: ['1600000', '2'],
      de: ['---'],
      vers: ['2376000000', '01'],
      date: ['December 07,', '2026'],
      type: ['Credite', 'd'],
      montant: ['90000.0'],
      motif: ['Top up through bank']);
  _ligne(g, 1, 488,
      id: ['1600000', '3'],
      de: ['2376000000', '01'],
      vers: ['---'],
      date: ['December 05,', '2026'],
      type: ['Debite', 'd'],
      montant: ['130000.', '0'],
      motif: ["Main d'oeuvre. 25", 'sacs', 'et ciment']);
  _ligne(g, 1, 541,
      id: ['1600000', '4'],
      de: ['2376000000', '01'],
      vers: ['2376000000', '99'],
      date: ['December 04,', '2026'],
      type: ['Debite', 'd'],
      montant: ['2500.0'],
      motif: ['Remboursement']);
  // Page suivante sans en-tête de tableau : reprend les colonnes de la
  // page 1.
  _ligne(g, 2, 60,
      id: ['1600000', '5'],
      de: ['2376000000', '88'],
      vers: ['2376000000', '01'],
      date: ['December 03,', '2026'],
      type: ['Credite', 'd'],
      montant: ['7000.0'],
      motif: ['Cotisation']);
  _ecrire(g, 2, 56, 800, 'Page 2 of 2');
  return g;
}

void main() {
  group('parseAfrilandStatement', () {
    test('recolle les valeurs coupées sur plusieurs lignes, sur toutes les pages', () {
      final res = parseAfrilandStatement(_releve());

      expect(res.numeroCompte, '237600000001');
      expect(res.rows.map((r) => r.idTransaction),
          ['16000001', '16000002', '16000003', '16000004', '16000005']);

      final a = res.rows[0];
      expect(a.de, '237600000001');
      expect(a.vers, isNull);
      expect(a.date, DateTime(2026, 12, 7));
      expect(a.sens, AfrilandDirection.debit);
      expect(a.montant, 90000);
      expect(a.motif, 'Fers de 06');

      expect(res.rows[1].sens, AfrilandDirection.credit);
      expect(res.rows[1].de, isNull);
      expect(res.rows[1].motif, 'Top up through bank');
      expect(res.rows[2].montant, 130000);
      expect(res.rows[2].motif, "Main d'oeuvre. 25 sacs et ciment");
      expect(res.rows[3].vers, '237600000099');
      expect(res.rows[4].date, DateTime(2026, 12, 3));
      expect(res.rows[4].montant, 7000);
    });

    test('un document sans tableau Afriland ne donne aucune ligne', () {
      final g = <StatementGlyph>[];
      _ecrire(g, 1, 40, 100, 'Facture du December 07, 2026 montant 1000');
      expect(parseAfrilandStatement(g).rows, isEmpty);
    });
  });

  group('afrilandStatementRowToTransaction', () {
    final rows = parseAfrilandStatement(_releve()).rows;

    test('débit sans destinataire : retrait, motif en note', () {
      final tx = afrilandStatementRowToTransaction(rows[0]);
      expect(tx.source, TransactionSource.afrilandBank);
      expect(tx.type, TransactionType.retrait);
      expect(tx.montant, 90000);
      expect(tx.montantNet, 90000);
      expect(tx.montantSigne, -90000);
      expect(tx.contactNumero, isNull);
      expect(tx.idTransactionOperateur, 'AFRILAND-16000001');
      expect(tx.notes, 'Fers de 06');
      expect(tx.soldeApres, isNull);
    });

    test('crédit sans origine : dépôt ; avec contrepartie : transferts', () {
      expect(afrilandStatementRowToTransaction(rows[1]).type, TransactionType.depotRecu);
      expect(afrilandStatementRowToTransaction(rows[1]).montantSigne, 90000);

      final envoi = afrilandStatementRowToTransaction(rows[3]);
      expect(envoi.type, TransactionType.transfertEnvoye);
      expect(envoi.contactNumero, '237600000099');

      final reception = afrilandStatementRowToTransaction(rows[4]);
      expect(reception.type, TransactionType.reception);
      expect(reception.contactNumero, '237600000088');
    });
  });

  group('AfrilandStatementImportService', () {
    late AppDatabase db;
    late AfrilandStatementImportService service;

    setUp(() {
      db = AppDatabase.withExecutor(NativeDatabase.memory());
      service = AfrilandStatementImportService(
        db,
        CategorizationService(db),
        extractor: (_) async => _releve(),
      );
    });

    tearDown(() => db.close());

    test('importe, puis ignore les doublons à la réimportation', () async {
      final premier = await service.importer(Uint8List(0));
      expect(premier.lues, 5);
      expect(premier.importees, 5);
      expect(premier.debut, DateTime(2026, 12, 3));
      expect(premier.fin, DateTime(2026, 12, 7));
      expect(await db.countTransactions(), 5);
      expect(await db.getSyncableEntries(), hasLength(5));

      final second = await service.importer(Uint8List(0));
      expect(second.importees, 0);
      expect(second.dejaPresentes, 5);
      expect(await db.countTransactions(), 5);
    });

    test('refuse un fichier qui n\'est pas un relevé', () async {
      final autre = AfrilandStatementImportService(db, CategorizationService(db),
          extractor: (_) async => const []);
      expect(() => autre.importer(Uint8List(0)),
          throwsA(isA<AfrilandStatementFormatException>()));
    });
  });
}
