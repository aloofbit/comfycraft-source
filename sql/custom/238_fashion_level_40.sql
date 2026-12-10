-- ============================================================================
--  Fashion Demands Sacrifices (level 40): 5 Mageweave Cloth, 2 Citrine
--  (tw_world)
-- ============================================================================
--  Applied with:
--
--    Get-Content sql\custom\238_fashion_level_40.sql | `
--      DB\bin\mariadb.exe -h 127.0.0.1 -P 3307 -u root tw_world
--
--  then, in the mangosd console, no restart:
--
--    reload quest_template
--
--  Upstream 60033 asks for 5 Cured Heavy Hide, 5 Mageweave Cloth, 1 Murloc
--  Scale Bracers and 1 Golden Scale Cuirass. The hide (4236) and the
--  bracers (5783) come only from Leatherworking and the cuirass (3845) only
--  from Blacksmithing, so all three are removed. Citrine (3864) is the gem
--  of this bracket: 1,001 creatures drop it, average level 40, average
--  chance 0.17%, and veins and chests. The quest now asks for:
--
--    1  Mageweave Cloth (4338)   5
--    2  Citrine (3864)           2
--
--  The quest text names no items. A character with the quest in progress
--  when this lands has its counts in the old slots: abandon and take it
--  again. Re-runnable.
-- ============================================================================

UPDATE quest_template
   SET ReqItemId1 = 4338, ReqItemCount1 = 5,
       ReqItemId2 = 3864, ReqItemCount2 = 2,
       ReqItemId3 = 0,    ReqItemCount3 = 0,
       ReqItemId4 = 0,    ReqItemCount4 = 0
 WHERE entry = 60033;
