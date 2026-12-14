--!strict
local ParkourConfig = {}

ParkourConfig.BLOCK_STUDS = 3.5
ParkourConfig.VOID_RESET_Y = -22
ParkourConfig.BASE_WALK_SPEED = 18.5
ParkourConfig.SPRINT_WALK_SPEED = 23.8
ParkourConfig.JUMP_HEIGHT = 4.95 -- Snappy forgiving 1-block jumps (< 7.0 studs so 2-block exploits remain blocked)
ParkourConfig.DEFAULT_FOV = 75
ParkourConfig.SPRINT_FOV_BOOST = 7

ParkourConfig.PROGRESS_MIN_Y = 45.5
ParkourConfig.PROGRESS_MAX_Y = 507.5

ParkourConfig.SNOWFLAKE_TEXTURE = "rbxassetid://124220904495948"
ParkourConfig.BLOCK_PARTICLE_TEXTURE = "rbxassetid://128505662081025"

ParkourConfig.BSL_AMBER_SKYBOX = {
    bk = "rbxassetid://99467131626497",
    dn = "rbxassetid://76183743970490",
    ft = "rbxassetid://101844580829917",
    lf = "rbxassetid://89596673879072",
    rt = "rbxassetid://131629214686353",
    up = "rbxassetid://75586174735060",
}

ParkourConfig.WINTER_SKYBOX = {
    bk = "rbxassetid://136146570497419",
    dn = "rbxassetid://76157543887170",
    ft = "rbxassetid://91369309516102",
    lf = "rbxassetid://127621247095363",
    rt = "rbxassetid://77217470695399",
    up = "rbxassetid://92789296149593",
}

ParkourConfig.BSL_ALT_SKYBOX = {
    bk = "rbxassetid://78084520887234",
    dn = "rbxassetid://98500583143017",
    ft = "rbxassetid://139444704223667",
    lf = "rbxassetid://136178766041573",
    rt = "rbxassetid://88488459226166",
    up = "rbxassetid://79370839993425",
}

export type CheckpointDef = {
    stage: number,
    label: string,
    pos: Vector3,
}

ParkourConfig.CHECKPOINTS = {
    { stage = 0,  label = "Start",         pos = Vector3.new(75.25, 45.5, -8.75) },
    { stage = 1,  label = "Checkpoint 1",  pos = Vector3.new(-68.25, 77.0, -8.75) },
    { stage = 2,  label = "Checkpoint 2",  pos = Vector3.new(68.25, 112.0, -8.75) },
    { stage = 3,  label = "Checkpoint 3",  pos = Vector3.new(-71.75, 143.5, -8.75) },
    { stage = 4,  label = "Checkpoint 4",  pos = Vector3.new(68.25, 178.5, -8.75) },
    { stage = 5,  label = "Checkpoint 5",  pos = Vector3.new(-75.25, 206.5, -8.75) },
    { stage = 6,  label = "Checkpoint 6",  pos = Vector3.new(71.75, 238.0, -8.75) },
    { stage = 7,  label = "Checkpoint 7",  pos = Vector3.new(-78.75, 276.5, -8.75) },
    { stage = 8,  label = "Checkpoint 8",  pos = Vector3.new(85.75, 304.5, -8.75) },
    { stage = 9,  label = "Checkpoint 9",  pos = Vector3.new(-78.75, 339.5, -8.75) },
    { stage = 10, label = "Checkpoint 10", pos = Vector3.new(78.75, 367.5, -8.75) },
    { stage = 11, label = "Checkpoint 11", pos = Vector3.new(-64.75, 399.0, -8.75) },
    { stage = 12, label = "Checkpoint 12", pos = Vector3.new(71.75, 434.0, -8.75) },
    { stage = 13, label = "Checkpoint 13", pos = Vector3.new(-75.25, 465.5, -8.75) },
} :: { CheckpointDef }

ParkourConfig.FINISH_PLATES = {
    Vector3.new(-1.75, 507.5, 5.25),
    Vector3.new(-1.75, 507.5, 8.75),
}

-- Shaders (bsl_afternoon is Default; winter_sky cycles Day->Rose Dusk->Starry Night by altitude)
ParkourConfig.SHADERS = {
    {
        id = "bsl_afternoon",
        name = "BSL Golden Afternoon",
        desc = "Default warm amber sunset clouds, glassy water & soft volumetric glow",
        price = 0,
        dynamicAltitude = false,
        sky = "BSL",
        waterColor = Color3.fromRGB(72, 116, 152),
        clockTime = 16.2,
        brightness = 1.95,
        exposure = -0.20,
        ambient = Color3.fromRGB(70, 82, 110),
        outdoorAmbient = Color3.fromRGB(112, 130, 168),
        shiftTop = Color3.fromRGB(255, 230, 198),
        shiftBottom = Color3.fromRGB(115, 132, 172),
        atmoDensity = 0.24,
        atmoOffset = 0.25,
        atmoColor = Color3.fromRGB(215, 228, 248),
        atmoDecay = Color3.fromRGB(165, 180, 205),
        atmoGlare = 0.15,
        atmoHaze = 1.4,
        sunRays = 0.08,
        bloom = 0.18,
        bloomThreshold = 1.90,
        ccBrightness = 0.02,
        contrast = 0.08,
        saturation = 0.12,
        tint = Color3.fromRGB(255, 250, 244),
        cloudColor = Color3.fromRGB(245, 238, 235),
        lanternMult = 1.10,
    },
    {
        id = "winter_sky",
        name = "Winter Sky (Day-Night)",
        desc = "Dynamic sky shifting Day -> Rose Dusk -> Starry Night as you climb",
        price = 0,
        dynamicAltitude = true,
        sky = "WINTER",
        clockTime = 14.8,
        brightness = 1.65,
        exposure = -0.02,
        ambient = Color3.fromRGB(76, 90, 122),
        outdoorAmbient = Color3.fromRGB(130, 152, 188),
        shiftTop = Color3.fromRGB(255, 238, 232),
        shiftBottom = Color3.fromRGB(168, 200, 248),
        atmoDensity = 0.24,
        atmoColor = Color3.fromRGB(228, 214, 224),
        atmoDecay = Color3.fromRGB(132, 174, 226),
        atmoGlare = 0.38,
        atmoHaze = 1.7,
        sunRays = 0.14,
        bloom = 0.28,
        bloomThreshold = 1.22,
        contrast = 0.08,
        saturation = 0.12,
        tint = Color3.fromRGB(254, 250, 252),
        cloudColor = Color3.fromRGB(252, 244, 248),
        lanternMult = 1.0,
    },
    {
        id = "golden_day",
        name = "BSL Golden Day",
        desc = "Warm sunlit snow and cool crisp alpine shadows",
        price = 0,
        dynamicAltitude = false,
        sky = "BSL",
        clockTime = 15.6,
        brightness = 1.75,
        exposure = -0.08,
        ambient = Color3.fromRGB(76, 88, 116),
        outdoorAmbient = Color3.fromRGB(128, 150, 184),
        shiftTop = Color3.fromRGB(255, 220, 178),
        shiftBottom = Color3.fromRGB(158, 194, 255),
        atmoDensity = 0.24,
        atmoColor = Color3.fromRGB(186, 214, 255),
        atmoDecay = Color3.fromRGB(118, 168, 240),
        atmoGlare = 0.42,
        atmoHaze = 1.55,
        sunRays = 0.16,
        bloom = 0.28,
        bloomThreshold = 1.25,
        contrast = 0.08,
        saturation = 0.14,
        tint = Color3.fromRGB(255, 250, 244),
        cloudColor = Color3.fromRGB(255, 248, 238),
        lanternMult = 1.0,
    },
    {
        id = "cozy_sunset",
        name = "Cozy Amber Sunset",
        desc = "Pastel peach sunbeams and glowing warm lanterns",
        price = 150,
        dynamicAltitude = false,
        sky = "WINTER",
        clockTime = 17.45,
        brightness = 1.85,
        exposure = 0.02,
        ambient = Color3.fromRGB(74, 66, 94),
        outdoorAmbient = Color3.fromRGB(126, 116, 158),
        shiftTop = Color3.fromRGB(255, 164, 102),
        shiftBottom = Color3.fromRGB(134, 150, 218),
        atmoDensity = 0.30,
        atmoColor = Color3.fromRGB(255, 198, 172),
        atmoDecay = Color3.fromRGB(214, 128, 108),
        atmoGlare = 0.58,
        atmoHaze = 2.0,
        sunRays = 0.22,
        bloom = 0.34,
        bloomThreshold = 1.15,
        contrast = 0.10,
        saturation = 0.16,
        tint = Color3.fromRGB(255, 242, 232),
        cloudColor = Color3.fromRGB(255, 210, 186),
        lanternMult = 1.45,
    },
    {
        id = "lantern_night",
        name = "Starry Lantern Night",
        desc = "Crisp moonlight with radiant holiday lanterns",
        price = 150,
        dynamicAltitude = false,
        sky = "WINTER",
        clockTime = 22.8,
        brightness = 1.15,
        exposure = 0.14,
        ambient = Color3.fromRGB(40, 52, 82),
        outdoorAmbient = Color3.fromRGB(74, 96, 146),
        shiftTop = Color3.fromRGB(128, 162, 224),
        shiftBottom = Color3.fromRGB(58, 76, 122),
        atmoDensity = 0.28,
        atmoColor = Color3.fromRGB(84, 112, 174),
        atmoDecay = Color3.fromRGB(48, 68, 116),
        atmoGlare = 0.20,
        atmoHaze = 1.6,
        sunRays = 0.06,
        bloom = 0.42,
        bloomThreshold = 1.05,
        contrast = 0.10,
        saturation = 0.06,
        tint = Color3.fromRGB(226, 236, 255),
        cloudColor = Color3.fromRGB(132, 152, 198),
        lanternMult = 1.9,
    },
    {
        id = "pastel_sakura",
        name = "Pastel Rose Frost",
        desc = "Soft lavender-blush snow highlights with silk skies",
        price = 250,
        dynamicAltitude = false,
        sky = "WINTER",
        clockTime = 16.6,
        brightness = 1.75,
        exposure = 0.04,
        ambient = Color3.fromRGB(86, 76, 108),
        outdoorAmbient = Color3.fromRGB(146, 134, 172),
        shiftTop = Color3.fromRGB(255, 204, 224),
        shiftBottom = Color3.fromRGB(172, 192, 245),
        atmoDensity = 0.26,
        atmoColor = Color3.fromRGB(246, 212, 230),
        atmoDecay = Color3.fromRGB(162, 146, 212),
        atmoGlare = 0.44,
        atmoHaze = 1.85,
        sunRays = 0.16,
        bloom = 0.34,
        bloomThreshold = 1.18,
        contrast = 0.06,
        saturation = 0.18,
        tint = Color3.fromRGB(255, 244, 250),
        cloudColor = Color3.fromRGB(255, 228, 240),
        lanternMult = 1.2,
    },
    {
        id = "northern_aurora",
        name = "Northern Aurora",
        desc = "Emerald-cyan polar twilight with glowing ice sheen",
        price = 350,
        dynamicAltitude = false,
        sky = "WINTER",
        clockTime = 20.6,
        brightness = 1.25,
        exposure = 0.12,
        ambient = Color3.fromRGB(46, 76, 86),
        outdoorAmbient = Color3.fromRGB(78, 128, 148),
        shiftTop = Color3.fromRGB(110, 236, 212),
        shiftBottom = Color3.fromRGB(62, 92, 152),
        atmoDensity = 0.30,
        atmoColor = Color3.fromRGB(110, 206, 198),
        atmoDecay = Color3.fromRGB(44, 96, 138),
        atmoGlare = 0.28,
        atmoHaze = 1.9,
        sunRays = 0.08,
        bloom = 0.40,
        bloomThreshold = 1.08,
        contrast = 0.10,
        saturation = 0.16,
        tint = Color3.fromRGB(224, 252, 248),
        cloudColor = Color3.fromRGB(132, 216, 202),
        lanternMult = 1.7,
    },
    {
        id = "crimson_solstice",
        name = "Crimson Solstice",
        desc = "Dramatic deep holiday ruby-gold dusk palette",
        price = 400,
        dynamicAltitude = false,
        sky = "BSL",
        clockTime = 17.85,
        brightness = 1.80,
        exposure = 0.04,
        ambient = Color3.fromRGB(82, 54, 72),
        outdoorAmbient = Color3.fromRGB(134, 98, 126),
        shiftTop = Color3.fromRGB(255, 136, 118),
        shiftBottom = Color3.fromRGB(108, 116, 194),
        atmoDensity = 0.32,
        atmoColor = Color3.fromRGB(246, 166, 160),
        atmoDecay = Color3.fromRGB(168, 78, 98),
        atmoGlare = 0.60,
        atmoHaze = 2.1,
        sunRays = 0.24,
        bloom = 0.38,
        bloomThreshold = 1.12,
        contrast = 0.12,
        saturation = 0.20,
        tint = Color3.fromRGB(255, 236, 234),
        cloudColor = Color3.fromRGB(255, 184, 178),
        lanternMult = 1.6,
    },
}

-- Holdable Voxel Blocks & Collector Swords
ParkourConfig.ITEMS = {
    -- Direct Daily Shop & Crate Blocks
    snow_block = { id="snow_block", name="Frost Snow Cube", kind="Block", rarity="Common", color=Color3.fromRGB(224,232,242), accent=Color3.fromRGB(186,214,240), price=40, glow=false },
    packed_ice = { id="packed_ice", name="Glacial Ice Cube", kind="Block", rarity="Common", color=Color3.fromRGB(138,196,248), accent=Color3.fromRGB(205,236,255), price=60, glow=false },
    lantern_hold = { id="lantern_hold", name="Warm Lantern", kind="Block", rarity="Uncommon", color=Color3.fromRGB(54,60,72), accent=Color3.fromRGB(255,196,105), price=90, glow=true },
    slime_cube = { id="slime_cube", name="Slime Cube", kind="Block", rarity="Uncommon", color=Color3.fromRGB(115,214,92), accent=Color3.fromRGB(178,248,142), price=120, glow=false },
    gift_cube = { id="gift_cube", name="Holiday Present", kind="Block", rarity="Rare", color=Color3.fromRGB(218,54,62), accent=Color3.fromRGB(255,220,90), price=160, glow=false },
    gold_prism = { id="gold_prism", name="Summit Gold Cube", kind="Block", rarity="Rare", color=Color3.fromRGB(246,200,56), accent=Color3.fromRGB(255,244,160), price=220, glow=true },
    void_crystal = { id="void_crystal", name="Aurora Crystal", kind="Block", rarity="Epic", color=Color3.fromRGB(88,236,216), accent=Color3.fromRGB(196,255,252), price=0, glow=true },
    -- Collector Swords (Cosmetic holdables & animated swing!)
    candy_blade = { id="candy_blade", name="Candy Cane Blade", kind="Sword", rarity="Rare", color=Color3.fromRGB(224,58,68), accent=Color3.fromRGB(250,250,255), price=0, glow=true },
    frostbite_sword = { id="frostbite_sword", name="Frostbite Sword", kind="Sword", rarity="Rare", color=Color3.fromRGB(112,210,255), accent=Color3.fromRGB(228,248,255), price=0, glow=true },
    emerald_saber = { id="emerald_saber", name="Evergreen Saber", kind="Sword", rarity="Epic", color=Color3.fromRGB(68,214,126), accent=Color3.fromRGB(255,222,95), price=0, glow=true },
    aurora_katana = { id="aurora_katana", name="Northern Katana", kind="Sword", rarity="Epic", color=Color3.fromRGB(140,136,255), accent=Color3.fromRGB(98,255,232), price=0, glow=true },
    starlight_greatsword = { id="starlight_greatsword", name="Starlight Claymore", kind="Sword", rarity="Mythic", color=Color3.fromRGB(255,204,76), accent=Color3.fromRGB(255,255,236), price=0, glow=true },
}

-- Permanent Cases (always accessible separately from rotating Daily Shop)
ParkourConfig.CASES = {
    {
        id = "frost_crate",
        name = "Frost Crate",
        price = 100,
        color = Color3.fromRGB(110, 206, 255),
        drops = {
            { id="snow_block", weight=32 },
            { id="packed_ice", weight=28 },
            { id="lantern_hold", weight=18 },
            { id="slime_cube", weight=12 },
            { id="candy_blade", weight=10 },
        },
    },
    {
        id = "holiday_armory",
        name = "Holiday Armory",
        price = 250,
        color = Color3.fromRGB(242, 108, 118),
        drops = {
            { id="gift_cube", weight=24 },
            { id="gold_prism", weight=20 },
            { id="candy_blade", weight=22 },
            { id="frostbite_sword", weight=20 },
            { id="emerald_saber", weight=14 },
        },
    },
    {
        id = "celestial_case",
        name = "Celestial Case",
        price = 500,
        color = Color3.fromRGB(255, 208, 86),
        drops = {
            { id="void_crystal", weight=26 },
            { id="emerald_saber", weight=28 },
            { id="aurora_katana", weight=28 },
            { id="starlight_greatsword", weight=18 },
        },
    },
}

-- Serene Copyright-Free Roblox Creator Store ~2:30-3:30 Lo-Fi & Piano Packs
ParkourConfig.MUSIC_PACKS = {
    {
        id = "starter_chill",
        name = "Starter Snowfall Piano",
        desc = "Serene piano & lo-fi starter tracks (~2:30-3:00)",
        price = 0,
        tracks = {
            { title = "Cozy Snowfall", assetId = "rbxassetid://9045766377", length = 152 },
            { title = "Morning Fog Lo-Fi", assetId = "rbxassetid://140492661889585", length = 175 },
        },
    },
    {
        id = "winter_lofi",
        name = "Winter Chill Lo-Fi Pack",
        desc = "Warm hearth & forest chill beats (~3:00)",
        price = 180,
        tracks = {
            { title = "Winter Chill", assetId = "rbxassetid://115223532906346", length = 180 },
            { title = "Fireside Drift", assetId = "rbxassetid://94149445540627", length = 180 },
        },
    },
    {
        id = "midnight_piano",
        name = "Midnight Ascent Pack",
        desc = "Nocturne solo piano & crystal ambient (~2:45-3:05)",
        price = 220,
        tracks = {
            { title = "Midnight Ascent", assetId = "rbxassetid://9045765634", length = 162 },
            { title = "Stream Flow Lullaby", assetId = "rbxassetid://73756960768293", length = 185 },
        },
    },
    {
        id = "frosty_melodies",
        name = "Frosty Melodies Pack",
        desc = "Summit serenades & soft lo-fi harmonies (~2:30-3:05)",
        price = 260,
        tracks = {
            { title = "Summit Serenade", assetId = "rbxassetid://9045766074", length = 150 },
            { title = "Frosty Melodies", assetId = "rbxassetid://104488640007087", length = 178 },
            { title = "Glass Horizon", assetId = "rbxassetid://116941157114803", length = 185 },
        },
    },
}

-- Hourly Rotating Featured Robux Deals (set productId > 0 in Game Settings when published!)
ParkourConfig.HOURLY_ROBUX_DEALS = {
    { id="deal_katana", title="Starlight Claymore", desc="Instant Mythic Holdable + 400 Coins", robux=149, productId=0, rewardType="Item", rewardId="starlight_greatsword", bonusCoins=400 },
    { id="deal_aurora", title="Aurora Shader + Pack", desc="Northern Aurora + Frosty Melodies", robux=99, productId=0, rewardType="BundleAurora", bonusCoins=300 },
    { id="deal_coin_pouch", title="Holiday Coin Stash", desc="+1,200 Instant Parkour Coins", robux=49, productId=0, rewardType="Coins", bonusCoins=1200 },
    { id="deal_2x_charm", title="2x Coin Charm", desc="+1.0x Permanent Coin Multiplier", robux=199, productId=0, rewardType="Multiplier", multAdd=1.0, bonusCoins=250 },
    { id="deal_case_trio", title="Armory Bundle", desc="Unlock Emerald Saber + Candy Blade", robux=79, productId=0, rewardType="ArmoryPack", bonusCoins=250 },
}

-- 50/100/15 R$ Escalating 3rd-Fall Rescue Tiers (locked at 15 R$ cap)
ParkourConfig.RESCUE_COSTS = { 5, 10, 15 }
ParkourConfig.RESCUE_PRODUCT_IDS = { [5] = 0, [10] = 0, [15] = 0 }

-- Codes (server-validated, one redeem per player)
ParkourConfig.CODES = {
    WINTER2026 = { coins = 300, shader = "pastel_sakura", desc = "+300 Coins & Pastel Rose Shader" },
    PARKOUR    = { coins = 200, desc = "+200 Coins" },
    SNOWDAY    = { coins = 250, desc = "+250 Coins" },
    FROSTY     = { coins = 150, item = "gift_cube", desc = "+150 Coins & Holiday Present" },
}

-- Daily Quest Pool
ParkourConfig.DAILY_QUESTS = {
    { id="q_checkpoints", title="Reach 3 Checkpoints", type="Checkpoints", goal=3, reward=140 },
    { id="q_climb", title="Climb 300 Altitude", type="Altitude", goal=300, reward=120 },
    { id="q_case", title="Open 1 Parkour Case", type="Cases", goal=1, reward=180 },
    { id="q_finish", title="Beat Christmas Parkour", type="Finishes", goal=1, reward=350 },
}

return ParkourConfig

