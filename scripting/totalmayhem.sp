#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdkhooks>
#include <tf2_stocks>
#include <tf2attributes>
#tryinclude <titan_build>

#if !defined TITAN_BUILD_VERSION
	#define TITAN_BUILD_VERSION "2.0"
#endif

#define STICKY_ARM_TIME 0.8		// Seconds, of a launcher without an arm time of its own

public Plugin myinfo =
{
	name = "Total Mayhem",
	author = "myst",
	description = "Every weapon and class at twice its speed, ammo and health, with the same damage.",
	version = TITAN_BUILD_VERSION,
	url = "https://titan.tf"
};

#define ATTRIBUTE_CLIP			4		// clip size bonus
#define ATTRIBUTE_AMMO			76		// maxammo primary increased
#define ATTRIBUTE_METAL			80		// maxammo metal increased
#define ATTRIBUTE_MAX_STICKIES	88		// max pipebombs increased
#define ATTRIBUTE_LESS_STICKIES	89		// max pipebombs decreased
#define ATTRIBUTE_ARM_LONGER	120		// sticky arm time penalty
#define ATTRIBUTE_ARM_SHORTER	126		// sticky arm time bonus
#define ATTRIBUTE_HEALTH		26		// max health additive bonus
#define ATTRIBUTE_MOVE_SPEED	107		// move speed bonus
#define ATTRIBUTE_AMMO_REGEN	112		// ammo regen
#define ATTRIBUTE_SEE_HEALTH	269		// mod see enemy health

// What the factor goes for. Each one has a setting of its own that can say something else.
enum
{
	Value_FireRate,
	Value_Reload,
	Value_Clip,
	Value_Ammo,
	Value_Metal,
	Value_Stickies,
	Value_StickySpeed,
	Value_ProjectileSpeed,
	Value_Uber,
	Value_Heal,
	Value_SniperCharge,
	Value_Recharge,
	Value_Cloak,
	Value_SpinUp,
	Value_SentryFireRate,
	Value_Build,
	Value_BuildingHealth,
	VALUES
};

enum struct Stat
{
	int value;
	int attribute;		// Of the game, by its number in items_game.txt
	bool time;			// The game counts seconds here: twice as good is half of it
}

// All of them go on the player, where they multiply what the weapons have themselves. So a weapon keeps its own bonus or
// malus, a new weapon has them at once, and nothing can be applied twice.
static const Stat g_Stats[] =
{
	{ Value_FireRate, 6, true },			// fire rate bonus: also the swing of a melee weapon and the draw of a bow
	{ Value_FireRate, 256, true },			// mult airblast refire time
	{ Value_Reload, 97, true },				// Reload time decreased
	{ Value_Clip, ATTRIBUTE_CLIP, false },	// clip size bonus
	{ Value_Ammo, ATTRIBUTE_AMMO, false },	// maxammo primary increased
	{ Value_Ammo, 78, false },				// maxammo secondary increased
	{ Value_Ammo, 279, false },				// maxammo grenades1 increased: balls, jars, cleavers, food
	{ Value_Metal, ATTRIBUTE_METAL, false },	// maxammo metal increased
	{ Value_StickySpeed, 670, true },		// stickybomb charge rate
	{ Value_ProjectileSpeed, 475, false },	// Projectile speed increased HIDDEN
	{ Value_Uber, 10, false },				// ubercharge rate bonus
	{ Value_Heal, 8, false },				// heal rate bonus
	{ Value_SniperCharge, 41, false },		// sniper charge per sec
	{ Value_Recharge, 278, true },			// effect bar recharge rate increased: drinks, jars, balls, cleavers
	{ Value_Recharge, 874, true },			// mult_item_meter_charge_rate: food, Razorback, Thermal Thruster, Gas Passer
	{ Value_Recharge, 249, false },			// charge recharge rate increased: shields
	{ Value_Recharge, 478, false },			// rage giving scale: banners. The game reads it from the player who is hit
	{ Value_Cloak, 35, false },				// mult cloak meter regen rate
	{ Value_SpinUp, 87, true },				// minigun spinup time decreased
	{ Value_SentryFireRate, 343, true },	// engy sentry fire rate increased
	{ Value_Build, 92, false },				// Construction rate increased: hits of the wrench
	{ Value_Build, 321, true },				// build rate bonus
	{ Value_BuildingHealth, 286, false }	// engy building health bonus
};

static const float g_fClassHealth[] = { 0.0, 125.0, 125.0, 200.0, 175.0, 150.0, 300.0, 175.0, 125.0, 125.0 };
static const float g_fClassSpeed[] = { 0.0, 400.0, 300.0, 240.0, 280.0, 320.0, 230.0, 300.0, 320.0, 300.0 };

ConVar g_hFactor, g_hHealth, g_hSpeedBoost, g_hMoveSpeed, g_hAmmoRegen, g_hSeeHealth;
ConVar g_hValues[VALUES];

bool g_bActive;			// The settings file has run and the plugin is not on its way out
bool g_bChanged;		// A setting changed in this frame

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int length)
{
	if (GetEngineVersion() != Engine_TF2)
	{
		strcopy(error, length, "Total Mayhem is for Team Fortress 2 only");
		return APLRes_Failure;
	}
	return APLRes_Success;
}

public void OnPluginStart()
{
	LoadTranslations("common.phrases");

	CreateConVar("sm_totalmayhem_version", TITAN_BUILD_VERSION, "Version of Total Mayhem", FCVAR_NOTIFY | FCVAR_DONTRECORD);
	g_hFactor = CreateConVar("sm_totalmayhem_factor", "2.0", "How many times better everything below is. 1: as in the game.", _, true, 0.1, true, 10.0);

	// -1: the factor. 0 or 1: as in the game. Anything else: that many times.
	g_hValues[Value_FireRate] = CreateConVar("sm_totalmayhem_fire_rate", "-1", "Fire rate of weapons, swings and airblasts. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Value_Reload] = CreateConVar("sm_totalmayhem_reload", "-1", "Reload speed. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Value_Clip] = CreateConVar("sm_totalmayhem_clip", "-1", "Shots in a full clip. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Value_Ammo] = CreateConVar("sm_totalmayhem_ammo", "-1", "Ammo, jars, balls and food a player carries. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Value_Metal] = CreateConVar("sm_totalmayhem_metal", "-1", "Metal an Engineer carries. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Value_Stickies] = CreateConVar("sm_totalmayhem_stickies", "-1", "Stickybombs on the ground at once. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Value_StickySpeed] = CreateConVar("sm_totalmayhem_sticky_speed", "-1", "How fast stickybombs arm and their launcher charges. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Value_ProjectileSpeed] = CreateConVar("sm_totalmayhem_projectile_speed", "-1", "Speed of rockets, flares, syringes and bolts. Not for Demoman and Sniper. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Value_Uber] = CreateConVar("sm_totalmayhem_uber", "-1", "How fast an UberCharge builds. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Value_Heal] = CreateConVar("sm_totalmayhem_heal", "-1", "How fast a Medi Gun heals. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Value_SniperCharge] = CreateConVar("sm_totalmayhem_sniper_charge", "-1", "How fast a sniper rifle charges. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Value_Recharge] = CreateConVar("sm_totalmayhem_recharge", "-1", "How fast thrown items, food, drinks, shields and banners are ready again. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Value_Cloak] = CreateConVar("sm_totalmayhem_cloak", "-1", "How fast a Spy's cloak comes back. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Value_SpinUp] = CreateConVar("sm_totalmayhem_spinup", "-1", "How fast a minigun spins up. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Value_SentryFireRate] = CreateConVar("sm_totalmayhem_sentry_fire_rate", "-1", "Fire rate of sentry guns. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Value_Build] = CreateConVar("sm_totalmayhem_build", "-1", "How fast buildings are built. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Value_BuildingHealth] = CreateConVar("sm_totalmayhem_building_health", "-1", "Health of buildings. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);

	g_hHealth = CreateConVar("sm_totalmayhem_health", "-1", "Health of the classes. -1: the factor, 1: as in the game. Or nine numbers, the health of Scout, Soldier, Pyro, Demoman, Heavy, Engineer, Medic, Sniper and Spy.");
	g_hSpeedBoost = CreateConVar("sm_totalmayhem_speed_boost", "1", "1: everybody has a speed boost for as long as they live.", _, true, 0.0, true, 1.0);
	g_hMoveSpeed = CreateConVar("sm_totalmayhem_move_speed", "50", "How much faster everybody walks without the speed boost, in units per second. 0: as in the game.", _, true, 0.0, true, 300.0);
	g_hAmmoRegen = CreateConVar("sm_totalmayhem_ammo_regen", "1", "Part of their ammo that players get back every 5 seconds. 0: none, 1: all of it.", _, true, 0.0, true, 1.0);
	g_hSeeHealth = CreateConVar("sm_totalmayhem_see_health", "1", "1: everybody sees the health of enemies.", _, true, 0.0, true, 1.0);
	AutoExecConfig(true, "totalmayhem");

	RegAdminCmd("sm_totalmayhem", Command_Show, ADMFLAG_GENERIC, "sm_totalmayhem [player]: what a player and their weapons have now");

	g_hFactor.AddChangeHook(Setting_Changed);
	g_hHealth.AddChangeHook(Setting_Changed);
	g_hSpeedBoost.AddChangeHook(Setting_Changed);
	g_hMoveSpeed.AddChangeHook(Setting_Changed);
	g_hAmmoRegen.AddChangeHook(Setting_Changed);
	g_hSeeHealth.AddChangeHook(Setting_Changed);
	for (int i = 0; i < VALUES; i++)
	{
		g_hValues[i].AddChangeHook(Setting_Changed);
	}

	HookEvent("player_spawn", Event_PlayerSpawn);
	CreateTimer(0.5, Timer_SpeedBoost, _, TIMER_REPEAT);
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client))
		{
			OnClientPutInServer(client);
		}
	}
}

public void OnConfigsExecuted()
{
	if (!g_bActive)		// Once: it also comes with every new map
	{
		g_bActive = true;
		BoostEverybody();
	}
}

public void OnPluginEnd()
{
	g_bActive = false;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client))
		{
			Restore(client);
		}
	}
	LogMessage("Total Mayhem is off, everybody is as before.");
}

public void OnClientPutInServer(int client)
{
	SDKHook(client, SDKHook_WeaponEquipPost, Hook_WeaponEquipPost);
}

void Setting_Changed(ConVar setting, const char[] before, const char[] now)
{
	if (g_bActive && !g_bChanged)
	{
		g_bChanged = true;
		RequestFrame(Frame_Changed);		// A config file changes many at once
	}
}

void Frame_Changed()
{
	g_bChanged = false;
	if (g_bActive)
	{
		BoostEverybody();
	}
}

void BoostEverybody()
{
	int players;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && IsPlayerAlive(client) && TF2_GetPlayerClass(client) != TFClass_Unknown)
		{
			Restore(client);
			Boost(client);
			players++;
		}
	}

	char list[512], name[64];
	for (int i = 0; i < VALUES; i++)
	{
		g_hValues[i].GetName(name, sizeof(name));
		Format(list, sizeof(list), "%s, %s %.2f", list, name[15], Multiplier(i));
	}
	float heavy = ClassHealth(TFClass_Heavy);
	LogMessage("Total Mayhem %s is on for %d players: factor %.2f%s", TITAN_BUILD_VERSION, players, g_hFactor.FloatValue, list);
	LogMessage("Total Mayhem: Heavy has %.0f health, speed boost %s, %d units per second on top, ammo regen %.2f",
		heavy, g_hSpeedBoost.BoolValue ? "on" : "off", g_hMoveSpeed.IntValue, g_hAmmoRegen.FloatValue);
}

public void Event_PlayerSpawn(Event event, const char[] name, bool dontBroadcast)
{
	int client = GetClientOfUserId(event.GetInt("userid"));

	// The game also sends this event for a player who has no class yet
	if (g_bActive && client && IsPlayerAlive(client) && TF2_GetPlayerClass(client) != TFClass_Unknown)
	{
		Boost(client);
	}
}

void Boost(int client)
{
	TFClassType kind = TF2_GetPlayerClass(client);
	float healthBefore = Given(client, ATTRIBUTE_HEALTH, 0.0);		// From the class of their last life
	for (int i = 0; i < sizeof(g_Stats); i++)
	{
		float multiplier = Multiplier(g_Stats[i].value);
		if (g_Stats[i].value == Value_ProjectileSpeed && (kind == TFClass_DemoMan || kind == TFClass_Sniper))
		{
			multiplier = 1.0;		// Grenades would fly over everybody, and arrows are at the game's limit of 3500 already
		}
		SetAttribute(client, g_Stats[i].attribute, g_Stats[i].time ? 1.0 / multiplier : multiplier, 1.0);
	}
	float healthNow = ClassHealth(kind) - g_fClassHealth[kind];
	SetAttribute(client, ATTRIBUTE_HEALTH, healthNow, 0.0);
	SetAttribute(client, ATTRIBUTE_MOVE_SPEED, 1.0 + g_hMoveSpeed.FloatValue / g_fClassSpeed[kind], 1.0);
	SetAttribute(client, ATTRIBUTE_AMMO_REGEN, g_hAmmoRegen.FloatValue, 0.0);
	SetAttribute(client, ATTRIBUTE_SEE_HEALTH, g_hSeeHealth.FloatValue, 0.0);
	BoostStickies(client, GetPlayerWeaponSlot(client, TFWeaponSlot_Secondary));

	ForgetWeapons(client);
	if (healthBefore > healthNow)
	{
		SetEntityHealth(client, GetClientHealth(client) - RoundFloat(healthBefore - healthNow));
	}
	TF2_RegeneratePlayer(client);		// Fills the health, the clips and the ammo to the new limits
	SpeedBoost(client);
}

void Restore(int client)
{
	float clip = Given(client, ATTRIBUTE_CLIP), ammo = Given(client, ATTRIBUTE_AMMO), metal = Given(client, ATTRIBUTE_METAL);

	for (int i = 0; i < sizeof(g_Stats); i++)
	{
		TF2Attrib_RemoveByDefIndex(client, g_Stats[i].attribute);
	}
	TF2Attrib_RemoveByDefIndex(client, ATTRIBUTE_MAX_STICKIES);
	TF2Attrib_RemoveByDefIndex(client, ATTRIBUTE_ARM_SHORTER);
	TF2Attrib_RemoveByDefIndex(client, ATTRIBUTE_HEALTH);
	TF2Attrib_RemoveByDefIndex(client, ATTRIBUTE_MOVE_SPEED);
	TF2Attrib_RemoveByDefIndex(client, ATTRIBUTE_AMMO_REGEN);
	TF2Attrib_RemoveByDefIndex(client, ATTRIBUTE_SEE_HEALTH);
	ForgetWeapons(client);
	if (!IsPlayerAlive(client) || TF2_GetPlayerClass(client) == TFClass_Unknown)
	{
		return;
	}

	if (TF2_IsPlayerInCondition(client, TFCond_SpeedBuffAlly))
	{
		TF2_RemoveCondition(client, TFCond_SpeedBuffAlly);
	}
	// What is over the old limits goes too
	int most = RoundToFloor(g_fClassHealth[TF2_GetPlayerClass(client)] * 1.5);
	if (GetClientHealth(client) > most)
	{
		SetEntityHealth(client, most);
	}
	for (int slot = TFWeaponSlot_Primary; slot <= TFWeaponSlot_Secondary; slot++)
	{
		int weapon = GetPlayerWeaponSlot(client, slot);
		if (weapon != -1 && clip > 1.0 && GetEntProp(weapon, Prop_Send, "m_iClip1") > 0)
		{
			SetEntProp(weapon, Prop_Send, "m_iClip1", RoundToCeil(GetEntProp(weapon, Prop_Send, "m_iClip1") / clip));
		}
	}
	for (int type = 1; type <= 4; type++)		// Primary, secondary, metal, thrown
	{
		float times = type == 3 ? metal : ammo;
		if (times > 1.0)
		{
			SetEntProp(client, Prop_Send, "m_iAmmo", RoundToCeil(GetEntProp(client, Prop_Send, "m_iAmmo", _, type) / times), _, type);
		}
	}
}

/** What this plugin gave a player, or the normal value without it. */
float Given(int client, int attribute, float normal = 1.0)
{
	Address given = TF2Attrib_GetByDefIndex(client, attribute);
	return given == Address_Null ? normal : TF2Attrib_GetValue(given);
}

/**
 * A weapon remembers every stat it once worked out, such as its clip from before it had an owner, and a change on the
 * player does not reach that memory.
 */
void ForgetWeapons(int client)
{
	for (int i = GetEntPropArraySize(client, Prop_Send, "m_hMyWeapons") - 1; i >= 0; i--)
	{
		int weapon = GetEntPropEnt(client, Prop_Send, "m_hMyWeapons", i);
		if (weapon != -1)
		{
			TF2Attrib_ClearCache(weapon);
		}
	}
}

/** How many times better a value is: its own setting, or else the factor. */
float Multiplier(int value)
{
	return ReadMultiplier(g_hValues[value].FloatValue);
}

float ReadMultiplier(float setting)
{
	if (setting < 0.0)
	{
		return g_hFactor.FloatValue;
	}
	return setting == 0.0 ? 1.0 : setting;
}

float ClassHealth(TFClassType kind)
{
	// The order of the class menu, which everybody knows, is not the one of the game
	static const int places[] = { 0, 0, 7, 1, 3, 6, 4, 2, 8, 5 };
	char text[96], numbers[9][8];
	g_hHealth.GetString(text, sizeof(text));
	TrimString(text);
	if (ExplodeString(text, " ", numbers, sizeof(numbers), sizeof(numbers[])) == sizeof(numbers))
	{
		float health = StringToFloat(numbers[places[kind]]);
		return health >= 1.0 ? health : g_fClassHealth[kind];
	}
	return g_fClassHealth[kind] * ReadMultiplier(StringToFloat(text));
}

void SetAttribute(int entity, int attribute, float value, float normal)
{
	if (value == normal)
	{
		TF2Attrib_RemoveByDefIndex(entity, attribute);
	}
	else
	{
		TF2Attrib_SetByDefIndex(entity, attribute, value);
	}
}

// -------------------------------------------------------------------- Stickybombs: the game adds here, it does not multiply

public void Hook_WeaponEquipPost(int client, int weapon)
{
	if (g_bActive && weapon != -1 && IsPlayerAlive(client))
	{
		TF2Attrib_ClearCache(weapon);
		BoostStickies(client, weapon);
	}
}

void BoostStickies(int client, int launcher)
{
	char classname[64];
	if (launcher == -1 || !GetEntityClassname(launcher, classname, sizeof(classname)) || !StrEqual(classname, "tf_weapon_pipebomblauncher"))
	{
		return;
	}
	float most = 8.0 + OwnAttribute(launcher, ATTRIBUTE_MAX_STICKIES) + OwnAttribute(launcher, ATTRIBUTE_LESS_STICKIES);
	float arm = STICKY_ARM_TIME + OwnAttribute(launcher, ATTRIBUTE_ARM_LONGER) + OwnAttribute(launcher, ATTRIBUTE_ARM_SHORTER);
	SetAttribute(client, ATTRIBUTE_MAX_STICKIES, float(RoundFloat(most * (Multiplier(Value_Stickies) - 1.0))), 0.0);
	SetAttribute(client, ATTRIBUTE_ARM_SHORTER, arm / Multiplier(Value_StickySpeed) - arm, 0.0);
}

/** What a weapon has itself, given to it or from its kind. 0 without it. */
float OwnAttribute(int weapon, int attribute)
{
	Address given = TF2Attrib_GetByDefIndex(weapon, attribute);
	if (given != Address_Null)
	{
		return TF2Attrib_GetValue(given);
	}
	int attributes[16];
	float values[16];
	int count = TF2Attrib_GetStaticAttribs(GetEntProp(weapon, Prop_Send, "m_iItemDefinitionIndex"), attributes, values, sizeof(attributes));
	for (int i = 0; i < count && i < sizeof(attributes); i++)
	{
		if (attributes[i] == attribute)
		{
			return values[i];
		}
	}
	return 0.0;
}

// -------------------------------------------------------------------- Speed boost

void SpeedBoost(int client)
{
	if (g_hSpeedBoost.BoolValue)
	{
		TF2_AddCondition(client, TFCond_SpeedBuffAlly, TFCondDuration_Infinite);
	}
}

/** Other things in the game take the speed boost away, such as the end of a Disciplinary Action's. */
public Action Timer_SpeedBoost(Handle timer)
{
	for (int client = 1; g_bActive && client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && IsPlayerAlive(client) && !TF2_IsPlayerInCondition(client, TFCond_SpeedBuffAlly))
		{
			SpeedBoost(client);
		}
	}
	return Plugin_Continue;
}

// -------------------------------------------------------------------- What somebody has now

public Action Command_Show(int client, int args)
{
	int target = client;
	if (args)
	{
		char name[MAX_NAME_LENGTH];
		GetCmdArgString(name, sizeof(name));
		StripQuotes(name);
		target = FindTarget(client, name, false, false);
		if (target == -1)
		{
			return Plugin_Handled;
		}
	}
	for (int i = 1; !target && i <= MaxClients; i++)		// The console without a name: somebody who plays
	{
		target = IsClientInGame(i) && IsPlayerAlive(i) ? i : 0;
	}
	if (!target || !IsPlayerAlive(target))
	{
		ReplyToCommand(client, "[Total Mayhem] Nobody alive to look at.");
		return Plugin_Handled;
	}

	static const char classes[][] = { "", "Scout", "Sniper", "Soldier", "Demoman", "Medic", "Heavy", "Pyro", "Spy", "Engineer" };
	ReplyToCommand(client, "[Total Mayhem] %N, %s: %d of %d health, speed %.0f, speed boost %s", target, classes[TF2_GetPlayerClass(target)],
		GetClientHealth(target), GetEntProp(GetPlayerResourceEntity(), Prop_Send, "m_iMaxHealth", _, target),
		GetEntPropFloat(target, Prop_Send, "m_flMaxspeed"), TF2_IsPlayerInCondition(target, TFCond_SpeedBuffAlly) ? "on" : "off");
	for (int slot = TFWeaponSlot_Primary; slot <= TFWeaponSlot_Melee; slot++)
	{
		int weapon = GetPlayerWeaponSlot(target, slot);
		if (weapon == -1)
		{
			continue;
		}
		char classname[64], stickies[32];
		GetEntityClassname(weapon, classname, sizeof(classname));
		if (StrEqual(classname, "tf_weapon_pipebomblauncher"))
		{
			FormatEx(stickies, sizeof(stickies), ", %d stickies", TF2Attrib_HookValueInt(8, "add_max_pipebombs", weapon));
		}
		int type = GetEntProp(weapon, Prop_Send, "m_iPrimaryAmmoType");
		ReplyToCommand(client, "  %s (item %d): clip %d, carries %d, clip size x%.2f, time between shots x%.2f, reload time x%.2f%s", classname,
			GetEntProp(weapon, Prop_Send, "m_iItemDefinitionIndex"), GetEntProp(weapon, Prop_Send, "m_iClip1"),
			type > 0 ? GetEntProp(target, Prop_Send, "m_iAmmo", _, type) : 0,
			TF2Attrib_HookValueFloat(1.0, "mult_clipsize", weapon), TF2Attrib_HookValueFloat(1.0, "mult_postfiredelay", weapon), TF2Attrib_HookValueFloat(1.0, "mult_reload_time", weapon), stickies);
	}
	return Plugin_Handled;
}
