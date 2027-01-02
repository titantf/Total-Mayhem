// Checks Total Mayhem on a real server, for tools/live-test.sh. One bot takes every class and the game itself is asked what
// it has then. Then the bots play on their own.
// Only the test loads this plugin. It is not part of a release.

#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <sdkhooks>
#include <tf2>
#include <tf2_stocks>
#include <tf2attributes>
#include "testkit.sp"

public Plugin myinfo = { name = "Total Mayhem test", author = "titan.tf", description = "Checks what players and weapons have", version = "1.0", url = "" };

static const char g_sClasses[][] = { "", "Scout", "Sniper", "Soldier", "Demoman", "Medic", "Heavy", "Pyro", "Spy", "Engineer" };
static const int g_iHealth[] = { 0, 125, 125, 200, 175, 150, 300, 175, 125, 125 };
// Clip and carried ammo of the stock weapons of the first two slots. -1: it has none
static const int g_iStock[][] = { { 0, 0, 0, 0 }, { 6, 32, 12, 36 }, { -1, 25, 25, 75 }, { 4, 20, 6, 32 }, { 4, 16, 8, 24 }, { 40, 150, -1, -1 },
	{ -1, 200, 6, 32 }, { -1, 200, 6, 32 }, { 6, 24, -1, -1 }, { 6, 32, 12, 200 } };

static bool g_bTested, g_bLive;
static int g_iWait, g_iStep, g_iBot, g_iButtons, g_iKills, g_iWithout;
static float g_fPlace[3], g_fBuilt, g_fStockBuild;

public void OnPluginStart()
{
	HookEvent("player_death", Event_Death);
	HookEvent("teamplay_round_win", Event_RoundWin);
}

public void OnMapStart()
{
	PrecacheModel(BOX_MODEL);
	g_iKills = g_iWithout = 0;
	g_bLive = g_bTested;
	if (!g_bTested)
	{
		CreateTimer(2.0, Timer_Wait, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
	}
	CreateTimer(20.0, Timer_Count, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_Wait(Handle timer)
{
	if (CountAlive() < 8)
	{
		return Plugin_Continue;
	}
	if (!g_iWait++)
	{
		ServerCommand("mp_waitingforplayers_cancel 1");
	}
	if (g_iWait < 6)
	{
		return Plugin_Continue;
	}
	g_iBot = FindBot(2);
	static const float none[3] = { 99999.0, 99999.0, 99999.0 };
	if (!g_iBot || !FindPlace(g_fPlace, none, 75.0, 120.0))
	{
		Check("start", false, "no bot or no flat place");
		Finish();
		return Plugin_Stop;
	}
	CreateTimer(0.1, Timer_Step, _, TIMER_FLAG_NO_MAPCHANGE);
	return Plugin_Stop;
}

public Action Timer_Step(Handle timer)
{
	float wait = Step(g_iStep++);
	if (wait < 0.0)
	{
		Finish();
	}
	else
	{
		CreateTimer(wait, Timer_Step, _, TIMER_FLAG_NO_MAPCHANGE);
	}
	return Plugin_Stop;
}

static void Finish()
{
	LogMessage("Tests done: %d ok, %d failed", g_iPassed, g_iFailed);
	g_bTested = g_bLive = true;
	LetGo();
	ServerCommand("mp_restartgame_immediate 1");
}

// Bots do nothing by themselves until the checks are done
public Action OnPlayerRunCmd(int client, int &buttons, int &impulse, float vel[3], float angles[3], int &weapon)
{
	if (g_bTested || !IsFakeClient(client))
	{
		return Plugin_Continue;
	}
	buttons = client == g_iBot ? g_iButtons : 0;
	impulse = 0;
	weapon = 0;
	for (int i = 0; i < 3; i++)
	{
		vel[i] = 0.0;
		angles[i] = 0.0;
	}
	if (client == g_iBot)
	{
		TeleportEntity(client, NULL_VECTOR, angles, NULL_VECTOR);
	}
	return Plugin_Changed;
}

static void Become(TFClassType kind)
{
	g_iButtons = 0;
	TF2_SetPlayerClass(g_iBot, kind, true, true);
	TF2_RespawnPlayer(g_iBot);
	HoldStill();
	TeleportEntity(g_iBot, g_fPlace, NULL_VECTOR, NULL_VECTOR);
}

static int Ammo(int weapon)
{
	int type = GetEntProp(weapon, Prop_Send, "m_iPrimaryAmmoType");
	return type > 0 ? GetEntProp(g_iBot, Prop_Send, "m_iAmmo", _, type) : -1;
}

static int MaxHealth()
{
	return GetEntProp(GetPlayerResourceEntity(), Prop_Send, "m_iMaxHealth", _, g_iBot);
}

static float Value(const char[] name, int entity, float start = 1.0)
{
	return TF2Attrib_HookValueFloat(start, name, entity);
}

static bool Near(float a, float b)
{
	return FloatAbs(a - b) < 0.02;
}

static void CheckClass(TFClassType kind, const char[] when)
{
	char name[64];
	FormatEx(name, sizeof(name), "%s%s", g_sClasses[kind], when);
	int health = g_iHealth[kind] * 2;
	Check(name, GetClientHealth(g_iBot) == health && MaxHealth() == health && TF2_IsPlayerInCondition(g_iBot, TFCond_SpeedBuffAlly),
		"%d of %d health, speed %.0f, speed boost %d", GetClientHealth(g_iBot), MaxHealth(), GetEntPropFloat(g_iBot, Prop_Send, "m_flMaxspeed"),
		TF2_IsPlayerInCondition(g_iBot, TFCond_SpeedBuffAlly));
	for (int slot = 0; slot < 3; slot++)
	{
		int weapon = GetPlayerWeaponSlot(g_iBot, slot);
		if (weapon == -1)
		{
			continue;
		}
		char classname[64];
		GetEntityClassname(weapon, classname, sizeof(classname));
		FormatEx(name, sizeof(name), "%s%s: %s", g_sClasses[kind], when, classname);
		int clip = GetEntProp(weapon, Prop_Send, "m_iClip1"), ammo = Ammo(weapon);
		bool good = Near(Value("mult_postfiredelay", weapon), 0.5) && Near(Value("mult_reload_time", weapon), 0.5);
		if (slot < 2)
		{
			int stockClip = g_iStock[kind][slot * 2], stockAmmo = g_iStock[kind][slot * 2 + 1];
			good = good && (stockClip < 0 || clip == stockClip * 2) && (stockAmmo < 0 || ammo == stockAmmo * 2);
		}
		Check(name, good, "clip %d (size x%.2f), carries %d, shots x%.2f, reload x%.2f", clip, Value("mult_clipsize", weapon), ammo, Value("mult_postfiredelay", weapon), Value("mult_reload_time", weapon));
	}
}

static int Give(const char[] classname, int index, int slot)
{
	TF2_RemoveWeaponSlot(g_iBot, slot);
	int weapon = CreateEntityByName(classname);
	SetEntProp(weapon, Prop_Send, "m_iItemDefinitionIndex", index);
	SetEntProp(weapon, Prop_Send, "m_iEntityLevel", 1);
	SetEntProp(weapon, Prop_Send, "m_iEntityQuality", 6);
	SetEntProp(weapon, Prop_Send, "m_bInitialized", 1);
	DispatchSpawn(weapon);
	EquipPlayerWeapon(g_iBot, weapon);
	return weapon;
}

static int Building(const char[] classname)
{
	int entity = -1;
	while ((entity = FindEntityByClassname(entity, classname)) != -1)
	{
		if (GetEntPropEnt(entity, Prop_Send, "m_hBuilder") == g_iBot && !GetEntProp(entity, Prop_Send, "m_bPlacing"))
		{
			return entity;
		}
	}
	return -1;
}

static float Step(int step)
{
	if (step < 18)
	{
		TFClassType kind = view_as<TFClassType>(step / 2 + 1);
		if (step % 2 == 0)
		{
			Become(kind);
			return 0.5;
		}
		CheckClass(kind, "");
		return 0.1;
	}
	int weapon;
	switch (step - 18)
	{
		// The second time in a row it is still twice as much, and the weapons really shoot and load that fast
		case 0: { Become(TFClass_Soldier); return 0.3; }
		case 1: { Become(TFClass_Soldier); return 0.8; }
		case 2:
		{
			CheckClass(TFClass_Soldier, ", third life");
			g_iButtons = IN_ATTACK;
			return 2.1;
		}
		case 3:
		{
			weapon = GetPlayerWeaponSlot(g_iBot, 0);
			int shots = 8 - GetEntProp(weapon, Prop_Send, "m_iClip1");
			Check("rockets in 2 seconds", shots >= 5 && shots <= 6, "%d, without the plugin 3", shots);
			g_iButtons = 0;
			SetEntProp(weapon, Prop_Send, "m_iClip1", 0);
			return 0.5;
		}
		case 4: { g_iButtons = IN_RELOAD; return 2.5; }
		case 5:
		{
			int rockets = GetEntProp(GetPlayerWeaponSlot(g_iBot, 0), Prop_Send, "m_iClip1");
			Check("rockets loaded in 2.5 seconds", rockets >= 5, "%d, without the plugin 2", rockets);
			g_iButtons = 0;
			TF2_RemoveCondition(g_iBot, TFCond_SpeedBuffAlly);
			return 0.7;
		}
		case 6:
		{
			Check("the speed boost comes back", TF2_IsPlayerInCondition(g_iBot, TFCond_SpeedBuffAlly), "speed %.0f", GetEntPropFloat(g_iBot, Prop_Send, "m_flMaxspeed"));
			Check("rocket speed", Near(Value("mult_projectile_speed", GetPlayerWeaponSlot(g_iBot, 0)), 2.0), "x%.2f", Value("mult_projectile_speed", GetPlayerWeaponSlot(g_iBot, 0)));
			weapon = Give("tf_weapon_particle_cannon", 441, 0);
			SetEntPropFloat(weapon, Prop_Send, "m_flEnergy", 0.0);
			SetEntPropEnt(g_iBot, Prop_Send, "m_hActiveWeapon", weapon);
			return 0.5;
		}
		case 7: { g_iButtons = IN_RELOAD; return 6.0; }
		case 8:
		{
			LogMessage("Info: a Cow Mangler loads up to %.1f energy, without the plugin 20", GetEntPropFloat(GetPlayerWeaponSlot(g_iBot, 0), Prop_Send, "m_flEnergy"));
			Become(TFClass_DemoMan);
			return 0.5;
		}
		case 9:
		{
			weapon = GetPlayerWeaponSlot(g_iBot, 1);
			int most = TF2Attrib_HookValueInt(8, "add_max_pipebombs", weapon);
			Check("stickybombs", most == 16 && Near(Value("sticky_arm_time", weapon, 0.8), 0.4) && Near(Value("stickybomb_charge_rate", weapon), 0.5),
				"%d, arm in %.2f s, charge x%.2f", most, Value("sticky_arm_time", weapon, 0.8), Value("stickybomb_charge_rate", weapon));
			Check("grenades keep their speed", Near(Value("mult_projectile_speed", weapon), 1.0), "x%.2f", Value("mult_projectile_speed", weapon));
			weapon = Give("tf_weapon_pipebomblauncher", 130, 1);
			most = TF2Attrib_HookValueInt(8, "add_max_pipebombs", weapon);
			Check("Scottish Resistance", most == 28 && Near(Value("sticky_arm_time", weapon, 0.8), 0.8) && Near(Value("mult_postfiredelay", weapon), 0.375),
				"%d, arm in %.2f s, shots x%.3f (it has x0.75 itself)", most, Value("sticky_arm_time", weapon, 0.8), Value("mult_postfiredelay", weapon));
			Become(TFClass_Medic);
			return 0.5;
		}
		case 10:
		{
			weapon = GetPlayerWeaponSlot(g_iBot, 1);
			Check("Medi Gun", Near(Value("mult_medigun_uberchargerate", weapon), 2.0) && Near(Value("mult_medigun_healrate", weapon), 2.0),
				"charge x%.2f, healing x%.2f", Value("mult_medigun_uberchargerate", weapon), Value("mult_medigun_healrate", weapon));
			Become(TFClass_Engineer);
			return 0.5;
		}
		// How long a sentry gun takes: with nothing, with either of the two stats of the game for it, and with the plugin's
		case 11, 14, 17, 20:
		{
			int kind = (step - 29) / 3;
			if (kind < 3)
			{
				TF2Attrib_RemoveByDefIndex(g_iBot, 92);
				TF2Attrib_RemoveByDefIndex(g_iBot, 321);
			}
			if (kind == 1)
			{
				TF2Attrib_SetByDefIndex(g_iBot, 92, 2.0);
			}
			if (kind == 2)
			{
				TF2Attrib_SetByDefIndex(g_iBot, 321, 0.5);
			}
			FakeClientCommand(g_iBot, "build 2 0");
			g_iButtons = IN_ATTACK;
			return 1.0;
		}
		case 12, 15, 18, 21:
		{
			g_iButtons = 0;
			int sentry = Building("obj_sentrygun");
			g_fBuilt = sentry == -1 ? -1.0 : GetEntPropFloat(sentry, Prop_Send, "m_flPercentageConstructed");
			return 2.0;
		}
		case 13, 16, 19, 22:
		{
			static const char stats[][] = { "nothing", "Construction rate increased", "build rate bonus", "the plugin" };
			int kind = (step - 31) / 3;
			int sentry = Building("obj_sentrygun");
			float built = sentry == -1 ? -1.0 : (GetEntPropFloat(sentry, Prop_Send, "m_flPercentageConstructed") - g_fBuilt) * 50.0;
			LogMessage("Info: with %s a sentry gun is %.1f%% built per second, up to %d health, metal %d", stats[kind], built,
				sentry == -1 ? 0 : GetEntProp(sentry, Prop_Send, "m_iMaxHealth"), GetEntProp(g_iBot, Prop_Send, "m_iAmmo", _, 3));
			if (kind == 0)
			{
				g_fStockBuild = built;
			}
			if (kind == 3)
			{
				Check("sentry gun", built > g_fStockBuild * 1.8 && built < g_fStockBuild * 2.3, "%.1f%% per second, without the plugin %.1f", built, g_fStockBuild);
			}
			if (sentry != -1)
			{
				RemoveEntity(sentry);
			}
			Become(TFClass_Engineer);
			return 0.5;
		}
		// Settings
		case 23: { SetCvar("sm_totalmayhem_factor", "3"); SetCvar("sm_totalmayhem_fire_rate", "1"); Become(TFClass_Soldier); return 0.5; }
		case 24:
		{
			weapon = GetPlayerWeaponSlot(g_iBot, 0);
			Check("factor 3, fire rate off", GetEntProp(weapon, Prop_Send, "m_iClip1") == 12 && GetClientHealth(g_iBot) == 600 && Near(Value("mult_postfiredelay", weapon), 1.0),
				"clip %d, %d health, shots x%.2f", GetEntProp(weapon, Prop_Send, "m_iClip1"), GetClientHealth(g_iBot), Value("mult_postfiredelay", weapon));
			SetCvar("sm_totalmayhem_factor", "1");
			SetCvar("sm_totalmayhem_health", "150 201 250 200 500 200 200 200 200");
			SetCvar("sm_totalmayhem_speed_boost", "0");
			return 0.5;
		}
		case 25:
		{
			weapon = GetPlayerWeaponSlot(g_iBot, 0);
			Check("changed while alive", MaxHealth() == 201 && Value("mult_clipsize", weapon) == 1.0 && !TF2_IsPlayerInCondition(g_iBot, TFCond_SpeedBuffAlly),
				"%d health, clip x%.2f, speed boost %d", MaxHealth(), Value("mult_clipsize", weapon), TF2_IsPlayerInCondition(g_iBot, TFCond_SpeedBuffAlly));
			SetCvar("sm_totalmayhem_factor", "2");
			SetCvar("sm_totalmayhem_health", "-1");
			SetCvar("sm_totalmayhem_speed_boost", "1");
			SetCvar("sm_totalmayhem_fire_rate", "-1");
			Become(TFClass_Heavy);
			return 0.5;
		}
		case 26: { CheckClass(TFClass_Heavy, ", settings back"); ServerCommand("sm plugins unload totalmayhem"); return 0.7; }
		case 27:
		{
			weapon = GetPlayerWeaponSlot(g_iBot, 0);
			Check("unloaded", MaxHealth() == 300 && GetClientHealth(g_iBot) <= 450 && Ammo(weapon) <= 200 && Value("mult_postfiredelay", weapon) == 1.0
				&& Value("mult_player_movespeed", g_iBot) == 1.0 && !TF2_IsPlayerInCondition(g_iBot, TFCond_SpeedBuffAlly),
				"%d of %d health, carries %d, shots x%.2f, speed %.0f", GetClientHealth(g_iBot), MaxHealth(), Ammo(weapon), Value("mult_postfiredelay", weapon),
				GetEntPropFloat(g_iBot, Prop_Send, "m_flMaxspeed"));
			ServerCommand("sm plugins load totalmayhem");
			return 2.0;
		}
		case 28:
		{
			CheckClass(TFClass_Heavy, ", loaded in the middle of a map");
			ServerCommand("sm_totalmayhem");
			return 0.5;
		}
	}
	return -1.0;
}

// -------------------------------------------------------------------- The bots on their own

public void Event_Death(Event event, const char[] name, bool dontBroadcast)
{
	g_iKills += g_bLive ? 1 : 0;
}

public void Event_RoundWin(Event event, const char[] name, bool dontBroadcast)
{
	if (g_bLive)
	{
		LogMessage("Round won by %s", event.GetInt("team") == 2 ? "RED" : "BLU");
	}
}

public Action Timer_Count(Handle timer)
{
	if (!g_bLive)
	{
		return Plugin_Continue;
	}
	int alive, boosted;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && IsPlayerAlive(client))
		{
			alive++;
			boosted += TF2_IsPlayerInCondition(client, TFCond_SpeedBuffAlly) && Value("mult_postfiredelay", client) < 0.6 ? 1 : 0;
		}
	}
	g_iWithout += alive - boosted;
	char map[64];
	GetCurrentMap(map, sizeof(map));
	LogMessage("Play: %s, %d kills, %d of %d alive have everything, %d did not so far", map, g_iKills, boosted, alive, g_iWithout);
	return Plugin_Continue;
}
