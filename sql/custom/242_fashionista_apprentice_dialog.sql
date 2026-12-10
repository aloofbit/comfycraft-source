-- ============================================================================
--  THE FASHIONISTA APPRENTICES SELL THE FASHION COIN SHOPS  (tw_world)
-- ============================================================================
--  Applied with:
--
--    Get-Content sql\custom\242_fashionista_apprentice_dialog.sql | `
--      DB\bin\mariadb.exe -h 127.0.0.1 -P 3307 -u root tw_world
--
--  then, in the mangosd console, in this order:
--
--    reload creature_template
--    reload broadcast_text
--    reload npc_text
--    reload gossip_menu
--    reload gossip_menu_option
--
--  The text reloads come first, or gossip_menu drops the dialog's page for a
--  text_id it does not know ("non-existing text_id"), and the apprentices
--  open an empty window. Saving the dialog in /admin/dialogs sends the same
--  chain.
--
--  THEN RESTART, or target each apprentice and .die, then .respawn. A spawned
--  creature copies gossip_menu_id from its template when it spawns.
--
--  Ophelia Worthington (51292, Stormwind) and Zora (51293, Orgrimmar) get the
--  dialog "Fashionista Apprentice". It has six buttons:
--
--    Summer Collection   their own gold shop (vendor_id 1500006, shop 0)
--    Tabards             Fashion: Tabards
--    Robes and dresses   Fashion: Robes and Dresses
--    Shirts and shoes    Fashion: Shirts and Shoes
--    Skins               Fashion: Skins
--    Morphs              Fashion: Morphs
--
--  The five Fashion: shops cost Fashion Coins (51217). Illusionist Sarielle,
--  a bot NPC, sells the same five.
--
--  THE DIALOG IS MADE IN /admin/dialogs, NOT HERE. Dialog and page numbers
--  differ on each server (docs/features/content-transfer.md), so this file
--  finds the dialog by name. On production, import the dialog first (Export
--  on its page in /admin/dialogs; the file carries the five shops too). If
--  the dialog is missing, this file changes nothing.
--
--  The apprentices are stock creatures, so the dialogs list does not count
--  them as users of the dialog.
--
--  Their quests (60030-60036) still show in the same window. npc_flags 7
--  (gossip, quest giver, vendor) already has the vendor bit the buttons need.
--
--  Safe to run again.
-- ============================================================================

SET @menu := (SELECT root_menu_id FROM dialog WHERE name = 'Fashionista Apprentice');

UPDATE creature_template
   SET gossip_menu_id = @menu
 WHERE entry IN (51292, 51293)
   AND @menu IS NOT NULL;

SELECT entry, name, gossip_menu_id, npc_flags, vendor_id
  FROM creature_template WHERE entry IN (51292, 51293);
