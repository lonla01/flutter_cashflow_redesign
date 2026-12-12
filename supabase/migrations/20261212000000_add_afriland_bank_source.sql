-- Ajoute 'afriland_bank' aux valeurs autorisées de transactions.source,
-- pour les transactions importées d'un relevé PDF Afriland First Bank — voir
-- lib/parsing/afriland_statement_parser.dart et
-- sourceToString/sourceFromString dans lib/models/transaction.dart.
--
-- À exécuter UNE FOIS, manuellement, via l'éditeur SQL de CHAQUE projet
-- Supabase existant (schema.sql a été mis à jour pour toute nouvelle
-- installation). Tant qu'elle n'est pas appliquée, la synchronisation des
-- transactions Afriland est refusée par la contrainte : elles restent en
-- base locale, leur entrée de synchronisation passe en `echec`, et le
-- bouton "Réessayer maintenant" (écran de connexion) les renvoie une fois
-- la migration appliquée.
--
-- Même nom de contrainte que dans 20260914000000_add_manuel_source.sql.

alter table public.transactions drop constraint if exists transactions_source_check;
alter table public.transactions add constraint transactions_source_check
  check (source in ('orange_money', 'mtn_momo', 'manuel', 'afriland_bank'));
