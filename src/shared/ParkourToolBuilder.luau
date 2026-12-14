--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ParkourConfig = require(ReplicatedStorage:WaitForChild("ParkourConfig"))

local ToolBuilder = {}

local function attachPart(handle: BasePart, name: string, size: Vector3, offset: CFrame, color: Color3, mat: Enum.Material, glow: boolean?)
    local p = Instance.new("Part")
    p.Name = name
    p.Size = size
    p.Color = color
    p.Material = mat
    p.CanCollide = false
    p.CanQuery = false
    p.CanTouch = false
    p.CastShadow = false
    p.Massless = true
    p.CFrame = handle.CFrame * offset
    local weld = Instance.new("WeldConstraint")
    weld.Part0 = handle
    weld.Part1 = p
    weld.Parent = p
    if glow then
        local pl = Instance.new("PointLight")
        pl.Color = color
        pl.Brightness = 0.9
        pl.Range = 10
        pl.Shadows = false
        pl.Parent = p
    end
    p.Parent = handle
    return p
end

function ToolBuilder.createTool(itemId: string): Tool?
    local def = ParkourConfig.ITEMS[itemId]
    if not def then return nil end

    local tool = Instance.new("Tool")
    tool.Name = def.name
    tool.ToolTip = def.name .. " (" .. def.rarity .. ")"
    tool.CanBeDropped = false
    tool.RequiresHandle = true
    tool:SetAttribute("ItemId", def.id)
    tool:SetAttribute("ItemKind", def.kind)

    local handle = Instance.new("Part")
    handle.Name = "Handle"
    handle.CanCollide = false
    handle.CanQuery = false
    handle.CanTouch = false
    handle.CastShadow = false
    handle.Massless = true

    if def.kind == "Block" then
        handle.Size = Vector3.new(0.64, 0.64, 0.64)
        handle.Color = def.color
        handle.Material = (itemId == "packed_ice" or itemId == "void_crystal") and Enum.Material.Glass or Enum.Material.SmoothPlastic
        tool.Grip = CFrame.new(0.06, -0.14, -0.10) * CFrame.Angles(math.rad(-10), math.rad(28), 0)
        handle.Parent = tool

        -- Crisp pixel trim / accent cap (ribbon on gift, glow core on lantern/gold/aurora)
        if itemId == "gift_cube" then
            attachPart(handle, "RibbonX", Vector3.new(0.68, 0.68, 0.14), CFrame.new(), def.accent, Enum.Material.SmoothPlastic)
            attachPart(handle, "RibbonZ", Vector3.new(0.14, 0.68, 0.68), CFrame.new(), def.accent, Enum.Material.SmoothPlastic)
        elseif itemId == "lantern_hold" then
            attachPart(handle, "CoreGlow", Vector3.new(0.42, 0.46, 0.42), CFrame.new(), def.accent, Enum.Material.Neon, true)
            attachPart(handle, "Cap", Vector3.new(0.50, 0.12, 0.50), CFrame.new(0, 0.34, 0), def.color, Enum.Material.Metal)
        elseif def.glow then
            attachPart(handle, "InnerGlow", Vector3.new(0.44, 0.44, 0.44), CFrame.new(), def.accent, Enum.Material.Neon, true)
            handle.Transparency = 0.22
        else
            attachPart(handle, "TopHighlight", Vector3.new(0.66, 0.10, 0.66), CFrame.new(0, 0.28, 0), def.accent, Enum.Material.SmoothPlastic)
        end
    else
        -- Compact stepped voxel blade angled cleanly at bottom-right in First Person
        handle.Size = Vector3.new(0.12, 0.44, 0.12)
        handle.Color = Color3.fromRGB(92, 60, 36)
        handle.Material = Enum.Material.Wood
        tool.Grip = CFrame.new(0.02, -0.14, -0.05) * CFrame.Angles(math.rad(-22), math.rad(16), math.rad(10))
        handle.Parent = tool

        -- Pommel & Crossguard
        attachPart(handle, "Pommel", Vector3.new(0.18, 0.11, 0.18), CFrame.new(0, -0.25, 0), def.accent, Enum.Material.Metal)
        attachPart(handle, "Crossguard", Vector3.new(0.54, 0.11, 0.16), CFrame.new(0, 0.23, 0), def.accent, Enum.Material.Metal)

        -- Stepped voxel blade core + tip (SmoothPlastic with crisp metallic sheen instead of blown-out Neon)
        local bladeMat = Enum.Material.SmoothPlastic
        local bladeCore = attachPart(handle, "BladeCore", Vector3.new(0.13, 1.06, 0.08), CFrame.new(0, 0.80, 0), def.color, bladeMat, false)
        bladeCore.Reflectance = def.glow and 0.18 or 0.08
        attachPart(handle, "BladeEdge", Vector3.new(0.19, 0.94, 0.04), CFrame.new(0, 0.78, 0), def.accent, Enum.Material.SmoothPlastic)
        local bladeTip = attachPart(handle, "BladeTip", Vector3.new(0.10, 0.17, 0.07), CFrame.new(0, 1.40, 0), def.accent, bladeMat)
        bladeTip.Reflectance = def.glow and 0.18 or 0.08

        -- Subtle shimmering trail emitter on blade core (replaces giant Sparkles flares)
        local pe = Instance.new("ParticleEmitter")
        pe.Color = ColorSequence.new(def.accent)
        pe.Size = NumberSequence.new(0.07, 0)
        pe.Rate = 5
        pe.Speed = NumberRange.new(0.5, 1.2)
        pe.Lifetime = NumberRange.new(0.35, 0.65)
        pe.LightEmission = 0.25
        pe.Parent = bladeCore
    end

    return tool
end

function ToolBuilder.createViewmodelItem(itemId: string): Model?
    local def = ParkourConfig.ITEMS[itemId]
    if not def then return nil end

    local model = Instance.new("Model")
    model.Name = "VM_" .. def.id
    model:SetAttribute("ItemId", def.id)
    model:SetAttribute("ItemKind", def.kind)

    local handle = Instance.new("Part")
    handle.Name = "Handle"
    handle.Anchored = true
    handle.CanCollide = false
    handle.CanQuery = false
    handle.CanTouch = false
    handle.CastShadow = false
    handle.Massless = true

    if def.kind == "Block" then
        handle.Size = Vector3.new(0.42, 0.42, 0.42)
        handle.Color = def.color
        handle.Material = (itemId == "packed_ice" or itemId == "void_crystal") and Enum.Material.Glass or Enum.Material.SmoothPlastic
        handle.Parent = model
        model.PrimaryPart = handle

        if itemId == "gift_cube" then
            attachPart(handle, "RibbonX", Vector3.new(0.45, 0.45, 0.09), CFrame.new(), def.accent, Enum.Material.SmoothPlastic)
            attachPart(handle, "RibbonZ", Vector3.new(0.09, 0.45, 0.45), CFrame.new(), def.accent, Enum.Material.SmoothPlastic)
        elseif itemId == "lantern_hold" then
            attachPart(handle, "CoreGlow", Vector3.new(0.28, 0.30, 0.28), CFrame.new(), def.accent, Enum.Material.Neon, false)
            attachPart(handle, "Cap", Vector3.new(0.33, 0.08, 0.33), CFrame.new(0, 0.22, 0), def.color, Enum.Material.Metal)
        elseif def.glow then
            attachPart(handle, "InnerGlow", Vector3.new(0.29, 0.29, 0.29), CFrame.new(), def.accent, Enum.Material.Neon, false)
            handle.Transparency = 0.22
        else
            attachPart(handle, "TopHighlight", Vector3.new(0.44, 0.07, 0.44), CFrame.new(0, 0.18, 0), def.accent, Enum.Material.SmoothPlastic)
        end
    else
        handle.Size = Vector3.new(0.08, 0.28, 0.08)
        handle.Color = Color3.fromRGB(92, 60, 36)
        handle.Material = Enum.Material.Wood
        handle.Parent = model
        model.PrimaryPart = handle

        attachPart(handle, "Pommel", Vector3.new(0.12, 0.07, 0.12), CFrame.new(0, -0.16, 0), def.accent, Enum.Material.Metal)
        attachPart(handle, "Crossguard", Vector3.new(0.34, 0.07, 0.11), CFrame.new(0, 0.15, 0), def.accent, Enum.Material.Metal)

        local bladeMat = Enum.Material.SmoothPlastic
        local bladeCore = attachPart(handle, "BladeCore", Vector3.new(0.09, 0.68, 0.05), CFrame.new(0, 0.52, 0), def.color, bladeMat, false)
        bladeCore.Reflectance = def.glow and 0.18 or 0.08
        attachPart(handle, "BladeEdge", Vector3.new(0.13, 0.60, 0.03), CFrame.new(0, 0.50, 0), def.accent, Enum.Material.SmoothPlastic)
        local bladeTip = attachPart(handle, "BladeTip", Vector3.new(0.07, 0.11, 0.05), CFrame.new(0, 0.90, 0), def.accent, bladeMat)
        bladeTip.Reflectance = def.glow and 0.18 or 0.08

        local pe = Instance.new("ParticleEmitter")
        pe.Color = ColorSequence.new(def.accent)
        pe.Size = NumberSequence.new(0.05, 0)
        pe.Rate = 4
        pe.Speed = NumberRange.new(0.4, 0.9)
        pe.Lifetime = NumberRange.new(0.3, 0.55)
        pe.LightEmission = 0.25
        pe.Parent = bladeCore
    end

    return model
end

return ToolBuilder
