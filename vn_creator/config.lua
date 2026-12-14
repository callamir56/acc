Config = {}

-- Keep first-time players in the holding area while they build their character.
-- They are released here immediately after their skin has been saved.
Config.FirstSpawn = vector4(-743.95, -2282.78, 13.06, 133.61)

Config.FirstNeeds = {
    enabled = true,
    hunger = 1000000,
    thirst = 1000000
}

Config.FirstItems = {
    { name = 'water', count = 3 },
    { name = 'burger', count = 3 },
    { name = 'phone', count = 1 }
}

Config.FirstProtect = 10
