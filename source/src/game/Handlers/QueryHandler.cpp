/*
 * Copyright (C) 2005-2011 MaNGOS <http://getmangos.com/>
 * Copyright (C) 2009-2011 MaNGOSZero <https://github.com/mangos/zero>
 * Copyright (C) 2011-2016 Nostalrius <https://nostalrius.org>
 * Copyright (C) 2016-2017 Elysium Project <https://github.com/elysium-project>
 *
 * This program is free software; you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation; either version 2 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program; if not, write to the Free Software
 * Foundation, Inc., 59 Temple Place, Suite 330, Boston, MA  02111-1307  USA
 */

#include "Common.h"
#include "Language.h"
#include "Database/DatabaseEnv.h"
#include "Database/DatabaseImpl.h"
#include "WorldPacket.h"
#include "WorldSession.h"
#include "Opcodes.h"
#include "Log.h"
#include "World.h"
#include "ObjectMgr.h"
#include "Housing/HouseMgr.h"
#include "ObjectGuid.h"
#include "Player.h"
#include "UpdateMask.h"
#include "NPCHandler.h"
#include "Pet.h"
#include "MapManager.h"
#include "ClientLanguage.h"

void WorldSession::SendNameQueryOpcode(Player *p)
{
    if (!p)
        return;

    // guess size
    WorldPacket data(SMSG_NAME_QUERY_RESPONSE, (8 + 25 + 1 + 4 + 4 + 4));   // guess size
    data << ObjectGuid(p->GetObjectGuid());
    data << p->GetName();                                   // CString(48): played name
    data << uint8(0);                                       // CString(256): realm name for cross realm BG usage

    data << uint32(p->GetRace());
    data << uint32(p->GetGender());
    data << uint32(p->GetClass());

    SendPacket(&data);
}

void WorldSession::SendNameQueryOpcodeFromDB(ObjectGuid guid)
{
    // Avec la mise en cache...
    if (PlayerCacheData* pData = sObjectMgr.GetPlayerDataByGUID(guid.GetCounter()))
    {
        std::string name = pData->sName;

        WorldPacket data(SMSG_NAME_QUERY_RESPONSE, (8 + (name.size() + 1) + 1 + 4 + 4 + 4));
        data << ObjectGuid(HIGHGUID_PLAYER, pData->uiGuid);
        data << name;
        data << uint8(0);
        data << uint32(pData->uiRace);
        data << uint32(pData->uiGender);
        data << uint32(pData->uiClass);

        SendPacket(&data);
    }

    // Ancienne methode :
    /*
    CharacterDatabase.AsyncPQuery(&WorldSession::SendNameQueryOpcodeFromDBCallBack, GetAccountId(),
    //          0     1     2     3       4
        "SELECT guid, name, race, gender, class "
        "FROM characters WHERE guid = '%u'",
        guid.GetCounter());
    */
}

void WorldSession::SendNameQueryOpcodeFromDBCallBack(QueryResult *result, uint32 accountId)
{
    if (!result)
        return;

    WorldSession * session = sWorld.FindSession(accountId);
    if (!session)
    {
        delete result;
        return;
    }

    Field *fields = result->Fetch();
    uint32 lowguid      = fields[0].GetUInt32();
    std::string name = fields[1].GetCppString();
    uint8 pRace = 0, pGender = 0, pClass = 0;
    if (!name.empty())
    {
        pRace        = fields[2].GetUInt8();
        pGender      = fields[3].GetUInt8();
        pClass       = fields[4].GetUInt8();
    }

    // guess size
    WorldPacket data(SMSG_NAME_QUERY_RESPONSE, (8 + (name.size() + 1) + 1 + 4 + 4 + 4));
    data << ObjectGuid(HIGHGUID_PLAYER, lowguid);
    data << name;
    data << uint8(0);                                       // realm name for cross realm BG usage
    data << uint32(pRace);                                  // race
    data << uint32(pGender);                                // gender
    data << uint32(pClass);                                 // class

    session->SendPacket(&data);
    delete result;
}

// ChatHandler.cpp: the name of a Discord user who spoke in World, by their guid.
extern bool WorldDiscord_Name(uint32 lowGuid, std::string& name);

void WorldSession::HandleNameQueryOpcode(WorldPacket & recv_data)
{
    ObjectGuid guid;

    recv_data >> guid;

    Player *pChar = sObjectMgr.GetPlayer(guid);

    std::string discordName;
    if (pChar)
        SendNameQueryOpcode(pChar);
    else if (guid.IsPlayer() && WorldDiscord_Name(guid.GetCounter(), discordName))
    {
        // A line from Discord in World (`worldsay`). Priest, because a priest's class colour is white.
        WorldPacket data(SMSG_NAME_QUERY_RESPONSE, (8 + (discordName.size() + 1) + 1 + 4 + 4 + 4));
        data << guid;
        data << discordName;
        data << uint8(0);
        data << uint32(RACE_HUMAN);
        data << uint32(GENDER_MALE);
        data << uint32(CLASS_PRIEST);
        SendPacket(&data);
    }
    else
        SendNameQueryOpcodeFromDB(guid);
}

void WorldSession::HandleQueryTimeOpcode(WorldPacket & /*recv_data*/)
{
    SendQueryTimeResponse();
}

/// Only _static_ data send in this packet !!!
void WorldSession::HandleCreatureQueryOpcode(WorldPacket& recv_data)
{
    uint32 entry;
    ObjectGuid guid;

    recv_data >> entry;
    recv_data >> guid;

    CreatureInfo const* ci = sObjectMgr.GetCreatureTemplate(entry);
    if (ci)
    {
        std::string const* name = &ci->name;
        std::string const* subName = &ci->subname;

        int loc_idx = GetSessionDbLocaleIndex();
        if (loc_idx >= 0)
        {
            CreatureLocale const* cl = sObjectMgr.GetCreatureLocale(entry);
            if (cl)
            {
                if (cl->Name.size() > size_t(loc_idx) && !cl->Name[loc_idx].empty())
                    name = &cl->Name[loc_idx];
                if (cl->SubName.size() > size_t(loc_idx) && !cl->SubName[loc_idx].empty())
                    subName = &cl->SubName[loc_idx];
            }
        }

        constexpr size_t fixedSize =
            sizeof(uint32) + // entry
            sizeof(char) + // name
            sizeof(char) + // name2
            sizeof(char) + // name3
            sizeof(char) + // name4
            sizeof(char) + // subName
            sizeof(uint32) + // type_flags
            sizeof(uint32) + // type
            sizeof(uint32) + // pet_family
            sizeof(uint32) + // rank
            sizeof(uint32) + // unknown
            sizeof(uint32) + // pet_spell_list_id
            sizeof(uint32) + // display_id
            sizeof(uint8) + // civilian
            sizeof(uint8); // racial_leader

        // guess size
        WorldPacket data(SMSG_CREATURE_QUERY_RESPONSE, fixedSize + (*name).size() + (*subName).size());
        data << uint32(entry);                              // creature entry
        data.append(*name);
        data << uint8(0) << uint8(0) << uint8(0);           // name2, name3, name4, always empty
        data.append(*subName);
        data << uint32(ci->type_flags);                     // flags
        data << uint32(ci->type);

        data << uint32(ci->beast_family);                   // CreatureFamily.dbc
        data << uint32(ci->rank);                           // Creature Rank (elite, boss, etc)
        data << uint32(0);                                  // unknown        wdbFeild11
        data << uint32(ci->pet_spell_list_id);              // Id from CreatureSpellData.dbc    wdbField12
        data << uint32(ci->display_id[0]);                  // wdbFeild13
        data << uint8(ci->civilian);                        // wdbFeild14
        data << uint8(ci->racial_leader);
        SendPacket(&data);
    }
    else
    {
        DEBUG_LOG("WORLD: CMSG_CREATURE_QUERY - Guid: %s Entry: %u NO CREATURE INFO!",
            guid.GetString().c_str(), entry);
        WorldPacket data(SMSG_CREATURE_QUERY_RESPONSE, 4);
        data << uint32(entry | 0x80000000);
        SendPacket(&data);
    }
}

/// Only _static_ data send in this packet !!!
void WorldSession::HandleGameObjectQueryOpcode(WorldPacket & recv_data)
{
    uint32 entryID;
    recv_data >> entryID;
    ObjectGuid guid;
    recv_data >> guid;

    GameObjectInfo const* info = sObjectMgr.GetGameObjectInfo(entryID);
    if (info)
    {
        // THE NAME THE CLIENT PUTS UNDER THE CURSOR, and in the title bar of a
        // gossip window. 9,577 of the 21,200 gameobject_template rows hold
        // their model PATH in the name column with backslashes turned into
        // spaces -- "World GENERIC DWARF PASSIVE DOODADS Beds DwarvenBed01.mdx"
        // where "Dwarven Bed 01" was meant -- so hovering half the catalogue
        // reads as garbage. HouseMgr::ObjectDisplayName cuts the leaf out and
        // spaces it; housing's menus and the addon's cards have used it all
        // along, and this is the same answer given to the client.
        //
        // UNCONDITIONAL, AND SCOPING IT TO HOUSING WOULD BE WORSE. The query
        // carries a guid as well as an entry, so answering differently for
        // furniture is possible -- but the client caches this by ENTRY, in
        // gameobjectcache.wdb. Scoped, entry 2413 would be "Wooden Chair" or a
        // model path depending on which one you happened to meet first, and
        // that answer would then persist on disk. One name per entry is the
        // only coherent choice.
        //
        // It is also a no-op on anything authored: ObjectDisplayName tests for
        // a path first and returns the raw name untouched when it is not one,
        // which is the other half of the table.
        //
        // AN EMPTY NAME GOES OUT EMPTY. ObjectDisplayName answers "Something"
        // for one, which suits a chat line, but /admin/objects writes an empty
        // name on purpose: it is how a clickable object's tooltip is hidden
        // (website/lib/gameobjects.js, TYPE_SIGN).
        std::string const display = info->name.empty() ? std::string() : HouseMgr::ObjectDisplayName(entryID);
        char const* name = display.c_str();

        // A real localisation still wins. These paths only ever appear in the
        // default name, so a locale row means somebody wrote a name on purpose.
        int loc_idx = GetSessionDbLocaleIndex();
        if (loc_idx >= 0)
        {
            GameObjectLocale const* gl = sObjectMgr.GetGameObjectLocale(entryID);
            if (gl)
            {
                if (gl->Name.size() > size_t(loc_idx) && !gl->Name[loc_idx].empty())
                    name = gl->Name[loc_idx].c_str();
            }
        }

        constexpr size_t fixedSize =
            sizeof(uint32) + // entryID
            sizeof(uint32) + // type
            sizeof(uint32) + // displayId
            sizeof(char) + // name
            sizeof(char) + // name2
            sizeof(char) + // name3
            sizeof(char) + // name4
            sizeof(char) + // name5
            sizeof(uint32) * 24; // data


        size_t const nameLen = strlen(name);

        WorldPacket data(SMSG_GAMEOBJECT_QUERY_RESPONSE, fixedSize + nameLen);
        data << uint32(entryID);
        data << uint32(info->type);
        data << uint32(info->displayId);
        data.append(name, nameLen + 1);
        data << uint8(0) << uint8(0) << uint8(0);   // name2, name3, name4
        data << uint8(0);                           // one more name, client handles it a bit differently
        data.append(info->raw.data, 24);            // these are read as int32 
        //data << float(info->size);                // [-ZERO] go size: not in Zero
        SendPacket(&data);
    }
    else
    {
        DEBUG_LOG("WORLD: CMSG_GAMEOBJECT_QUERY - Guid: %s Entry: %u Missing gameobject info!",
                  guid.GetString().c_str(), entryID);
        WorldPacket data(SMSG_GAMEOBJECT_QUERY_RESPONSE, 4);
        data << uint32(entryID | 0x80000000);
        SendPacket(&data);
    }
}

void WorldSession::HandleCorpseQueryOpcode(WorldPacket & /*recv_data*/)
{
    DETAIL_LOG("WORLD: Received MSG_CORPSE_QUERY");

    Corpse *corpse = GetPlayer()->GetCorpse();


    // no corpse, or in arena, send not found
    if (!corpse || (GetPlayer() && GetPlayer()->InArena()))
    {
        WorldPacket data(MSG_CORPSE_QUERY, 1);
        data << uint8(0);                                   // corpse not found
        SendPacket(&data);
        return;
    }

    uint32 corpsemapid = corpse->GetMapId();
    float x = corpse->GetPositionX();
    float y = corpse->GetPositionY();
    float z = corpse->GetPositionZ();
    int32 mapid = corpsemapid;

    // if corpse at different map
    if (corpsemapid != _player->GetMapId())
    {
        // search entrance map for proper show entrance
        if (MapEntry const* temp = sMapStorage.LookupEntry<MapEntry>(mapid))
        {
            if (temp->IsDungeon() && temp->ghostEntranceMap >= 0)
            {
                // if corpse map have entrance
                if (TerrainInfo const* entranceMap = sTerrainMgr.LoadTerrain(temp->ghostEntranceMap))
                {
                    mapid = temp->ghostEntranceMap;
                    x = temp->ghostEntranceX;
                    y = temp->ghostEntranceY;
                    z = entranceMap->GetHeightStatic(x, y, MAX_HEIGHT);
                }
            }
        }
    }

    WorldPacket data(MSG_CORPSE_QUERY, 1 + (5 * 4));
    data << uint8(1);                                       // corpse found
    data << int32(mapid);
    data << float(x);
    data << float(y);
    data << float(z);
    data << uint32(corpsemapid);
    SendPacket(&data);
}

void WorldSession::HandleNpcTextQueryOpcode(WorldPacket & recv_data)
{
    uint32 textID;
    ObjectGuid guid;

    recv_data >> textID;
    recv_data >> guid;

    NpcText const* pGossip = sObjectMgr.GetNpcText(textID);

    WorldPacket data(SMSG_NPC_TEXT_UPDATE, 512);            // guess size
    data << textID;

    if (!pGossip)
    {
        for (uint32 i = 0; i < 8; ++i)
        {
            data << float(0);
            data << "Greetings $N";
            data << "Greetings $N";
            data << uint32(0);
            data << uint32(0);
            data << uint32(0);
            data << uint32(0);
            data << uint32(0);
            data << uint32(0);
            data << uint32(0);
        }
    }
    else
    {
        int loc_idx = GetSessionDbLocaleIndex();
        for (int i = 0; i < 8; ++i)
        {
            BroadcastText const* bct = sObjectMgr.GetBroadcastTextLocale(pGossip->Options[i].BroadcastTextID);
            if (bct)
            {
                std::string const& maleText = bct->GetText(loc_idx, GENDER_MALE, true);
                std::string const& femaleText = bct->GetText(loc_idx, GENDER_FEMALE, true);

                data << pGossip->Options[i].Probability;

                if (maleText.empty())
                    data << femaleText;
                else
                    data << maleText;

                if (femaleText.empty())
                    data << maleText;
                else
                    data << femaleText;

                data << LanguageForClient(bct->languageId);  // ComfyCraft: Common and Orcish as Universal

                data << bct->emoteDelay1;
                data << bct->emoteId1;
                data << bct->emoteDelay2;
                data << bct->emoteId2;
                data << bct->emoteDelay3;
                data << bct->emoteId3;
            }
            else
            {
                data << float(0);
                data << "Greetings $N";
                data << "Greetings $N";
                data << uint32(0);
                data << uint32(0);
                data << uint32(0);
                data << uint32(0);
                data << uint32(0);
                data << uint32(0);
                data << uint32(0);
            }
        }
    }

    SendPacket(&data);
}

void WorldSession::HandlePageTextQueryOpcode(WorldPacket & recv_data)
{
    uint32 pageID;
    ObjectGuid guid;

    recv_data >> pageID >> guid;

    while (pageID)
    {
        PageText const* pPage = sPageTextStore.LookupEntry<PageText>(pageID);
        // guess size
        WorldPacket data(SMSG_PAGE_TEXT_QUERY_RESPONSE, 50);
        data << pageID;

        if (!pPage)
        {
            data << "Item page missing.";
            data << uint32(0);
            pageID = 0;
        }
        else
        {
            char const* text = pPage->text;

            int loc_idx = GetSessionDbLocaleIndex();
            if (loc_idx >= 0)
            {
                PageTextLocale const* pl = sObjectMgr.GetPageTextLocale(pageID);
                if (pl)
                {
                    if (pl->text.size() > size_t(loc_idx) && !pl->text[loc_idx].empty())
                        text = pl->text[loc_idx].c_str();
                }
            }

            data << text;
            data << uint32(pPage->next_page);
            pageID = pPage->next_page;
        }
        SendPacket(&data);
    }
}

void WorldSession::SendQueryTimeResponse()
{
    WorldPacket data(SMSG_QUERY_TIME_RESPONSE, 4);
    data << uint32(time(nullptr));
    SendPacket(&data);
}
