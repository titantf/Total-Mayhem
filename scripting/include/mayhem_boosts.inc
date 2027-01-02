// The boosts of Total Mayhem and Sudden Death: faster weapons, bigger clips, more health and speed, and so on. One source:
// this file is the same in both repos, so change it in both. It needs TF2 Attributes on the server. Without that plugin it
// does nothing.
//
// The plugin that includes it has the settings. It fills g_Boosts from them and calls:
//   Boosts_SetLibrary(bool)			is "tf2attributes" there?
//   Boosts_Apply(client)				in player_spawn. It also fills health, clips and ammo
//   Boosts_Equipped(client, weapon)	in SDKHook_WeaponEquipPost
//   Boosts_Refresh()					after g_Boosts changed
//   Boosts_KeepSpeed()					a few times a second, when g_Boosts.speedBoost is used
//   Boosts_RemoveAll()					when the plugin is turned off or unloaded
#if defined _mayhem_boosts_included
	#endinput
#endif
#define _mayhem_boosts_included

#include <tf2_stocks>
// A plugin that cannot do without TF2 Attributes includes it before this file
#undef REQUIRE_PLUGIN
#include <tf2attributes>
#define REQUIRE_PLUGIN

#define STICKY_ARM_TIME 0.8		// Seconds, of a launcher without an arm time of its own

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

enum
{
	Boost_FireRate,
	Boost_Reload,
	Boost_Clip,
	Boost_Ammo,
	Boost_Metal,
	Boost_Stickies,
	Boost_StickySpeed,
	Boost_ProjectileSpeed,
	Boost_Uber,
	Boost_Heal,
	Boost_SniperCharge,
	Boost_Recharge,
	Boost_Cloak,
	Boost_SpinUp,
	Boost_SentryFireRate,
	Boost_Build,
	Boost_BuildingHealth,
	BOOSTS
};

enum struct BoostValues
{
	bool on;
	float times[BOOSTS];	// How many times better. 1: as in the game
	float health[10];		// Of each TFClassType
	float moveSpeed;		// Units per second on top
	bool speedBoost;		// The one of the Disciplinary Action, for as long as a player lives
	float ammoRegen;		// Part of the full ammo that comes back every 5 seconds
	bool seeHealth;			// Of enemies
}
BoostValues g_Boosts;

enum struct BoostStat
{
	int boost;
	int attribute;		// Of the game, by its number in items_game.txt
	bool time;			// The game counts seconds here: twice as good is half of it
}

// All of them go on the player, where they multiply what the weapons have themselves. So a weapon keeps its own bonus or
// malus, a new weapon has them at once, and nothing can be applied twice.
static const BoostStat g_BoostStats[] =
{
	{ Boost_FireRate, 6, true },			// fire rate bonus: also the swing of a melee weapon and the draw of a bow
	{ Boost_FireRate, 256, true },			// mult airblast refire time
	{ Boost_Reload, 97, true },				// Reload time decreased
	{ Boost_Clip, ATTRIBUTE_CLIP, false },	// clip size bonus
	{ Boost_Ammo, ATTRIBUTE_AMMO, false },	// maxammo primary increased
	{ Boost_Ammo, 78, false },				// maxammo secondary increased
	{ Boost_Ammo, 279, false },				// maxammo grenades1 increased: balls, jars, cleavers, food
	{ Boost_Metal, ATTRIBUTE_METAL, false },	// maxammo metal increased
	{ Boost_StickySpeed, 670, true },		// stickybomb charge rate
	{ Boost_ProjectileSpeed, 475, false },	// Projectile speed increased HIDDEN
	{ Boost_Uber, 10, false },				// ubercharge rate bonus
	{ Boost_Heal, 8, false },				// heal rate bonus
	{ Boost_SniperCharge, 41, false },		// sniper charge per sec
	{ Boost_Recharge, 278, true },			// effect bar recharge rate increased: drinks, jars, balls, cleavers
	{ Boost_Recharge, 874, true },			// mult_item_meter_charge_rate: food, Razorback, Thermal Thruster, Gas Passer
	{ Boost_Recharge, 249, false },			// charge recharge rate increased: shields
	{ Boost_Recharge, 478, false },			// rage giving scale: banners. The game reads it from the player who is hit
	{ Boost_Cloak, 35, false },				// mult cloak meter regen rate
	{ Boost_SpinUp, 87, true },				// minigun spinup time decreased
	{ Boost_SentryFireRate, 343, true },	// engy sentry fire rate increased
	{ Boost_Build, 321, true },				// build rate bonus. With 92 for the wrench on top it would be 2.6 times, not 2
	{ Boost_BuildingHealth, 286, false }	// engy building health bonus
};

// By TFClassType
static const float g_fClassHealth[] = { 0.0, 125.0, 125.0, 200.0, 175.0, 150.0, 300.0, 175.0, 125.0, 125.0 };
static const float g_fClassSpeed[] = { 0.0, 400.0, 300.0, 240.0, 280.0, 320.0, 230.0, 300.0, 320.0, 300.0 };

static bool g_bAttributes;
static bool g_bSpeedGiven[MAXPLAYERS + 1];

stock void Boosts_SetLibrary(bool there)
{
	g_bAttributes = there;
}

/** The health a class has without boosts. */
stock float Boosts_NormalHealth(TFClassType kind)
{
	return g_fClassHealth[kind];
}

stock bool Boosts_AreOn()
{
	return g_bAttributes && g_Boosts.on;
}

/**
 * Reads nine numbers in the order of the class menu, which everybody knows, into the order of the game.
 *
 * @return		How many numbers there were. The classes without one have 0.
 */
stock int Boosts_ReadClasses(const char[] text, float numbers[10])
{
	static const int places[] = { 0, 0, 7, 1, 3, 6, 4, 2, 8, 5 };
	char parts[9][12];
	int count = ExplodeString(text, " ", parts, sizeof(parts), sizeof(parts[]));
	for (int kind = 1; kind < sizeof(numbers); kind++)
	{
		numbers[kind] = places[kind] < count ? StringToFloat(parts[places[kind]]) : 0.0;
	}
	return count;
}

stock void Boosts_Apply(int client)
{
	// The game also sends player_spawn for a player who has no class yet
	if (!Boosts_AreOn() || !IsPlayerAlive(client) || TF2_GetPlayerClass(client) == TFClass_Unknown)
	{
		return;
	}
	TFClassType kind = TF2_GetPlayerClass(client);
	float healthBefore = Boost_Given(client, ATTRIBUTE_HEALTH, 0.0);		// From the class of their last life
	for (int i = 0; i < sizeof(g_BoostStats); i++)
	{
		float times = g_Boosts.times[g_BoostStats[i].boost];
		if (g_BoostStats[i].boost == Boost_ProjectileSpeed && (kind == TFClass_DemoMan || kind == TFClass_Sniper))
		{
			times = 1.0;		// Grenades would fly over everybody, and arrows are at the game's limit of 3500 already
		}
		Boost_Set(client, g_BoostStats[i].attribute, g_BoostStats[i].time ? 1.0 / times : times, 1.0);
	}
	float healthNow = g_Boosts.health[kind] - g_fClassHealth[kind];
	Boost_Set(client, ATTRIBUTE_HEALTH, healthNow, 0.0);
	Boost_Set(client, ATTRIBUTE_MOVE_SPEED, 1.0 + g_Boosts.moveSpeed / g_fClassSpeed[kind], 1.0);
	Boost_Set(client, ATTRIBUTE_AMMO_REGEN, g_Boosts.ammoRegen, 0.0);
	Boost_Set(client, ATTRIBUTE_SEE_HEALTH, g_Boosts.seeHealth ? 1.0 : 0.0, 0.0);
	Boost_StickyLimits(client, GetPlayerWeaponSlot(client, TFWeaponSlot_Secondary));

	Boost_ForgetWeapons(client);
	if (healthBefore > healthNow)
	{
		SetEntityHealth(client, GetClientHealth(client) - RoundFloat(healthBefore - healthNow));
	}
	TF2_RegeneratePlayer(client);		// Fills the health, the clips and the ammo to the new limits
	if (g_Boosts.speedBoost)
	{
		Boost_GiveSpeed(client);
	}
	else
	{
		Boost_UpdateSpeed(client);
	}
}

/** Takes everything back from a player, also what they have over the old limits. */
stock void Boosts_Remove(int client)
{
	if (!g_bAttributes)
	{
		return;
	}
	float clip = Boost_Given(client, ATTRIBUTE_CLIP), ammo = Boost_Given(client, ATTRIBUTE_AMMO), metal = Boost_Given(client, ATTRIBUTE_METAL);

	for (int i = 0; i < sizeof(g_BoostStats); i++)
	{
		TF2Attrib_RemoveByDefIndex(client, g_BoostStats[i].attribute);
	}
	TF2Attrib_RemoveByDefIndex(client, ATTRIBUTE_MAX_STICKIES);
	TF2Attrib_RemoveByDefIndex(client, ATTRIBUTE_ARM_SHORTER);
	TF2Attrib_RemoveByDefIndex(client, ATTRIBUTE_HEALTH);
	TF2Attrib_RemoveByDefIndex(client, ATTRIBUTE_MOVE_SPEED);
	TF2Attrib_RemoveByDefIndex(client, ATTRIBUTE_AMMO_REGEN);
	TF2Attrib_RemoveByDefIndex(client, ATTRIBUTE_SEE_HEALTH);
	Boost_ForgetWeapons(client);
	bool speedGiven = g_bSpeedGiven[client];
	g_bSpeedGiven[client] = false;
	if (!IsPlayerAlive(client) || TF2_GetPlayerClass(client) == TFClass_Unknown)
	{
		return;
	}

	if (speedGiven)
	{
		TF2_RemoveCondition(client, TFCond_SpeedBuffAlly);
	}
	Boost_UpdateSpeed(client);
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

/** Gives everybody alive what g_Boosts says now, or takes it back when the boosts are off. Returns how many have them. */
stock int Boosts_Refresh()
{
	int players;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsClientInGame(client))
		{
			continue;
		}
		Boosts_Remove(client);
		if (Boosts_AreOn() && IsPlayerAlive(client) && TF2_GetPlayerClass(client) != TFClass_Unknown)
		{
			Boosts_Apply(client);
			players++;
		}
	}
	return players;
}

stock void Boosts_RemoveAll()
{
	g_Boosts.on = false;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client))
		{
			Boosts_Remove(client);
		}
	}
}

stock void Boosts_Equipped(int client, int weapon)
{
	if (Boosts_AreOn() && weapon != -1 && IsPlayerAlive(client))
	{
		TF2Attrib_ClearCache(weapon);
		Boost_StickyLimits(client, weapon);
	}
}

/** Other things in the game take the speed boost away, such as the end of a Disciplinary Action's. */
stock void Boosts_KeepSpeed()
{
	if (!Boosts_AreOn() || !g_Boosts.speedBoost)
	{
		return;
	}
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && IsPlayerAlive(client) && !TF2_IsPlayerInCondition(client, TFCond_SpeedBuffAlly))
		{
			Boost_GiveSpeed(client);
		}
	}
}

// -------------------------------------------------------------------- Only for this file

static stock void Boost_GiveSpeed(int client)
{
	TF2_AddCondition(client, TFCond_SpeedBuffAlly, TFCondDuration_Infinite);
	g_bSpeedGiven[client] = true;
}

/** The game works a player's speed out again when a condition changes. */
static stock void Boost_UpdateSpeed(int client)
{
	if (!TF2_IsPlayerInCondition(client, TFCond_SpeedBuffAlly))
	{
		TF2_AddCondition(client, TFCond_SpeedBuffAlly, 0.01);
	}
}

static stock void Boost_Set(int entity, int attribute, float value, float normal)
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

/** What this file gave a player, or the normal value without it. */
static stock float Boost_Given(int client, int attribute, float normal = 1.0)
{
	Address given = TF2Attrib_GetByDefIndex(client, attribute);
	return given == Address_Null ? normal : TF2Attrib_GetValue(given);
}

/**
 * A weapon remembers every stat it once worked out, such as its clip from before it had an owner, and a change on the
 * player does not reach that memory.
 */
static stock void Boost_ForgetWeapons(int client)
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

/** Stickybombs: the game adds here, it does not multiply. */
static stock void Boost_StickyLimits(int client, int launcher)
{
	char classname[64];
	if (launcher == -1 || !GetEntityClassname(launcher, classname, sizeof(classname)) || !StrEqual(classname, "tf_weapon_pipebomblauncher"))
	{
		return;
	}
	float most = 8.0 + Boost_OwnAttribute(launcher, ATTRIBUTE_MAX_STICKIES) + Boost_OwnAttribute(launcher, ATTRIBUTE_LESS_STICKIES);
	float arm = STICKY_ARM_TIME + Boost_OwnAttribute(launcher, ATTRIBUTE_ARM_LONGER) + Boost_OwnAttribute(launcher, ATTRIBUTE_ARM_SHORTER);
	Boost_Set(client, ATTRIBUTE_MAX_STICKIES, float(RoundFloat(most * (g_Boosts.times[Boost_Stickies] - 1.0))), 0.0);
	Boost_Set(client, ATTRIBUTE_ARM_SHORTER, arm / g_Boosts.times[Boost_StickySpeed] - arm, 0.0);
}

/** What a weapon has itself, given to it or from its kind. 0 without it. */
static stock float Boost_OwnAttribute(int weapon, int attribute)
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
