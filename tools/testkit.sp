// What the tests of titan.tf's small TF2 plugins share, tools/testkit.sp as in Teleport-on-Kill: bots that stand still,
// flat places and things to put in the way. Only the test loads it. It is not part of a release.

#define BOX_MODEL "models/props_gameplay/resupply_locker.mdl"

int g_iPassed, g_iFailed;

stock void Check(const char[] name, bool good, const char[] format, any ...)
{
	char detail[256];
	VFormat(detail, sizeof(detail), format, 4);
	LogMessage("Test: %s: %s (%s)", name, good ? "ok" : "FAILED", detail);
	if (good)
	{
		g_iPassed++;
	}
	else
	{
		g_iFailed++;
	}
}

// Nobody walks or dies while a test runs, except by the test
stock void HoldStill()
{
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && IsPlayerAlive(client))
		{
			SetEntityMoveType(client, MOVETYPE_NONE);
			SetEntProp(client, Prop_Data, "m_takedamage", 0);
		}
	}
}

stock void LetGo()
{
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && IsPlayerAlive(client))
		{
			SetEntityMoveType(client, MOVETYPE_WALK);
			SetEntProp(client, Prop_Data, "m_takedamage", 2);
		}
	}
}

stock void Kill(int victim, int killer)
{
	SetEntProp(victim, Prop_Data, "m_takedamage", 2);
	SDKHooks_TakeDamage(victim, killer, killer, 9000.0);
}

stock int FindBot(int team, int except = 0)
{
	for (int client = 1; client <= MaxClients; client++)
	{
		if (client != except && IsClientInGame(client) && IsFakeClient(client) && GetClientTeam(client) == team && !IsClientSourceTV(client))
		{
			return client;
		}
	}
	return 0;
}

stock int CountAlive()
{
	int alive;
	for (int client = 1; client <= MaxClients; client++)
	{
		alive += IsClientInGame(client) && IsPlayerAlive(client) ? 1 : 0;
	}
	return alive;
}

// Lets a spot fall on the ground. False when there is none.
stock bool ToGround(float at[3])
{
	static const float mins[3] = { -24.0, -24.0, 0.0 };
	static const float maxs[3] = { 24.0, 24.0, 82.0 };
	float start[3], end[3];
	start = at;
	end = at;
	start[2] += 10.0;
	end[2] -= 200.0;
	TR_TraceHullFilter(start, end, mins, maxs, MASK_PLAYERSOLID, Hit_Map);
	if (TR_StartSolid() || !TR_DidHit())
	{
		return false;
	}
	TR_GetEndPosition(at);
	return true;
}

// A flat place under the sky or a high ceiling, far from the other one: next to health, ammo or a control point
stock bool FindPlace(float at[3], const float other[3], float half, float height)
{
	static const char names[][] = { "item_ammopack_medium", "item_ammopack_small", "item_ammopack_full", "item_healthkit_small", "item_healthkit_medium", "team_control_point" };
	float mins[3], maxs[3], probe[3], low[3];
	mins[0] = mins[1] = -half;
	mins[2] = 6.0;
	maxs[0] = maxs[1] = half;
	maxs[2] = height;
	for (int i = 0; i < sizeof(names); i++)
	{
		int entity = -1;
		while ((entity = FindEntityByClassname(entity, names[i])) != -1)
		{
			float middle[3];
			GetEntPropVector(entity, Prop_Data, "m_vecAbsOrigin", middle);
			for (int turn = 0; turn < 25; turn++)		// The item itself and 24 spots around it
			{
				at = middle;
				if (turn)
				{
					float angle = DegToRad(45.0 * ((turn - 1) % 8)), away = 120.0 * ((turn - 1) / 8 + 1);
					at[0] += Cosine(angle) * away;
					at[1] += Sine(angle) * away;
				}
				if (!ToGround(at) || GetVectorDistance(at, other) < 700.0)
				{
					continue;
				}
				TR_TraceHullFilter(at, at, mins, maxs, MASK_PLAYERSOLID, Hit_Map);
				if (TR_DidHit())
				{
					continue;
				}
				bool flat = true;
				for (int corner = 0; corner < 4 && flat; corner++)
				{
					probe = at;
					probe[0] += corner & 1 ? half : -half;
					probe[1] += corner & 2 ? half : -half;
					low = probe;
					probe[2] += 6.0;
					low[2] -= 6.0;
					TR_TraceRayFilter(probe, low, MASK_PLAYERSOLID, RayType_EndPoint, Hit_Map);
					flat = TR_DidHit();
				}
				if (flat)
				{
					return true;
				}
			}
		}
	}
	return false;
}

public bool Hit_Map(int entity, int mask)
{
	return entity == 0 || (entity > MaxClients && !IsSmall(entity));
}

public bool Hit_World(int entity, int mask)
{
	return entity == 0;
}

static stock bool IsSmall(int entity)
{
	char name[64];
	GetEntityClassname(entity, name, sizeof(name));
	return strncmp(name, "tf_", 3) == 0 || strncmp(name, "item_", 5) == 0;
}

// Is a player inside the map's walls or floor?
stock bool IsInWall(int client)
{
	float at[3], mins[3], maxs[3];
	GetClientAbsOrigin(client, at);
	GetClientMins(client, mins);
	GetClientMaxs(client, maxs);
	TR_TraceHullFilter(at, at, mins, maxs, MASK_PLAYERSOLID, Hit_World);
	return TR_DidHit();
}

// A solid box around a spot, from bottom to top above it: a low ceiling, or a thing of another class to look at
stock int MakeBox(const char[] classname, const float at[3], float half, float bottom, float top)
{
	int entity = CreateEntityByName(classname);
	DispatchKeyValue(entity, "model", BOX_MODEL);
	DispatchKeyValue(entity, "solid", "2");
	DispatchSpawn(entity);
	SetEntProp(entity, Prop_Send, "m_usSolidFlags", 0);
	SetBox(entity, at, half, bottom, top);
	return entity;
}

// A pit: a trigger that hurts everybody in it
stock int MakePit(const float at[3], float half)
{
	int entity = CreateEntityByName("trigger_hurt");
	DispatchKeyValue(entity, "damage", "1");
	DispatchKeyValue(entity, "spawnflags", "1");
	DispatchSpawn(entity);
	ActivateEntity(entity);
	SetEntityModel(entity, BOX_MODEL);
	SetEntProp(entity, Prop_Send, "m_fEffects", GetEntProp(entity, Prop_Send, "m_fEffects") | 32);		// Nobody sees it
	SetBox(entity, at, half, -20.0, 100.0);
	return entity;
}

static stock void SetBox(int entity, const float at[3], float half, float bottom, float top)
{
	float mins[3], maxs[3];
	mins[0] = mins[1] = -half;
	mins[2] = bottom;
	maxs[0] = maxs[1] = half;
	maxs[2] = top;
	SetEntProp(entity, Prop_Send, "m_nSolidType", 2);
	SetEntPropVector(entity, Prop_Send, "m_vecMins", mins);
	SetEntPropVector(entity, Prop_Send, "m_vecMaxs", maxs);
	TeleportEntity(entity, at, NULL_VECTOR, NULL_VECTOR);
}

stock void RemoveBox(int &reference)
{
	int entity = EntRefToEntIndex(reference);
	if (entity > MaxClients)
	{
		SetEntProp(entity, Prop_Send, "m_nSolidType", 0);		// It is only gone after this frame, but must not be in the way now
		RemoveEntity(entity);
	}
	reference = INVALID_ENT_REFERENCE;
}

stock void SetCvar(const char[] name, const char[] value)
{
	ConVar cvar = FindConVar(name);
	if (cvar == null)
	{
		Check(name, false, "no such setting");
		return;
	}
	cvar.SetString(value);
}
