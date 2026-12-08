// Stops a release that calls an old global API name the client does not have by itself.
//
// Blizzard's fallbacks for the old names are off by default (CVar loadDeprecationFallbacks), and the
// item functions live under C_Item only: such a global exists only when something else on the
// player's machine adds it, so it works while developing and breaks for a player with Waystone
// alone (3.0.1: Plan, Combat, Gear, Professions and Session showed "attempt to call a nil value").
//
// A listed name may stand on a line only if that line also names the C_ function to use first, goes
// through WA., or is marked "-- fallback" (the C_ function was tried just above). A file may also
// take the Core.lua wrapper once: local GetItemInfo = WA.GetItemInfo.
//
//   node scripts/check-addon-api.mjs [addon folder]
import { readFileSync, readdirSync } from "node:fs";
import { join } from "node:path";
import { pathToFileURL } from "node:url";

// The functions Blizzard's *Deprecated*.lua files define (Gethe/wow-ui-source, branch forever)
const DEPRECATED = [
  "ActionHasRange", "BNGetFriendInviteInfo", "BNInviteFriend", "BNSendGameData", "BNSendVerifiedBattleTagInvite",
  "BNSendWhisper", "BNSetBlocked", "BNSetCustomMessage", "CancelEmote", "CancelItemTempEnchantment", "CastingInfo",
  "ChangeActionBarPage", "ChannelInfo", "CombatLogAddFilter", "CombatLogClearEntries", "CombatLogGetCurrentEntry",
  "CombatLogGetCurrentEventInfo", "CombatLogGetNumEntries", "CombatLogGetRetentionTime", "CombatLogResetFilter",
  "CombatLogSetRetentionTime", "CombatLogShowCurrentEntry", "CombatLog_Color_ColorArrayByEventType",
  "CombatLog_Color_ColorArrayBySchool", "CombatLog_Color_ColorArrayByUnitType",
  "CombatLog_Color_ColorStringByEventType", "CombatLog_Color_ColorStringBySchool",
  "CombatLog_Color_ColorStringByUnitType", "CombatLog_Color_FloatToText", "CombatLog_Object_IsA",
  "CombatTextSetActiveUnit", "ConfirmReadyCheck", "DeathRecap_GetEvents", "DeathRecap_HasEvents", "DemoteAssistant",
  "DoEmote", "DoReadyCheck", "FindBaseSpellByID", "FindFlyoutSlotBySpellID", "FindSpellOverrideByID",
  "GetActionAutocast", "GetActionBarPage", "GetActionCharges", "GetActionCooldown", "GetActionCount",
  "GetActionLossOfControlCooldown", "GetActionText", "GetActionTexture", "GetActiveSpecGroup", "GetActiveTalentGroup",
  "GetAutoCompletePresenceID", "GetAutoCompleteRealms", "GetAutoCompleteResults", "GetBattlefieldScore",
  "GetBattlefieldStatData", "GetBonusBarIndex", "GetBonusBarOffset", "GetCurrentCombatTextEventInfo",
  "GetDeathRecapLink", "GetExtraBarIndex", "GetGuildInfoText", "GetGuildRosterMOTD", "GetInspectSpecialization",
  "GetInventorySlotInfo", "GetMaxSpellStartRecoveryOffset", "GetMerchantCurrencies", "GetMultiCastBarIndex",
  "GetNumSpecializationsForClassID", "GetOverrideBarIndex", "GetOverrideBarSkin", "GetPrimaryTalentTree",
  "GetSchoolString", "GetSpecialization", "GetSpecializationInfo", "GetSpecializationMasterySpells",
  "GetSpellQueueWindow", "GetTalentInfo", "GetTalentTabInfo", "GetTalentTreeMasterySpells",
  "GetTempShapeshiftBarIndex", "GetVehicleBarIndex", "GetWeaponEnchantInfo", "GuildDemote", "GuildDisband",
  "GuildInvite", "GuildLeave", "GuildPromote", "GuildSetLeader", "GuildSetMOTD", "GuildUninvite", "HasAction",
  "HasBonusActionBar", "HasExtraActionBar", "HasOverrideActionBar", "HasTempShapeshiftActionBar",
  "HasVehicleActionBar", "IsActionInRange", "IsAttackAction", "IsAutoRepeatAction", "IsConsumableAction",
  "IsCurrentAction", "IsEncounterInProgress", "IsEncounterLimitingResurrections", "IsEncounterSuppressingRelease",
  "IsEquippedAction", "IsGUIDInGroup", "IsItemAction", "IsPlayerSpell", "IsPossessBarVisible", "IsRecognizedName",
  "IsSpellKnown", "IsSpellKnownOrOverridesKnown", "IsStackableAction", "IsUsableAction",
  "OptionsListButtonToggle_OnClick", "OptionsListButton_OnClick", "OptionsListButton_OnEnter",
  "OptionsListButton_OnLeave", "OptionsListButton_OnLoad", "PromoteToAssistant", "PromoteToLeader",
  "RaidNotice_AddMessage", "RaidNotice_Clear", "RaidNotice_FadeInit", "RaidNotice_UpdateSlot", "SendChatMessage",
  "SetActionUIButton", "SetActiveTalentGroup", "SetEveryoneIsAssistant", "SetGuildInfoText",
  "ShowBossFrameWhenUninteractable", "SpellGetVisibilityInfo", "SpellIsPriorityAura", "SpellIsSelfBuff",
  "TargetSpellReplacesBonusTree", "UninviteUnit", "UnitAura", "UnitBuff", "UnitDebuff", "UnitIsSpellTarget",
];
// Names that are not there at all or have a C_ home the addon must use first
const MOVED = [
  "GetItemInfo", "GetItemInfoInstant", "GetItemStats", "GetItemCount", "GetItemIcon", "GetItemQualityColor",
  "GetItemSpell", "GetItemCooldown", "IsEquippableItem", "IsUsableItem", "GetDetailedItemLevelInfo",
  "GetSpellInfo", "GetSpellTexture", "GetSpellCooldown", "GetSpellCharges", "GetSpellDescription", "GetSpellLink",
  "GetSpellSubtext", "GetSpellPowerCost", "IsUsableSpell", "IsCurrentSpell", "GetSpellBookItemName",
  "GetSpellBookItemInfo", "GetContainerNumSlots", "GetContainerNumFreeSlots", "GetContainerItemInfo",
  "GetContainerItemLink", "GetCoinTextureString", "GetAddOnMetadata", "IsAddOnLoaded", "LoadAddOn",
  "UnitAura", "UnitBuff", "UnitDebuff", "GetMouseFocus", "GetPetHappiness", "GetPetLoyalty", "GetPetTrainingPoints",
];
const NAMES = new Set([...DEPRECATED, ...MOVED]);
// generated data and translations: no code
const DATA = /^(Recipes|GameData|PetData|Fights|Market|Enchants|TalentData|LearnData|LevelGuides|Boosts|NpcNames|Writs|Locale_hu)\.lua$/;

export function checkAddonApi(dir) {
  const bad = [];
  for (const file of readdirSync(dir).filter((f) => f.endsWith(".lua") && !DATA.test(f))) {
    const wrapped = new Set();
    readFileSync(join(dir, file), "utf8").split(/\r?\n/).forEach((line, i) => {
      const code = line.replace(/"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'/g, '""').replace(/--.*$/, "");
      const take = code.match(/^local ([\w, ]+) = (WA\.[\w., WA]+)$/);
      if (take) {
        for (const n of take[1].split(",")) wrapped.add(n.trim());
        return;
      }
      if (/\bC_\w+|\bWA\./.test(code) || /--\s*fallback/.test(line)) return;
      // not after . or : (a method), and not a table key or the addon's own definition
      for (const m of code.matchAll(/(?<![.:\w])([A-Za-z_]\w*)\b(?!\s*=[^=])/g)) {
        const name = m[1];
        if (!NAMES.has(name) || wrapped.has(name)) continue;
        if (new RegExp(`function\\s+${name}\\b`).test(code)) { wrapped.add(name); continue; }
        bad.push(`${file}:${i + 1}: ${name}: ${line.trim()}`);
        break;
      }
    });
  }
  return bad;
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  const bad = checkAddonApi(process.argv[2] ?? join(import.meta.dirname, "..", "addon", "WowAssistant"));
  console.log(bad.length ? bad.join("\n") : "addon API check: ok");
  process.exitCode = bad.length ? 1 : 0;
}
