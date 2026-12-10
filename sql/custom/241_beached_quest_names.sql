-- ============================================================================
--  Darkshore beached remains: one name for each place (tw_world)
-- ============================================================================
--  Applied with:
--
--    Get-Content sql\custom\241_beached_quest_names.sql | `
--      DB\bin\mariadb.exe -h 127.0.0.1 -P 3307 -u root tw_world
--
--  then, in the mangosd console, no restart:
--
--    reload item_template
--    reload quest_template
--
--  Gwennyth Bly'Leggonde in Auberdine takes nine quests. Four were all called
--  "Beached Sea Creature" and five "Beached Sea Turtle". Each needs its own
--  item, and those items shared three names and icons. Bug 155: a player held
--  4730 and its bones, and the window that opened was 4728, with Continue
--  greyed. Each quest and item now names its place.
--
--    Quest  Level  Item   Place (spawn x, y)
--    4723   13     12242  Mist's Edge        (6956, 195)
--    4728   14     31830  Abandoned Camp     (5238, 583)
--    4730   16     31831  Murloc Camp        (4805, 800)
--    4733   19     31832  Twilight Shore     (4515, 894)
--    4722   13     12289  South of Auberdine (5618, 512)
--    4725   15     12292  North Carriage     (7433, 47)
--    4727   15     31833  Far North          (7543, -537)
--    4731   19     31835  South Carriage     (4679, 867)
--    4732   19     31834  Twilight Shore     (4596, 896)
--
--  Only the English text changes. locales_quest and locales_item keep the old
--  names for other client languages. Players see the new names after a client
--  restart. Re-runnable: every SET is a fixed value.
-- ============================================================================

-- Items
UPDATE item_template SET name = 'Sea Creature Bones, Mist''s Edge'     WHERE entry = 12242;
UPDATE item_template SET name = 'Sea Creature Bones, Abandoned Camp'   WHERE entry = 31830;
UPDATE item_template SET name = 'Sea Creature Bones, Murloc Camp'      WHERE entry = 31831;
UPDATE item_template SET name = 'Sea Creature Bones, Twilight Shore'   WHERE entry = 31832;
UPDATE item_template SET name = 'Sea Turtle Remains, South of Auberdine' WHERE entry = 12289;
UPDATE item_template SET name = 'Strangely Marked Box, North'          WHERE entry = 12292;
UPDATE item_template SET name = 'Sea Turtle Remains, Far North'        WHERE entry = 31833;
UPDATE item_template SET name = 'Strangely Marked Box, South'          WHERE entry = 31835;
UPDATE item_template SET name = 'Sea Turtle Remains, Twilight Shore'   WHERE entry = 31834;

-- Quests: the title and the objective that names the item
UPDATE quest_template SET Title = 'Beached Sea Creature: Mist''s Edge',
  Objectives = 'Take the Sea Creature Bones, Mist''s Edge to Gwennyth Bly''Leggonde in Auberdine.'
  WHERE entry = 4723;
UPDATE quest_template SET Title = 'Beached Sea Creature: Abandoned Camp',
  Objectives = 'Take the Sea Creature Bones, Abandoned Camp to Gwennyth Bly''Leggonde in Auberdine.'
  WHERE entry = 4728;
UPDATE quest_template SET Title = 'Beached Sea Creature: Murloc Camp',
  Objectives = 'Take the Sea Creature Bones, Murloc Camp to Gwennyth Bly''Leggonde in Auberdine.'
  WHERE entry = 4730;
UPDATE quest_template SET Title = 'Beached Sea Creature: Twilight Shore',
  Objectives = 'Take the Sea Creature Bones, Twilight Shore to Gwennyth Bly''Leggonde in Auberdine.'
  WHERE entry = 4733;
UPDATE quest_template SET Title = 'Beached Sea Turtle: South of Auberdine',
  Objectives = 'Take the Sea Turtle Remains, South of Auberdine to Gwennyth Bly''Leggonde in Auberdine.'
  WHERE entry = 4722;
UPDATE quest_template SET Title = 'Beached Sea Turtle: North Carriage',
  Objectives = 'Take the Strangely Marked Box, North to Gwennyth Bly''Leggonde in Auberdine.'
  WHERE entry = 4725;
UPDATE quest_template SET Title = 'Beached Sea Turtle: Far North',
  Objectives = 'Take the Sea Turtle Remains, Far North to Gwennyth Bly''Leggonde in Auberdine.'
  WHERE entry = 4727;
UPDATE quest_template SET Title = 'Beached Sea Turtle: South Carriage',
  Objectives = 'Take the Strangely Marked Box, South to Gwennyth Bly''Leggonde in Auberdine.'
  WHERE entry = 4731;
UPDATE quest_template SET Title = 'Beached Sea Turtle: Twilight Shore',
  Objectives = 'Take the Sea Turtle Remains, Twilight Shore to Gwennyth Bly''Leggonde in Auberdine.'
  WHERE entry = 4732;
