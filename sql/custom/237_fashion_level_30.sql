-- ============================================================================
--  Fashion Demands Sacrifices (level 30): 3 Silk Cloth, 2 Torn Bear Pelt
--  (tw_world)
-- ============================================================================
--  Applied with:
--
--    Get-Content sql\custom\237_fashion_level_30.sql | `
--      DB\bin\mariadb.exe -h 127.0.0.1 -P 3307 -u root tw_world
--
--  then, in the mangosd console, no restart:
--
--    reload quest_template
--
--  Upstream 60032 asks for 5 Silk Cloth, 5 Heavy Leather, 1 Stylish Green
--  Shirt and 5 Torn Bear Pelt. Heavy Leather (4234) comes mostly from
--  Skinning and the shirt (6385) only from Tailoring, so both are removed.
--  The quest now asks for:
--
--    1  Silk Cloth (4306)        3
--    2  Torn Bear Pelt (11407)   2
--
--  The quest text names no items. A character with the quest in progress
--  when this lands has its counts in the old slots: abandon and take it
--  again. Re-runnable.
-- ============================================================================

UPDATE quest_template
   SET ReqItemId1 = 4306,  ReqItemCount1 = 3,
       ReqItemId2 = 11407, ReqItemCount2 = 2,
       ReqItemId3 = 0,     ReqItemCount3 = 0,
       ReqItemId4 = 0,     ReqItemCount4 = 0
 WHERE entry = 60032;
