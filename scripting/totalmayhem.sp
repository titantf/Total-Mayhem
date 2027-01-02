#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdkhooks>
#include <tf2_stocks>
#include <tf2attributes>		// Before the boosts: this plugin is nothing without it
#include <mayhem_boosts>
#tryinclude <titan_build>

#if !defined TITAN_BUILD_VERSION
	#define TITAN_BUILD_VERSION "2.0"
#endif

public Plugin myinfo =
{
	name = "Total Mayhem",
	author = "myst",
	description = "Every weapon and class at twice its speed, ammo and health, with the same damage.",
	version = TITAN_BUILD_VERSION,
	url = "https://titan.tf"
};

ConVar g_hFactor, g_hHealth, g_hSpeedBoost, g_hMoveSpeed, g_hAmmoRegen, g_hSeeHealth;
ConVar g_hValues[BOOSTS];		// What the factor goes for. Each one can say something else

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
	Boosts_SetLibrary(true);

	CreateConVar("sm_totalmayhem_version", TITAN_BUILD_VERSION, "Version of Total Mayhem", FCVAR_NOTIFY | FCVAR_DONTRECORD);
	g_hFactor = CreateConVar("sm_totalmayhem_factor", "2.0", "How many times better everything below is. 1: as in the game.", _, true, 0.1, true, 10.0);

	// -1: the factor. 0 or 1: as in the game. Anything else: that many times.
	g_hValues[Boost_FireRate] = CreateConVar("sm_totalmayhem_fire_rate", "-1", "Fire rate of weapons, swings and airblasts. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Boost_Reload] = CreateConVar("sm_totalmayhem_reload", "-1", "Reload speed. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Boost_Clip] = CreateConVar("sm_totalmayhem_clip", "-1", "Shots in a full clip. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Boost_Ammo] = CreateConVar("sm_totalmayhem_ammo", "-1", "Ammo, jars, balls and food a player carries. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Boost_Metal] = CreateConVar("sm_totalmayhem_metal", "-1", "Metal an Engineer carries. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Boost_Stickies] = CreateConVar("sm_totalmayhem_stickies", "-1", "Stickybombs on the ground at once. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Boost_StickySpeed] = CreateConVar("sm_totalmayhem_sticky_speed", "-1", "How fast stickybombs arm and their launcher charges. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Boost_ProjectileSpeed] = CreateConVar("sm_totalmayhem_projectile_speed", "-1", "Speed of rockets, flares, syringes and bolts. Not for Demoman and Sniper. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Boost_Uber] = CreateConVar("sm_totalmayhem_uber", "-1", "How fast an UberCharge builds. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Boost_Heal] = CreateConVar("sm_totalmayhem_heal", "-1", "How fast a Medi Gun heals. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Boost_SniperCharge] = CreateConVar("sm_totalmayhem_sniper_charge", "-1", "How fast a sniper rifle charges. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Boost_Recharge] = CreateConVar("sm_totalmayhem_recharge", "-1", "How fast thrown items, food, drinks, shields and banners are ready again. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Boost_Cloak] = CreateConVar("sm_totalmayhem_cloak", "-1", "How fast a Spy's cloak comes back. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Boost_SpinUp] = CreateConVar("sm_totalmayhem_spinup", "-1", "How fast a minigun spins up. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Boost_SentryFireRate] = CreateConVar("sm_totalmayhem_sentry_fire_rate", "-1", "Fire rate of sentry guns. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Boost_Build] = CreateConVar("sm_totalmayhem_build", "-1", "How fast buildings are built. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);
	g_hValues[Boost_BuildingHealth] = CreateConVar("sm_totalmayhem_building_health", "-1", "Health of buildings. -1: the factor, 1: as in the game.", _, true, -1.0, true, 10.0);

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
	for (int i = 0; i < BOOSTS; i++)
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
	Boosts_RemoveAll();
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
	ReadSettings();
	int players = Boosts_Refresh();

	char list[512], name[64];
	for (int i = 0; i < BOOSTS; i++)
	{
		g_hValues[i].GetName(name, sizeof(name));
		Format(list, sizeof(list), "%s, %s %.2f", list, name[15], g_Boosts.times[i]);
	}
	LogMessage("Total Mayhem %s is on for %d players: factor %.2f%s", TITAN_BUILD_VERSION, players, g_hFactor.FloatValue, list);
	LogMessage("Total Mayhem: Heavy has %.0f health, speed boost %s, %d units per second on top, ammo regen %.2f",
		g_Boosts.health[TFClass_Heavy], g_hSpeedBoost.BoolValue ? "on" : "off", g_hMoveSpeed.IntValue, g_hAmmoRegen.FloatValue);
}

void ReadSettings()
{
	g_Boosts.on = true;
	for (int i = 0; i < BOOSTS; i++)
	{
		g_Boosts.times[i] = ReadMultiplier(g_hValues[i].FloatValue);
	}
	g_Boosts.moveSpeed = g_hMoveSpeed.FloatValue;
	g_Boosts.speedBoost = g_hSpeedBoost.BoolValue;
	g_Boosts.ammoRegen = g_hAmmoRegen.FloatValue;
	g_Boosts.seeHealth = g_hSeeHealth.BoolValue;

	char text[96];
	float numbers[10];
	g_hHealth.GetString(text, sizeof(text));
	TrimString(text);
	bool each = Boosts_ReadClasses(text, numbers) == 9;
	for (int kind = 1; kind < sizeof(numbers); kind++)
	{
		float normal = Boosts_NormalHealth(view_as<TFClassType>(kind));
		g_Boosts.health[kind] = each ? (numbers[kind] >= 1.0 ? numbers[kind] : normal) : normal * ReadMultiplier(StringToFloat(text));
	}
}

/** How many times better a value is: its own setting, or else the factor. */
float ReadMultiplier(float setting)
{
	if (setting < 0.0)
	{
		return g_hFactor.FloatValue;
	}
	return setting == 0.0 ? 1.0 : setting;
}

public void Event_PlayerSpawn(Event event, const char[] name, bool dontBroadcast)
{
	int client = GetClientOfUserId(event.GetInt("userid"));
	if (client)
	{
		Boosts_Apply(client);
	}
}

public void Hook_WeaponEquipPost(int client, int weapon)
{
	Boosts_Equipped(client, weapon);
}

public Action Timer_SpeedBoost(Handle timer)
{
	Boosts_KeepSpeed();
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
