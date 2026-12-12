import '../models/transaction.dart';
import 'statement_layout.dart';

/// Sens d'une ligne de relevé Afriland (colonne "Type").
enum AfrilandDirection { debit, credit }

/// Une ligne du tableau "Transactions" d'un relevé Afriland First Bank
/// (export PDF : colonnes Trans ID, From, To, date, Type, Amount, Reason).
class AfrilandStatementRow {
  const AfrilandStatementRow({
    required this.idTransaction,
    required this.de,
    required this.vers,
    required this.date,
    required this.sens,
    required this.montant,
    required this.motif,
  });

  final String idTransaction;

  /// Colonnes "From" / "To" : numéro de compte, ou null quand le relevé
  /// imprime "---" (pas de contrepartie : dépôt depuis la banque, retrait...).
  final String? de;
  final String? vers;

  /// Le relevé ne donne que le jour : heure à 00:00.
  final DateTime date;
  final AfrilandDirection sens;

  /// Montant positif ; le sens est donné par [sens].
  final double montant;

  /// Colonne "Reason" (libellé saisi au moment de l'opération).
  final String motif;
}

class AfrilandStatementParseResult {
  const AfrilandStatementParseResult({required this.rows, this.numeroCompte});

  /// Lignes dans l'ordre du relevé (la plus récente d'abord).
  final List<AfrilandStatementRow> rows;

  /// "Account Number" imprimé en tête du relevé, s'il a été trouvé.
  final String? numeroCompte;
}

const _mois = {
  'january': 1, 'february': 2, 'march': 3, 'april': 4, 'may': 5, 'june': 6,
  'july': 7, 'august': 8, 'september': 9, 'october': 10, 'november': 11, 'december': 12,
  'janvier': 1, 'février': 2, 'fevrier': 2, 'mars': 3, 'avril': 4, 'mai': 5, 'juin': 6,
  'juillet': 7, 'août': 8, 'aout': 8, 'septembre': 9, 'octobre': 10, 'novembre': 11,
  'décembre': 12, 'decembre': 12,
};

// "December 07, 2026", éventuellement suivi d'une heure.
final _date = RegExp(r'^([^\s\d,]+)\s+(\d{1,2}),?\s+(\d{4})(?:\s+(\d{1,2}):(\d{2}))?$');

enum _Col { id, de, vers, date, type, montant, motif }

/// Écart vertical (en points) au-delà duquel deux lignes de texte
/// successives appartiennent à deux transactions différentes. Dans une
/// cellule, les lignes sont espacées d'environ 11 points (ou 5,5 quand une
/// cellule d'une ligne est centrée face à une cellule de deux) ; entre deux
/// transactions, l'écart dépasse 20 points.
const _ecartEntreLignes = 16.0;

/// Analyse un relevé Afriland à partir des caractères positionnés de ses
/// pages. Les colonnes sont repérées par la position de leur en-tête (une
/// page sans en-tête reprend celles de la page précédente). Les colonnes
/// étant étroites, une même valeur (identifiant, date, montant) est souvent
/// coupée sur plusieurs lignes : les transactions sont donc délimitées par
/// les grands écarts verticaux entre lignes de texte, puis chaque mot est
/// rattaché à la colonne sous laquelle il commence.
AfrilandStatementParseResult parseAfrilandStatement(List<StatementGlyph> glyphs) {
  final parPage = <int, List<StatementWord>>{};
  final mots = statementWords(glyphs);
  for (final w in mots) {
    (parPage[w.page] ??= []).add(w);
  }

  String? numeroCompte;
  for (var i = 0; i + 1 < mots.length; i++) {
    if (mots[i].text == 'Number:' && RegExp(r'^\d{6,}$').hasMatch(mots[i + 1].text)) {
      numeroCompte = mots[i + 1].text;
      break;
    }
  }

  final rows = <AfrilandStatementRow>[];
  List<MapEntry<_Col, double>>? bornes;
  for (final page in parPage.keys.toList()..sort()) {
    var words = parPage[page]!;
    final motif = words.where((w) => w.text == 'Reason').firstOrNull;
    if (motif != null) {
      final hy = motif.y;
      final enTete = words.where((w) => (w.y - hy).abs() <= 12).toList();
      double? x(bool Function(String) test) =>
          enTete.where((w) => test(w.text)).firstOrNull?.left;
      final positions = {
        _Col.id: x((t) => t == 'Trans'),
        _Col.de: x((t) => t == 'From'),
        _Col.vers: x((t) => t == 'To'),
        _Col.date: x((t) => t.toLowerCase() == 'date'),
        _Col.type: x((t) => t == 'Type'),
        _Col.montant: x((t) => t.startsWith('Amou')),
        _Col.motif: motif.left,
      };
      if (positions.values.every((v) => v != null)) {
        bornes = positions.entries.map((e) => MapEntry(e.key, e.value!)).toList()
          ..sort((a, b) => a.value.compareTo(b.value));
        words = words.where((w) => w.y < hy - 12).toList();
      }
    }
    final colonnes = bornes;
    if (colonnes == null) continue;
    // Les valeurs peuvent commencer un peu avant le début de leur en-tête.
    _Col colonne(double left) =>
        colonnes.lastWhere((e) => e.value <= left + 3, orElse: () => colonnes.first).key;

    // Découpage en transactions, de haut en bas.
    final tries = [...words]..sort((a, b) => b.y.compareTo(a.y));
    final groupes = <List<StatementWord>>[];
    for (final w in tries) {
      if (groupes.isEmpty || groupes.last.last.y - w.y > _ecartEntreLignes) {
        groupes.add([w]);
      } else {
        groupes.last.add(w);
      }
    }

    for (final groupe in groupes) {
      final cellules = <_Col, List<StatementWord>>{};
      for (final w in groupe) {
        (cellules[colonne(w.left)] ??= []).add(w);
      }
      String cell(_Col c, {String separateur = ' '}) =>
          statementText(cellules[c] ?? const [], separateur: separateur);
      String? compte(_Col c) {
        final v = cell(c, separateur: '');
        return RegExp(r'^-+$').hasMatch(v) || v.isEmpty ? null : v;
      }

      final id = cell(_Col.id, separateur: '');
      final type = cell(_Col.type, separateur: '').toLowerCase();
      final montant =
          double.tryParse(cell(_Col.montant, separateur: '').replaceAll(RegExp(r'[^0-9.]'), ''));
      final m = _date.firstMatch(cell(_Col.date));
      final mois = m == null ? null : _mois[m.group(1)!.toLowerCase()];
      final sens = type.startsWith('debit')
          ? AfrilandDirection.debit
          : type.startsWith('credit')
              ? AfrilandDirection.credit
              : null;
      if (!RegExp(r'^\d{5,}$').hasMatch(id) ||
          m == null ||
          mois == null ||
          sens == null ||
          montant == null) {
        continue;
      }
      rows.add(AfrilandStatementRow(
        idTransaction: id,
        de: compte(_Col.de),
        vers: compte(_Col.vers),
        date: DateTime(
          int.parse(m.group(3)!),
          mois,
          int.parse(m.group(2)!),
          int.tryParse(m.group(4) ?? '') ?? 0,
          int.tryParse(m.group(5) ?? '') ?? 0,
        ),
        sens: sens,
        montant: montant,
        motif: cell(_Col.motif),
      ));
    }
  }
  return AfrilandStatementParseResult(rows: rows, numeroCompte: numeroCompte);
}

/// Préfixe des identifiants de transaction Afriland en base : les
/// identifiants du relevé (8 chiffres) ne doivent pas pouvoir entrer en
/// collision avec ceux d'un opérateur mobile, qui servent aussi à la
/// dé-duplication (voir AppDatabase.insertTransactionIfNew).
const afrilandIdPrefix = 'AFRILAND-';

/// Convertit une ligne de relevé en transaction de l'app. Le type dépend du
/// sens et de la présence d'une contrepartie : un crédit sans compte
/// d'origine ("Top up through bank") est un dépôt, un débit sans compte
/// destinataire une sortie d'argent (retrait) ; avec un compte en face,
/// c'est un transfert reçu ou envoyé.
MoneyTransaction afrilandStatementRowToTransaction(AfrilandStatementRow row) {
  final credit = row.sens == AfrilandDirection.credit;
  final contrepartie = credit ? row.de : row.vers;
  final numero = contrepartie?.replaceAll(RegExp(r'[^0-9]'), '');
  final TransactionType type;
  if (credit) {
    type = contrepartie == null ? TransactionType.depotRecu : TransactionType.reception;
  } else {
    type = contrepartie == null ? TransactionType.retrait : TransactionType.transfertEnvoye;
  }
  return MoneyTransaction(
    source: TransactionSource.afrilandBank,
    type: type,
    montant: row.montant,
    montantNet: row.montant,
    contactNumero: numero == null || numero.isEmpty ? null : numero,
    dateTransaction: row.date,
    idTransactionOperateur: '$afrilandIdPrefix${row.idTransaction}',
    notes: row.motif,
  );
}
