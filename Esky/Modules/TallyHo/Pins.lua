local _, Esky = ... Esky:AddFile("TallyHo", function(...) -- Tally Ho: red X's and the circuit, on the world map and the minimap.
--
-- World map: plain textures and lines on the map canvas, placed by the X's
-- 0-1 map position, redrawn when the map changes or zooms.
-- Minimap: textures around the minimap's centre, placed by world yards from
-- you, ten times a second while there's anything nearby to draw. Works with
-- the rotating minimap too.

local ADDON, ns = ...

local X_TEX = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_7"   -- the red cross
local STAR_TEX = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1" -- next stop
local WORLD_X, MINI_X, MINI_STAR = 10, 10, 14
local ROUTE_R, ROUTE_G, ROUTE_B = 1, 0.82, 0.1
local ARRIVED = 25 -- yards: close enough to a stop to count as there

-------------------------------------------------------------------------------
-- World map
-------------------------------------------------------------------------------

local overlay, canvas
local xPool, linePool, numPool = {}, {}, {}

local function Canvas()
    if not WorldMapFrame then return nil end
    if WorldMapFrame.GetCanvas then
        local ok, c = pcall(WorldMapFrame.GetCanvas, WorldMapFrame)
        if ok and c then return c end
    end
    return WorldMapFrame.ScrollContainer and WorldMapFrame.ScrollContainer.Child
end

local function CanvasScale()
    if WorldMapFrame.GetCanvasScale then
        local ok, s = pcall(WorldMapFrame.GetCanvasScale, WorldMapFrame)
        if ok and s and s > 0 then return s end
    end
    return 1
end

local function Get(pool, i, make)
    local o = pool[i]
    if not o then
        o = make()
        pool[i] = o
    end
    return o
end

local function HideFrom(pool, i)
    for j = i, #pool do pool[j]:Hide() end
end

function ns.RefreshWorld()
    if not (overlay and WorldMapFrame and WorldMapFrame:IsShown() and ns.db) then return end
    local mapID = WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
    local w, h = canvas:GetWidth(), canvas:GetHeight()
    local inv = 1 / CanvasScale()
    local nx, nl, nn = 0, 0, 0

    if mapID and ns.db.showWorld then
        for _, s in ipairs(ns.db.spots[mapID] or {}) do
            if ns.IsHunted(s.mob) then
                nx = nx + 1
                local t = Get(xPool, nx, function()
                    local tex = overlay:CreateTexture(nil, "OVERLAY")
                    tex:SetTexture(X_TEX)
                    return tex
                end)
                t:SetSize(WORLD_X * inv, WORLD_X * inv)
                t:ClearAllPoints()
                t:SetPoint("CENTER", canvas, "TOPLEFT", s.x * w, -s.y * h)
                t:Show()
            end
        end
    end

    local route = mapID and ns.db.showRoute and ns.db.routes[mapID]
    if route and overlay.CreateLine and #route.stops > 1 then
        local st = route.stops
        for i = 1, #st do
            local a, b = st[i], st[i % #st + 1]
            nl = nl + 1
            local l = Get(linePool, nl, function()
                local line = overlay:CreateLine(nil, "ARTWORK")
                line:SetColorTexture(ROUTE_R, ROUTE_G, ROUTE_B, 0.85)
                return line
            end)
            l:SetThickness(2.5 * inv)
            l:SetStartPoint("TOPLEFT", canvas, a.x * w, -a.y * h)
            l:SetEndPoint("TOPLEFT", canvas, b.x * w, -b.y * h)
            l:Show()
            nn = nn + 1
            local fs = Get(numPool, nn, function()
                local holder = CreateFrame("Frame", nil, overlay)
                holder:SetSize(20, 12)
                holder.text = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                holder.text:SetPoint("CENTER")
                holder.text:SetTextColor(ROUTE_R, ROUTE_G, ROUTE_B)
                holder.text:SetShadowOffset(1, -1)
                return holder
            end)
            fs:SetScale(inv)
            fs:ClearAllPoints()
            -- a scaled frame's offsets are in its own scale, so divide them back out
            fs:SetPoint("BOTTOM", canvas, "TOPLEFT", a.x * w / inv, -a.y * h / inv + 5)
            fs.text:SetText(i)
            fs:Show()
        end
    end

    HideFrom(xPool, nx + 1)
    HideFrom(linePool, nl + 1)
    HideFrom(numPool, nn + 1)
end

local function InitWorld()
    canvas = Canvas()
    if not canvas then return end
    overlay = CreateFrame("Frame", nil, canvas)
    overlay:SetAllPoints(canvas)
    overlay:SetFrameLevel((canvas:GetFrameLevel() or 1) + 2000)
    local function Refresh() ns.RefreshWorld() end
    WorldMapFrame:HookScript("OnShow", Refresh)
    for _, m in ipairs({ "OnMapChanged", "OnCanvasScaleChanged", "OnCanvasSizeChanged" }) do
        if WorldMapFrame[m] then hooksecurefunc(WorldMapFrame, m, Refresh) end
    end
    ns.RefreshWorld()
end

-------------------------------------------------------------------------------
-- Minimap
-------------------------------------------------------------------------------

local mini, star
local miniPool = {}

-- Yards from the minimap's centre to its edge.
local OUTDOOR = { [0] = 466 + 2 / 3, 400, 333 + 1 / 3, 266 + 2 / 3, 200, 133 + 1 / 3 }
local INDOOR = { [0] = 300, 240, 180, 120, 80, 50 }
local function MinimapRadius()
    if Minimap.GetViewRadius then
        local ok, r = pcall(Minimap.GetViewRadius, Minimap)
        if ok and ns.Plain(r) and r > 0 then return r end
    end
    local zoom = Minimap:GetZoom() or 0
    local indoors = IsIndoors and IsIndoors()
    return ((indoors and INDOOR or OUTDOOR)[zoom] or 466) / 2
end

local function Rotation()
    if GetCVar and GetCVar("rotateMinimap") == "1" and GetPlayerFacing then
        local f = GetPlayerFacing()
        if ns.Plain(f) then return f end
    end
    return nil
end

-- World offset (yards north / east of you) to minimap pixels.
local function ToMini(north, east, facing, pxPerYard)
    local sx, sy = east, north
    if facing then
        local c, s = math.cos(facing), math.sin(facing)
        sx, sy = east * c + north * s, -east * s + north * c
    end
    return sx * pxPerYard, sy * pxPerYard
end

ns.miniStatus = "not started"

local function UpdateMini()
    local n = 0
    local db = ns.db
    star:Hide()
    local mapID, px, py
    if db then mapID, px, py = ns.PlayerPos() end
    if not mapID then
        HideFrom(miniPool, 1)
        ns.miniStatus = "no map position (indoors, instance, or the game won't say)"
        return
    end
    ns.LearnMapSize()
    local mw, mh = ns.MapSize(mapID)
    if not mw then
        HideFrom(miniPool, 1)
        ns.miniStatus = "map size unknown yet: walk about a bit and it learns it"
        return
    end
    local radiusYd = MinimapRadius()
    local half = Minimap:GetWidth() / 2
    local ppy = half / radiusYd
    local facing = Rotation()
    local edge = half - 4
    local near = 0

    if db.showMini then
        for _, s in ipairs(db.spots[mapID] or {}) do
            if ns.IsHunted(s.mob) then
                -- yards from you: east and north (map y grows southwards)
                local east, north = (s.x - px) * mw, (py - s.y) * mh
                if north * north + east * east < radiusYd * radiusYd then
                    near = near + 1
                    local x, y = ToMini(north, east, facing, ppy)
                    if x * x + y * y <= edge * edge then
                        n = n + 1
                        local t = Get(miniPool, n, function()
                            local tex = mini:CreateTexture(nil, "OVERLAY")
                            tex:SetTexture(X_TEX)
                            tex:SetSize(MINI_X, MINI_X)
                            return tex
                        end)
                        t:ClearAllPoints()
                        t:SetPoint("CENTER", Minimap, "CENTER", x, y)
                        t:Show()
                    end
                end
            end
        end
    end
    HideFrom(miniPool, n + 1)
    ns.miniStatus = string.format("drawing %d X's (%d within %d yards), map %dx%d yards", n, near,
        math.floor(radiusYd + 0.5), math.floor(mw + 0.5), math.floor(mh + 0.5))

    -- Next stop on the circuit: a star, stuck to the rim when it's off the map.
    local rn = ns.routeNext
    local route = rn and db.showRoute and rn.map == mapID and db.routes[mapID]
    if route and route.stops[rn.i] then
        local stop = route.stops[rn.i]
        local east, north = (stop.x - px) * mw, (py - stop.y) * mh
        local dist = math.sqrt(north * north + east * east)
        if dist < ARRIVED then
            rn.i = rn.i % #route.stops + 1
        else
            local x, y = ToMini(north, east, facing, ppy)
            local r = math.sqrt(x * x + y * y)
            if r > edge then x, y = x / r * edge, y / r * edge end
            star:ClearAllPoints()
            star:SetPoint("CENTER", Minimap, "CENTER", x, y)
            star.label:SetText(rn.i)
            star:Show()
        end
    end
end

local function InitMini()
    if not Minimap then return end
    mini = CreateFrame("Frame", nil, Minimap)
    mini:SetAllPoints(Minimap)
    mini:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 5)
    star = CreateFrame("Frame", nil, mini)
    star:SetSize(MINI_STAR, MINI_STAR)
    star:SetFrameLevel(mini:GetFrameLevel() + 2)
    local tex = star:CreateTexture(nil, "OVERLAY")
    tex:SetAllPoints()
    tex:SetTexture(STAR_TEX)
    star.label = star:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    star.label:SetPoint("BOTTOM", star, "TOP", 0, -1)
    star:Hide()

    local acc = 0
    mini:SetScript("OnUpdate", function(_, elapsed)
        acc = acc + elapsed
        if acc < 0.1 then return end
        acc = 0
        UpdateMini()
    end)
end

-- When you're on a circuit and the map knows where you are, pick the stop
-- nearest you as the next one (used after a reload).
local function ResumeRoute()
    if ns.routeNext then return end
    local mapID, px, py = ns.PlayerPos()
    local route = mapID and ns.db.routes[mapID]
    if not route or #route.stops == 0 then return end
    local best, bestD = 1, math.huge
    for i, st in ipairs(route.stops) do
        local dx, dy = st.x - px, st.y - py
        local d = dx * dx + dy * dy
        if d < bestD then best, bestD = i, d end
    end
    ns.routeNext = { map = mapID, i = best }
end

-------------------------------------------------------------------------------

function ns.RefreshPins()
    if ns.pinsReady and not overlay then InitWorld() end
    ns.RefreshWorld()
    if ns.db and ns.db.showRoute and not ns.routeNext then ResumeRoute() end
end

function ns.OnNewSpot()
    ns.RefreshWorld()
end

function ns.InitPins()
    if ns.pinsReady then return end
    ns.pinsReady = true
    InitWorld()
    InitMini()
    ResumeRoute()
end
end)
