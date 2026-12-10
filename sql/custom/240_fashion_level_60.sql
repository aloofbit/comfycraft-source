-- ============================================================================
--  Fashion Demands Sacrifices (level 60): 10 Runecloth and 3 gold
--  (tw_world)
-- ============================================================================
--  Applied with:
--
--    Get-Content sql\custom\240_fashion_level_60.sql | `
--      DB\bin\mariadb.exe -h 127.0.0.1 -P 3307 -u root tw_world
--
--  then, in the mangosd console, no restart:
--
--    reload quest_template
--
--  Upstream 60035 asks for 5 Bolt of Runecloth, 1 Golden Pearl, 5 Long Soft
--  Tail and 5 Delicate Feather, and no gold. Bolt of Runecloth (14048) comes
--  mostly from Tailoring (14 creatures drop it). Plain Runecloth (14047)
--  drops from 393 creatures of level 58 and up at 32% on average. The quest
--  now asks for:
--
--    1  Runecloth (14047)   10
--    and 3 gold (RewOrReqMoney = -30000: a negative value is a cost)
--
--  The quest text names no items. A character with the quest in progress
--  when this lands has its counts in the old slots: abandon and take it
--  again. Re-runnable.
-- ============================================================================

UPDATE quest_template
   SET ReqItemId1 = 14047, ReqItemCount1 = 10,
       ReqItemId2 = 0,     ReqItemCount2 = 0,
       ReqItemId3 = 0,     ReqItemCount3 = 0,
       ReqItemId4 = 0,     ReqItemCount4 = 0,
       RewOrReqMoney = -30000
 WHERE entry = 60035;
