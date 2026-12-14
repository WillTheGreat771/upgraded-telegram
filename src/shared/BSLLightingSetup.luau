--!strict
-- BSL Shaders v10.1.9 -> Roblox Lighting & Atmosphere Translator
-- Recalibrated for crisp snow highlight preservation, warm-sun vs cool-blue-shadow contrast,
-- distance-only mist, rich azure sky & clouds, and restrained highlight-threshold bloom.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BSLLightingSetup = {}

BSLLightingSetup.CONSTANTS = {
	SUN_PATH_ROTATION = -40.0,
	SHADOW_SOFTNESS = 0.25,
	ENV_DIFFUSE_SCALE = 0.80,
	ENV_SPECULAR_SCALE = 0.30,

	-- BSL v10.1.9 Warm Sun vs Cool Blue Shadow Contrast
	CLOCK_TIME = 16.2,
	BRIGHTNESS = 1.95,
	EXPOSURE_COMP = -0.20,
	COLOR_SHIFT_TOP = Color3.fromRGB(255, 230, 198),
	COLOR_SHIFT_BOTTOM = Color3.fromRGB(115, 132, 172),
	OUTDOOR_AMBIENT = Color3.fromRGB(112, 130, 168),
	AMBIENT = Color3.fromRGB(70, 82, 110),

	-- Distance-only Atmospheric Mist
	ATMO_DENSITY = 0.24,
	ATMO_OFFSET = 0.25,
	ATMO_GLARE = 0.15,
	ATMO_HAZE = 1.4,
	ATMO_COLOR = Color3.fromRGB(215, 228, 248),
	ATMO_DECAY = Color3.fromRGB(165, 180, 205),

	-- Restrained Bloom (sunlit snow & held swords never bloom; only true emissives glow)
	BLOOM_INTENSITY = 0.18,
	BLOOM_SIZE = 20,
	BLOOM_THRESHOLD = 1.90,

	-- Subtle SunRays & ColorGrading
	SUN_RAYS_INTENSITY = 0.08,
	SUN_RAYS_SPREAD = 0.75,
	CC_BRIGHTNESS = 0.02,
	CC_CONTRAST = 0.08,
	CC_SATURATION = 0.12,
	CC_TINT = Color3.fromRGB(255, 250, 244),

	-- Clouds (rich azure sky + warm white clouds)
	CLOUD_COVER = 0.55,
	CLOUD_DENSITY = 0.65,
	CLOUD_COLOR = Color3.fromRGB(245, 238, 235),
}

function BSLLightingSetup.ensureInstances()
	pcall(function()
		Lighting.Technology = Enum.Technology.Future
	end)
	Lighting.ShadowSoftness = BSLLightingSetup.CONSTANTS.SHADOW_SOFTNESS
	Lighting.EnvironmentDiffuseScale = BSLLightingSetup.CONSTANTS.ENV_DIFFUSE_SCALE
	Lighting.EnvironmentSpecularScale = BSLLightingSetup.CONSTANTS.ENV_SPECULAR_SCALE
	Lighting.GeographicLatitude = math.abs(BSLLightingSetup.CONSTANTS.SUN_PATH_ROTATION)

	local sky = Lighting:FindFirstChildOfClass("Sky")
	if not sky then
		sky = Instance.new("Sky")
		sky.Name = "BSL_Sky"
		sky.Parent = Lighting
	end

	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	if not atmo then
		atmo = Instance.new("Atmosphere")
		atmo.Name = "BSL_Atmosphere"
		atmo.Parent = Lighting
	end

	local rays = Lighting:FindFirstChildOfClass("SunRaysEffect")
	if not rays then
		rays = Instance.new("SunRaysEffect")
		rays.Name = "BSL_SunRays"
		rays.Spread = BSLLightingSetup.CONSTANTS.SUN_RAYS_SPREAD
		rays.Parent = Lighting
	end

	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if not bloom then
		bloom = Instance.new("BloomEffect")
		bloom.Name = "BSL_Bloom"
		bloom.Size = BSLLightingSetup.CONSTANTS.BLOOM_SIZE
		bloom.Parent = Lighting
	end

	local cc = Lighting:FindFirstChild("BSL_ColorGrade") :: ColorCorrectionEffect?
	if not cc then
		cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
		if not cc then
			cc = Instance.new("ColorCorrectionEffect")
			cc.Name = "BSL_ColorGrade"
			cc.Parent = Lighting
		end
	end

	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	if not clouds then
		clouds = Instance.new("Clouds")
		clouds.Cover = BSLLightingSetup.CONSTANTS.CLOUD_COVER
		clouds.Density = BSLLightingSetup.CONSTANTS.CLOUD_DENSITY
		clouds.Parent = workspace.Terrain
	end

	return sky, atmo, rays, bloom, cc, clouds
end

function BSLLightingSetup.applyPreset(sh: any, altT: number, quality01: number, parkourConfig: any): number
	local sky, atmo, rays, bloom, cc, clouds = BSLLightingSetup.ensureInstances()
	Lighting.GlobalShadows = quality01 >= 0.35

	if sky and parkourConfig then
		local tex = (sh.sky == "AMBER" and parkourConfig.BSL_AMBER_SKYBOX)
			or (sh.sky == "BSL" and parkourConfig.BSL_ALT_SKYBOX)
			or parkourConfig.WINTER_SKYBOX
		if tex and sky.SkyboxFt ~= tex.ft then
			sky.SkyboxBk = tex.bk
			sky.SkyboxDn = tex.dn
			sky.SkyboxFt = tex.ft
			sky.SkyboxLf = tex.lf
			sky.SkyboxRt = tex.rt
			sky.SkyboxUp = tex.up
		end
	end

	local targetWaterColor = ((sh :: any).waterColor :: Color3?) or Color3.fromRGB(72, 116, 152)
	if workspace.Terrain.WaterColor ~= targetWaterColor then
		workspace.Terrain.WaterColor = targetWaterColor
	end
	workspace.Terrain.WaterReflectance = 0.65 + 0.35 * quality01
	workspace.Terrain.WaterWaveSize = 0.08 + 0.10 * quality01

	if clouds then
		clouds.Enabled = quality01 >= 0.20
		clouds.Cover = BSLLightingSetup.CONSTANTS.CLOUD_COVER
		clouds.Density = BSLLightingSetup.CONSTANTS.CLOUD_DENSITY
	end
	if rays then
		rays.Enabled = quality01 >= 0.30
		rays.Spread = BSLLightingSetup.CONSTANTS.SUN_RAYS_SPREAD
	end
	if bloom then
		bloom.Enabled = quality01 >= 0.15
		bloom.Size = BSLLightingSetup.CONSTANTS.BLOOM_SIZE
	end

	local fogExtra = altT * 0.10
	local lanternMultiplier = sh.lanternMult or 1.1

	if not sh.dynamicAltitude then
		Lighting.ClockTime = sh.clockTime
		Lighting.Brightness = sh.brightness
		Lighting.ExposureCompensation = sh.exposure
		Lighting.Ambient = sh.ambient
		Lighting.OutdoorAmbient = sh.outdoorAmbient
		Lighting.ColorShift_Top = sh.shiftTop
		Lighting.ColorShift_Bottom = sh.shiftBottom
		if atmo then
			atmo.Density = math.clamp(sh.atmoDensity + fogExtra, 0.16, 0.44)
			atmo.Offset = ((sh :: any).atmoOffset :: number?) or BSLLightingSetup.CONSTANTS.ATMO_OFFSET
			atmo.Color = sh.atmoColor
			atmo.Decay = sh.atmoDecay
			atmo.Glare = sh.atmoGlare
			atmo.Haze = sh.atmoHaze + altT * 0.6
		end
		if rays then rays.Intensity = sh.sunRays end
		if bloom then
			bloom.Intensity = sh.bloom
			bloom.Threshold = sh.bloomThreshold
		end
		if cc then
			cc.Brightness = ((sh :: any).ccBrightness :: number?) or BSLLightingSetup.CONSTANTS.CC_BRIGHTNESS
			cc.Contrast = sh.contrast
			cc.Saturation = sh.saturation
			cc.TintColor = sh.tint
		end
		if clouds then clouds.Color = sh.cloudColor end
	else
		local dayColor = Color3.fromRGB(224, 232, 246)
		local duskColor = Color3.fromRGB(252, 206, 214)
		local nightColor = Color3.fromRGB(78, 98, 152)
		if altT < 0.55 then
			local k = altT / 0.55
			Lighting.ClockTime = 14.6 + k * (17.75 - 14.6)
			Lighting.Brightness = 1.90 - k * 0.22
			Lighting.ExposureCompensation = -0.10 + k * 0.08
			Lighting.Ambient = Color3.fromRGB(70, 82, 110):Lerp(Color3.fromRGB(82, 68, 98), k)
			Lighting.OutdoorAmbient = Color3.fromRGB(110, 128, 165):Lerp(Color3.fromRGB(142, 120, 156), k)
			Lighting.ColorShift_Top = Color3.fromRGB(255, 242, 232):Lerp(Color3.fromRGB(255, 190, 178), k)
			Lighting.ColorShift_Bottom = Color3.fromRGB(115, 132, 172):Lerp(Color3.fromRGB(146, 158, 214), k)
			if atmo then
				atmo.Density = 0.22 + fogExtra
				atmo.Offset = 0.25
				atmo.Color = dayColor:Lerp(duskColor, k)
				atmo.Decay = Color3.fromRGB(165, 180, 205):Lerp(Color3.fromRGB(194, 134, 146), k)
				atmo.Glare = 0.15 + k * 0.20
				atmo.Haze = 1.40 + altT * 0.9
			end
			if clouds then clouds.Color = Color3.fromRGB(245, 238, 235):Lerp(Color3.fromRGB(255, 212, 218), k) end
			lanternMultiplier = 0.9 + k * 0.5
		else
			local k = (altT - 0.55) / 0.45
			Lighting.ClockTime = 17.75 + k * (22.6 - 17.75)
			Lighting.Brightness = 1.68 - k * 0.45
			Lighting.ExposureCompensation = -0.02 + k * 0.10
			Lighting.Ambient = Color3.fromRGB(82, 68, 98):Lerp(Color3.fromRGB(40, 52, 84), k)
			Lighting.OutdoorAmbient = Color3.fromRGB(142, 120, 156):Lerp(Color3.fromRGB(74, 96, 148), k)
			Lighting.ColorShift_Top = Color3.fromRGB(255, 190, 178):Lerp(Color3.fromRGB(136, 168, 228), k)
			Lighting.ColorShift_Bottom = Color3.fromRGB(146, 158, 214):Lerp(Color3.fromRGB(58, 80, 142), k)
			if atmo then
				atmo.Density = 0.22 + fogExtra
				atmo.Offset = 0.25
				atmo.Color = duskColor:Lerp(nightColor, k)
				atmo.Decay = Color3.fromRGB(194, 134, 146):Lerp(Color3.fromRGB(58, 86, 152), k)
				atmo.Glare = 0.35 * (1 - k * 0.7)
				atmo.Haze = 1.40 + altT * 0.9
			end
			if clouds then clouds.Color = Color3.fromRGB(255, 212, 218):Lerp(Color3.fromRGB(98, 120, 174), k) end
			lanternMultiplier = 1.4 + k * 0.9
		end
		if rays then rays.Intensity = 0.08 * (1 - math.max(0, altT - 0.65) * 2.2) end
		if bloom then
			bloom.Intensity = 0.22
			bloom.Threshold = 1.80
		end
		if cc then
			cc.Brightness = 0.02
			cc.Contrast = 0.08
			cc.Saturation = 0.12
			cc.TintColor = Color3.fromRGB(255, 250, 244):Lerp(Color3.fromRGB(224, 234, 255), altT)
		end
	end

	return lanternMultiplier
end

function BSLLightingSetup.applyDefaultBSL(quality01: number)
	local cfg = require(ReplicatedStorage:WaitForChild("ParkourConfig"))
	local defaultShader = cfg.SHADERS[1]
	return BSLLightingSetup.applyPreset(defaultShader, 0, quality01, cfg)
end

return BSLLightingSetup