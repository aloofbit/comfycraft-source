-- ============================================================================
--  Fashion Demands Sacrifices (level 50): 5 Runecloth, 2 Star Ruby
--  (tw_world)
-- ============================================================================
--  Applied with:
--
--    Get-Content sql\custom\239_fashion_level_50.sql | `
--      DB\bin\mariadb.exe -h 127.0.0.1 -P 3307 -u root tw_world
--
--  then, in the mangosd console, no restart:
--
--    reload quest_template
--
--  Upstream 60034 asks for 5 Bolt of Mageweave, 5 Star Ruby, 1 White Wedding
--  Dress and 1 Deadly Bronze Poniard. The dress (10040) comes only from
--  Tailoring and the poniard (3490) only from Blacksmithing, so both are
--  removed. Bolt of Mageweave (4339) comes mostly from Tailoring, so plain
--  Runecloth (14047) takes its place: 173 creatures of level 50 to 54 drop
--  it at 30% on average. Star Ruby (7910) drops at 0.29% on average, so the
--  count is 2, not 5. The quest now asks for:
--
--    1  Runecloth (14047)   5
--    2  Star Ruby (7910)    2
--
--  The quest text names no items. A character with the quest in progress
--  when this lands has its counts in the old slots: abandon and take it
--  again. Re-runnable.
-- ============================================================================

UPDATE quest_template
   SET ReqItemId1 = 14047, ReqItemCount1 = 5,
       ReqItemId2 = 7910,  ReqItemCount2 = 2,
       ReqItemId3 = 0,     ReqItemCount3 = 0,
       ReqItemId4 = 0,     ReqItemCount4 = 0
 WHERE entry = 60034;
