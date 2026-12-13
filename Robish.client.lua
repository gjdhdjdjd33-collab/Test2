-- Robish 1.0: LocalScript for StarterPlayer/StarterPlayerScripts.
-- No external libraries. Standard R6/R15, Humanoid, Tool and VehicleSeat.
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local Run = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")
local player = Players.LocalPlayer
assert(player, "Robish must run as a LocalScript")
local playerGui = player:WaitForChild("PlayerGui")
local previous = playerGui:FindFirstChild("Robish")
if previous then
    local shutdown = previous:FindFirstChild("Shutdown")
    if shutdown then shutdown:Fire() else previous:Destroy() end
end
-- Game-specific integration: nil selects Roblox defaults.
-- ResolveAimPart(character, name) -> BasePart?
-- GetMuzzle(tool) -> Vector3?; Fire(tool) -> (); StopFire(tool) -> ()
local Adapter = {ResolveAimPart = nil, GetMuzzle = nil, Fire = nil, StopFire = nil}
local config = {
    Esp = false, Names = true, Health = true, Distance = true,
    Chams = true, ThroughWalls = true, EspDistance = 400, Color = 1,
    Tracers = false, TraceLife = 0.35, Redux = false,
    Aim = false, Assist = true, Hold = true, ShowFov = true,
    Fov = 120, AimDistance = 250, Walls = true, Teams = true,
    Strength = 9, Head = true, AutoFire = false, FireInterval = 0.15,
    SpeedOn = false, Speed = 24, JumpOn = false, Jump = 65,
    CarOn = false, CarSpeed = 100, MetersPerStud = 0.28,
}
local colors = {
    Color3.fromRGB(143, 111, 255), Color3.fromRGB(66, 182, 255),
    Color3.fromRGB(255, 108, 174), Color3.fromRGB(81, 234, 173), Color3.fromRGB(255, 193, 81),
}
local palette = {"Фиолетовый", "Голубой", "Розовый", "Мятный", "Золотой"}
local accent = colors[1]
local alive = true
local connections, visuals, toolConnections, traceParts = {}, {}, {}, {}
local activeTool, firingTool, savedHumanoid, savedSeat
local rightHeld, dragging, sliding = false, nil, nil
local frameTick, lastFire = 0, -math.huge
local cleanup
local function connect(signal, callback, bucket)
    local c = signal:Connect(callback)
    table.insert(bucket or connections, c)
    return c
end
local function disconnectAll(bucket)
    for _, c in ipairs(bucket) do c:Disconnect() end
    table.clear(bucket)
end
local function make(class, props, parent)
    local obj = Instance.new(class)
    for k, v in pairs(props or {}) do obj[k] = v end
    obj.Parent = parent
    return obj
end
local function corner(obj, radius)
    make("UICorner", {CornerRadius = UDim.new(0, radius or 10)}, obj)
end
local function stroke(obj, color, thickness)
    return make("UIStroke", {Color = color or Color3.fromRGB(66, 66, 105),
        Thickness = thickness or 1, Transparency = 0.25}, obj)
end
local function text(parent, value, size, pos, dimensions)
    return make("TextLabel", {BackgroundTransparency = 1, Text = value,
        Font = Enum.Font.Gotham, TextSize = size or 14,
        TextColor3 = Color3.fromRGB(228, 230, 249), TextXAlignment = Enum.TextXAlignment.Left,
        Position = pos or UDim2.new(), Size = dimensions or UDim2.new(1, 0, 1, 0)}, parent)
end
local gui = make("ScreenGui", {Name = "Robish", ResetOnSpawn = false,
    IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 80}, playerGui)
local shutdown = make("BindableEvent", {Name = "Shutdown"}, gui)
local effects = make("Folder", {Name = "RobishLocalEffects"}, Workspace)
local window = make("Frame", {Name = "Window", Size = UDim2.fromOffset(590, 490),
    Position = UDim2.fromOffset(90, 90), BackgroundColor3 = Color3.fromRGB(17, 19, 34),
    ClipsDescendants = true}, gui)
corner(window, 16); stroke(window, Color3.fromRGB(103, 91, 187))
local header = make("Frame", {Size = UDim2.new(1, 0, 0, 62),
    BackgroundColor3 = Color3.fromRGB(53, 65, 143), Active = true}, window)
make("UIGradient", {Color = ColorSequence.new(Color3.fromRGB(40, 100, 177),
    Color3.fromRGB(112, 62, 175)), Rotation = 15}, header)
text(header, "Robish", 24, UDim2.fromOffset(20, 7), UDim2.new(1, -130, 0, 29)).Font = Enum.Font.GothamBold
text(header, "ESP  /  AIM  /  MISC", 10, UDim2.fromOffset(21, 37), UDim2.new(1, -130, 0, 16))
local function headerButton(label, offset)
    local b = make("TextButton", {Text = label, Font = Enum.Font.GothamBold,
        TextSize = 21, TextColor3 = Color3.new(1, 1, 1),
        BackgroundColor3 = Color3.fromRGB(46, 37, 91), BackgroundTransparency = 0.2,
        Size = UDim2.fromOffset(32, 32), Position = UDim2.new(1, offset, 0, 14)}, header)
    corner(b, 9); return b
end
local minimize, close = headerButton("−", -86), headerButton("×", -45)
local bubble = make("TextButton", {Name = "Restore", Visible = false,
    Text = "R", Font = Enum.Font.GothamBold, TextSize = 25,
    TextColor3 = Color3.new(1, 1, 1), BackgroundColor3 = accent,
    Size = UDim2.fromOffset(58, 58), Position = UDim2.fromOffset(28, 180)}, gui)
corner(bubble, 100); stroke(bubble, Color3.fromRGB(149, 190, 255), 2)
make("UIGradient", {Color = ColorSequence.new(Color3.fromRGB(65, 145, 245), accent), Rotation = 45}, bubble)
local tabs = make("Frame", {BackgroundTransparency = 1,
    Position = UDim2.fromOffset(14, 75), Size = UDim2.new(1, -28, 0, 36)}, window)
make("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8)}, tabs)
local body = make("Frame", {BackgroundTransparency = 1,
    Position = UDim2.fromOffset(14, 123), Size = UDim2.new(1, -28, 1, -158)}, window)
local footer = text(window, "RightShift — меню  •  ПКМ — Aim", 11,
    UDim2.new(0, 18, 1, -26), UDim2.new(1, -52, 0, 18))
footer.TextColor3 = Color3.fromRGB(148, 151, 185)
local grip = make("TextButton", {Text = "◢", TextSize = 22, Font = Enum.Font.Gotham,
    TextColor3 = accent, BackgroundTransparency = 1, Size = UDim2.fromOffset(28, 28),
    Position = UDim2.new(1, -30, 1, -30)}, window)
local pages, tabButtons = {}, {}
local function page(name)
    local p = make("ScrollingFrame", {Name = name, BackgroundTransparency = 1,
        BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3,
        ScrollBarImageColor3 = accent, Visible = false}, body)
    make("UIPadding", {PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8)}, p)
    make("UIListLayout", {Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder}, p)
    local b = make("TextButton", {Text = name, Font = Enum.Font.GothamBold, TextSize = 13,
        TextColor3 = Color3.new(1, 1, 1), BackgroundColor3 = Color3.fromRGB(34, 37, 60),
        Size = UDim2.new(0.25, -6, 1, 0)}, tabs)
    corner(b, 9); pages[name] = p; tabButtons[name] = b
    connect(b.Activated, function()
        for k, panel in pairs(pages) do
            panel.Visible = k == name
            tabButtons[k].BackgroundColor3 = k == name and accent or Color3.fromRGB(34, 37, 60)
        end
    end)
    return p
end
local esp, aim, misc, settings = page("ESP"), page("Aim"), page("Misc"), page("Настройки")
pages.ESP.Visible = true; tabButtons.ESP.BackgroundColor3 = accent
local order = 0
local function row(parent, height)
    order = order + 1
    local r = make("Frame", {BackgroundColor3 = Color3.fromRGB(27, 30, 49),
        Size = UDim2.new(1, 0, 0, height or 46), LayoutOrder = order}, parent)
    corner(r, 9); return r
end
local function note(parent, label)
    local r = row(parent, 56)
    local t = text(r, label, 11, UDim2.fromOffset(12, 6), UDim2.new(1, -24, 1, -12))
    t.TextWrapped = true; t.TextColor3 = Color3.fromRGB(161, 169, 203)
end
local function toggle(parent, label, key, callback)
    local r = row(parent)
    text(r, label, 13, UDim2.fromOffset(12, 0), UDim2.new(1, -84, 1, 0))
    local b = make("TextButton", {Text = "", AutoButtonColor = false,
        Size = UDim2.fromOffset(44, 24), Position = UDim2.new(1, -58, 0.5, -12)}, r)
    corner(b, 20)
    local knob = make("Frame", {Size = UDim2.fromOffset(18, 18),
        BackgroundColor3 = Color3.fromRGB(242, 242, 255)}, b)
    corner(knob, 20)
    local function redraw()
        b.BackgroundColor3 = config[key] and accent or Color3.fromRGB(62, 65, 87)
        knob.Position = UDim2.fromOffset(config[key] and 23 or 3, 3)
    end
    connect(b.Activated, function()
        config[key] = not config[key]; redraw()
        if callback then callback(config[key]) end
    end)
    redraw()
end
local function slider(parent, label, key, low, high, step, unit)
    local r = row(parent, 65)
    text(r, label, 13, UDim2.fromOffset(12, 4), UDim2.new(1, -110, 0, 26))
    local value = text(r, "", 12, UDim2.new(1, -100, 0, 4), UDim2.fromOffset(86, 26))
    value.TextXAlignment = Enum.TextXAlignment.Right
    local track = make("TextButton", {Text = "", AutoButtonColor = false,
        BackgroundColor3 = Color3.fromRGB(56, 59, 85),
        Position = UDim2.new(0, 14, 0, 43), Size = UDim2.new(1, -28, 0, 6)}, r)
    corner(track, 5)
    local fill = make("Frame", {BackgroundColor3 = accent, BorderSizePixel = 0}, track)
    corner(fill, 5)
    local dot = make("Frame", {AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.fromOffset(14, 14), BackgroundColor3 = Color3.fromRGB(225, 222, 255)}, track)
    corner(dot, 20)
    local hit = make("TextButton", {Text = "", BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 26), Position = UDim2.fromOffset(0, -10), ZIndex = 5}, track)
    local function redraw()
        local fraction = (config[key] - low) / (high - low)
        fill.Size = UDim2.new(fraction, 0, 1, 0); dot.Position = UDim2.new(fraction, 0, 0.5, 0)
        value.Text = string.format(step < 1 and "%.2f%s" or "%.0f%s", config[key], unit or "")
    end
    local function update(x)
        local f = math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
        config[key] = math.clamp(low + math.floor(f * (high - low) / step + 0.5) * step, low, high)
        redraw()
    end
    connect(hit.InputBegan, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            sliding = {input = input, update = update}; update(input.Position.X)
        end
    end)
    redraw()
end
local function button(parent, label, action)
    local r = row(parent)
    local b = make("TextButton", {Text = label, TextSize = 13, Font = Enum.Font.GothamMedium,
        TextColor3 = Color3.fromRGB(225, 225, 250), BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1)}, r)
    connect(b.Activated, action)
    return b
end

toggle(esp, "Включить ESP", "Esp")
toggle(esp, "Имена игроков", "Names")
toggle(esp, "Здоровье: HP и шкала", "Health")
toggle(esp, "Расстояние в метрах", "Distance")
slider(esp, "Дальность ESP", "EspDistance", 10, 1500, 10, " м")
toggle(esp, "Чамсы: подсветка персонажей", "Chams")
toggle(esp, "Чамсы сквозь стены", "ThroughWalls")
local colorButton
colorButton = button(esp, "Цвет чамсов: " .. palette[config.Color], function()
    config.Color = config.Color % #colors + 1
    colorButton.Text = "Цвет чамсов: " .. palette[config.Color]
end)
toggle(esp, "Прогноз луча выстрела", "Tracers")
slider(esp, "Длительность луча", "TraceLife", 0.1, 1.5, 0.05, " с")
note(esp, "Луч — прогноз от ствола к прицелу. Реальные пули игры подключаются через событие Robish.Shot.")
toggle(esp, "Redux: холодный свет и контраст", "Redux")
toggle(aim, "Включить Aim", "Aim")
toggle(aim, "Aim Assist: плавное наведение", "Assist")
toggle(aim, "Наводить только при удержании ПКМ", "Hold")
toggle(aim, "Показывать круг FOV", "ShowFov")
slider(aim, "Радиус FOV", "Fov", 20, 450, 5, " px")
slider(aim, "Дальность наведения", "AimDistance", 10, 1000, 10, " м")
toggle(aim, "Игнорировать цели за стенами", "Walls")
toggle(aim, "Игнорировать союзников", "Teams")
toggle(aim, "Целиться в голову (выкл: корпус)", "Head")
slider(aim, "Жёсткость наведения", "Strength", 1, 30, 1, "")
toggle(aim, "Автострельба при наведении", "AutoFire")
slider(aim, "Интервал автострельбы", "FireInterval", 0.05, 0.6, 0.01, " с")
note(aim, "При открытом меню Aim на паузе. Автострельба: Tool:Activate(); нестандартное оружие требует адаптера.")
toggle(misc, "Изменять скорость персонажа", "SpeedOn")
slider(misc, "Скорость ходьбы", "Speed", 8, 120, 1, "")
toggle(misc, "Изменять силу прыжка", "JumpOn")
slider(misc, "Сила прыжка", "Jump", 20, 180, 1, "")
toggle(misc, "Изменять скорость VehicleSeat", "CarOn")
slider(misc, "VehicleSeat.MaxSpeed", "CarSpeed", 20, 350, 5, "")
note(misc, "Настройки движения локальные: сервер может их вернуть. Машины на собственной физике требуют отдельного адаптера.")
slider(settings, "Метров в одном stud", "MetersPerStud", 0.1, 1, 0.01, "")
note(settings, "Окно: тащи верхнюю панель. Размер: нижний правый угол. Свернуть: «−»; открыть: круг R или RightShift.")
note(settings, "Все основные функции изначально выключены. Закрытие «×» удаляет Robish и восстанавливает изменённые свойства.")
button(settings, "Выгрузить Robish", function() if cleanup then cleanup() end end)
local fovCircle = make("Frame", {Name = "Fov", BackgroundTransparency = 1,
    AnchorPoint = Vector2.new(0.5, 0.5), Visible = false}, gui)
corner(fovCircle, 10000); stroke(fovCircle, accent, 1.5)
local function setOpen(open)
    window.Visible = open; bubble.Visible = not open
    sliding = nil; dragging = nil
end
connect(minimize.Activated, function() setOpen(false) end)
connect(bubble.Activated, function()
    if not bubble:GetAttribute("Dragged") then setOpen(true) end
end)
connect(close.Activated, function() if cleanup then cleanup() end end)
local function viewport()
    local c = Workspace.CurrentCamera
    return c and c.ViewportSize or Vector2.new(1280, 720)
end
local function clampWindow()
    local v = viewport()
    local w = math.min(window.Size.X.Offset, math.max(260, v.X - 12))
    local h = math.min(window.Size.Y.Offset, math.max(230, v.Y - 12))
    window.Size = UDim2.fromOffset(w, h)
    window.Position = UDim2.fromOffset(math.clamp(window.Position.X.Offset, 0, math.max(0, v.X - w)),
        math.clamp(window.Position.Y.Offset, 0, math.max(0, v.Y - h)))
    bubble.Position = UDim2.fromOffset(math.clamp(bubble.Position.X.Offset, 0, math.max(0, v.X - 58)),
        math.clamp(bubble.Position.Y.Offset, 0, math.max(0, v.Y - 58)))
end
local function draggable(handle, object, resize)
    connect(handle.InputBegan, function(input)
        if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
        object:SetAttribute("Dragged", false)
        dragging = {input = input, object = object, start = Vector2.new(input.Position.X, input.Position.Y),
            position = object.Position, size = object.Size, resize = resize}
    end)
end
draggable(header, window, false); draggable(bubble, bubble, false); draggable(grip, window, true)
connect(UIS.InputChanged, function(input)
    local mouse = input.UserInputType == Enum.UserInputType.MouseMovement
    if sliding and (mouse or input == sliding.input) then sliding.update(input.Position.X) end
    if dragging and (mouse or input == dragging.input) then
        local d = dragging
        local delta = Vector2.new(input.Position.X, input.Position.Y) - d.start
        if delta.Magnitude > 6 then d.object:SetAttribute("Dragged", true) end
        if d.resize then
            local v = viewport()
            d.object.Size = UDim2.fromOffset(math.clamp(d.size.X.Offset + delta.X, math.min(390, v.X - 12), math.max(390, v.X - 12)),
                math.clamp(d.size.Y.Offset + delta.Y, math.min(290, v.Y - 12), math.max(290, v.Y - 12)))
        else
            d.object.Position = UDim2.fromOffset(d.position.X.Offset + delta.X, d.position.Y.Offset + delta.Y)
        end
        clampWindow()
    end
end)
connect(UIS.InputBegan, function(input, processed)
    if input.KeyCode == Enum.KeyCode.RightShift and not processed then setOpen(not window.Visible) end
    if input.UserInputType == Enum.UserInputType.MouseButton2 and not processed then rightHeld = true end
end)
connect(UIS.InputEnded, function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then rightHeld = false end
    if sliding and (input == sliding.input or input.UserInputType == Enum.UserInputType.MouseButton1) then sliding = nil end
    if dragging and (input == dragging.input or input.UserInputType == Enum.UserInputType.MouseButton1) then dragging = nil end
end)
connect(UIS.WindowFocusReleased, function() rightHeld = false; dragging = nil; sliding = nil end)
clampWindow()
local function humanoid(character) return character and character:FindFirstChildOfClass("Humanoid") end
local function root(character) return character and (character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart) end
local function isAlly(p)
    return not player.Neutral and not p.Neutral and player.Team ~= nil and player.Team == p.Team
end
local function distanceMeters(position)
    local localRoot = root(player.Character)
    local c = Workspace.CurrentCamera
    local origin = localRoot and localRoot.Position or (c and c.CFrame.Position)
    return origin and (position - origin).Magnitude * config.MetersPerStud or math.huge
end
local function clearVisual(p)
    local v = visuals[p]
    if v then v.highlight:Destroy(); v.billboard:Destroy(); visuals[p] = nil end
end
local function getVisual(p, character, part)
    local v = visuals[p]
    if v and v.character == character and v.billboard.Adornee == part then return v end
    clearVisual(p)
    local highlight = make("Highlight", {Name = "RobishChams", Adornee = character,
        FillTransparency = 0.55, OutlineTransparency = 0.05, Enabled = false}, effects)
    local billboard = make("BillboardGui", {Name = "RobishLabel", Adornee = part,
        Size = UDim2.fromOffset(200, 66), StudsOffsetWorldSpace = Vector3.new(0, 2.7, 0),
        AlwaysOnTop = true, Enabled = false}, gui)
    local label = text(billboard, "", 12, UDim2.new(), UDim2.new(1, 0, 0, 50))
    label.TextXAlignment = Enum.TextXAlignment.Center; label.TextStrokeTransparency = 0.3
    local bar = make("Frame", {Size = UDim2.fromOffset(110, 5), Position = UDim2.new(0.5, -55, 0, 53),
        BackgroundColor3 = Color3.fromRGB(51, 35, 54), BorderSizePixel = 0}, billboard)
    corner(bar, 3)
    local healthFill = make("Frame", {Size = UDim2.fromScale(1, 1), BorderSizePixel = 0,
        BackgroundColor3 = Color3.fromRGB(90, 230, 145)}, bar)
    corner(healthFill, 3)
    v = {character = character, highlight = highlight, billboard = billboard, label = label, bar = bar, fill = healthFill}
    visuals[p] = v; return v
end
local function updateEsp()
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= player then
            local ch = p.Character
            local h, part = humanoid(ch), ch and (ch:FindFirstChild("Head") or root(ch))
            if config.Esp and h and h.Health > 0 and part then
                local dist = distanceMeters(part.Position)
                if dist <= config.EspDistance then
                    local v = getVisual(p, ch, part)
                    v.highlight.Enabled = config.Chams
                    v.highlight.FillColor = colors[config.Color]; v.highlight.OutlineColor = colors[config.Color]
                    v.highlight.DepthMode = config.ThroughWalls and Enum.HighlightDepthMode.AlwaysOnTop or Enum.HighlightDepthMode.Occluded
                    v.billboard.Enabled = config.Names or config.Health or config.Distance
                    v.billboard.AlwaysOnTop = config.ThroughWalls
                    local lines = {}
                    if config.Names then table.insert(lines, p.DisplayName) end
                    if config.Health then table.insert(lines, string.format("HP %.0f / %.0f", h.Health, h.MaxHealth)) end
                    if config.Distance then table.insert(lines, string.format("%.0f м", dist)) end
                    v.label.Text = table.concat(lines, "\n")
                    local ratio = math.clamp(h.Health / math.max(1, h.MaxHealth), 0, 1)
                    v.bar.Visible = config.Health; v.fill.Size = UDim2.fromScale(ratio, 1)
                    v.fill.BackgroundColor3 = Color3.fromHSV(ratio / 3, 0.7, 1)
                else clearVisual(p) end
            else clearVisual(p) end
        end
    end
end
connect(Players.PlayerRemoving, clearVisual)
local function rayParams()
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local excluded = {effects}
    if player.Character then table.insert(excluded, player.Character) end
    params.FilterDescendantsInstances = excluded; params.IgnoreWater = true
    return params
end
local function aimPart(character)
    local name = config.Head and "Head" or "HumanoidRootPart"
    if Adapter.ResolveAimPart then return Adapter.ResolveAimPart(character, name) end
    return character:FindFirstChild(name) or root(character)
end
local function target(camera)
    local center = camera.ViewportSize / 2
    local best, bestDistance = nil, config.Fov
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= player and not (config.Teams and isAlly(p)) then
            local ch = p.Character
            local h = humanoid(ch)
            if h and h.Health > 0 then
                local part = aimPart(ch)
                if part and distanceMeters(part.Position) <= config.AimDistance then
                    local screen, visible = camera:WorldToViewportPoint(part.Position)
                    local offset = (Vector2.new(screen.X, screen.Y) - center).Magnitude
                    if visible and screen.Z > 0 and offset < bestDistance then
                        local hit = config.Walls and Workspace:Raycast(camera.CFrame.Position,
                            part.Position - camera.CFrame.Position, rayParams()) or nil
                        if not hit or hit.Instance:IsDescendantOf(ch) then best = part; bestDistance = offset end
                    end
                end
            end
        end
    end
    return best
end
local function stopFire()
    if firingTool then
        local t = firingTool; firingTool = nil
        if t.Parent then
            if Adapter.StopFire then Adapter.StopFire(t) else t:Deactivate() end
        end
    end
end
local function trace(origin, finish)
    if not config.Tracers or not alive then return end
    if typeof(origin) ~= "Vector3" or typeof(finish) ~= "Vector3" then return end
    local length = (finish - origin).Magnitude
    if length < 0.01 or length > 50000 or length ~= length then return end
    local count = 0
    for _ in pairs(traceParts) do count = count + 1 end
    if count >= 64 then return end
    local part = make("Part", {Name = "RobishTrace", Anchored = true, CanCollide = false,
        CanTouch = false, CanQuery = false, CastShadow = false,
        Material = Enum.Material.Neon, Color = colors[config.Color],
        Size = Vector3.new(0.045, 0.045, length),
        CFrame = CFrame.lookAt(origin, finish) * CFrame.new(0, 0, -length / 2)}, effects)
    traceParts[part] = os.clock() + config.TraceLife
end
-- Exact shot endpoints can be supplied by the weapon's LocalScript:
-- PlayerGui.Robish.Shot:Fire(muzzleWorldPosition, actualHitWorldPosition)
local shotEvent = make("BindableEvent", {Name = "Shot"}, gui)
connect(shotEvent.Event, trace)
local function predictedShot(tool)
    if not config.Tracers then return end
    local camera = Workspace.CurrentCamera
    if not camera then return end
    local origin
    if Adapter.GetMuzzle then origin = Adapter.GetMuzzle(tool) end
    if not origin then
        local muzzle = tool:FindFirstChild("Muzzle", true)
        local handle = tool:FindFirstChild("Handle")
        if muzzle and muzzle:IsA("Attachment") then origin = muzzle.WorldPosition
        elseif muzzle and muzzle:IsA("BasePart") then origin = muzzle.Position
        elseif handle and handle:IsA("BasePart") then origin = handle.Position end
    end
    if not origin then return end
    local ray = camera:ViewportPointToRay(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)
    local hit = Workspace:Raycast(ray.Origin, ray.Direction * 3000, rayParams())
    local destination = hit and hit.Position or (ray.Origin + ray.Direction * 3000)
    local obstruction = Workspace:Raycast(origin, destination - origin, rayParams())
    trace(origin, obstruction and obstruction.Position or destination)
end
local function updateTool()
    local ch = player.Character
    local tool = ch and ch:FindFirstChildOfClass("Tool")
    if tool == activeTool then return end
    stopFire(); disconnectAll(toolConnections); activeTool = tool
    if tool then connect(tool.Activated, function() predictedShot(tool) end, toolConnections) end
end
local function restoreHumanoid()
    if savedHumanoid and savedHumanoid.object.Parent then
        local s = savedHumanoid
        if s.speedApplied then s.object.WalkSpeed = s.speed end
        if s.jumpApplied then
            s.object.UseJumpPower = s.usePower; s.object.JumpPower = s.power; s.object.JumpHeight = s.height
        end
    end
    savedHumanoid = nil
end
local function restoreSeat()
    if savedSeat and savedSeat.object.Parent then savedSeat.object.MaxSpeed = savedSeat.speed end
    savedSeat = nil
end
local function movement()
    local h = humanoid(player.Character)
    if savedHumanoid and savedHumanoid.object ~= h then restoreHumanoid() end
    if h and not savedHumanoid then
        savedHumanoid = {object = h, speed = h.WalkSpeed, usePower = h.UseJumpPower,
            power = h.JumpPower, height = h.JumpHeight, speedApplied = false, jumpApplied = false}
    end
    if h then
        local s = savedHumanoid
        if config.SpeedOn then
            if not s.speedApplied then s.speed = h.WalkSpeed end
            s.speedApplied = true; h.WalkSpeed = config.Speed
        elseif s.speedApplied then h.WalkSpeed = s.speed; s.speedApplied = false end
        if config.JumpOn then
            if not s.jumpApplied then s.usePower = h.UseJumpPower; s.power = h.JumpPower; s.height = h.JumpHeight end
            s.jumpApplied = true
            if h.UseJumpPower then h.JumpPower = config.Jump
            else h.JumpHeight = config.Jump * config.Jump / (2 * math.max(Workspace.Gravity, 1)) end
        elseif s.jumpApplied then
            h.UseJumpPower = s.usePower; h.JumpPower = s.power; h.JumpHeight = s.height; s.jumpApplied = false
        end
    end
    local seat = h and h.SeatPart
    if not config.CarOn or not seat or not seat:IsA("VehicleSeat") then restoreSeat(); return end
    if savedSeat and savedSeat.object ~= seat then restoreSeat() end
    if not savedSeat then savedSeat = {object = seat, speed = seat.MaxSpeed} end
    seat.MaxSpeed = config.CarSpeed
end
local reduxEffect, lightingBackup
local function redux()
    if config.Redux and not lightingBackup then
        lightingBackup = {Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient,
            Brightness = Lighting.Brightness, ClockTime = Lighting.ClockTime, FogEnd = Lighting.FogEnd}
        Lighting.Ambient = Color3.fromRGB(110, 117, 153)
        Lighting.OutdoorAmbient = Color3.fromRGB(128, 138, 178)
        Lighting.Brightness = 2.2; Lighting.ClockTime = 14; Lighting.FogEnd = 100000
        reduxEffect = make("ColorCorrectionEffect", {Name = "RobishRedux", Contrast = 0.12,
            Saturation = 0.10, TintColor = Color3.fromRGB(221, 231, 255)}, Lighting)
    elseif not config.Redux and lightingBackup then
        for k, v in pairs(lightingBackup) do Lighting[k] = v end
        lightingBackup = nil
        if reduxEffect then reduxEffect:Destroy(); reduxEffect = nil end
    end
end
cleanup = function()
    if not alive then return end
    alive = false
    Run:UnbindFromRenderStep("RobishCamera")
    stopFire(); disconnectAll(toolConnections); disconnectAll(connections)
    restoreHumanoid(); restoreSeat()
    config.Redux = false; redux()
    for p in pairs(visuals) do clearVisual(p) end
    effects:Destroy(); gui:Destroy()
end
connect(shutdown.Event, cleanup)
connect(gui.Destroying, cleanup)
connect(script.Destroying, cleanup)
local lastViewport = Vector2.new()
-- Execute after Roblox's camera update.
Run:BindToRenderStep("RobishCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
    if not alive then return end
    local camera = Workspace.CurrentCamera
    if not camera then stopFire(); return end
    if camera.ViewportSize ~= lastViewport then lastViewport = camera.ViewportSize; clampWindow() end
    local center = camera.ViewportSize / 2
    fovCircle.Position = UDim2.fromOffset(center.X, center.Y)
    fovCircle.Size = UDim2.fromOffset(config.Fov * 2, config.Fov * 2)
    fovCircle.Visible = config.Aim and config.ShowFov
    updateTool()
    local h = humanoid(player.Character)
    local canAim = config.Aim and h and h.Health > 0 and not window.Visible and not UIS:GetFocusedTextBox()
        and (not config.Hold or rightHeld) and not dragging and not sliding
    local part = canAim and target(camera) or nil
    if part and (part.Position - camera.CFrame.Position).Magnitude > 0.01 then
        local desired = CFrame.lookAt(camera.CFrame.Position, part.Position)
        local alpha = config.Assist and (1 - math.exp(-config.Strength * math.min(dt, 0.1))) or 1
        camera.CFrame = camera.CFrame:Lerp(desired, alpha)
        local screen = camera:WorldToViewportPoint(part.Position)
        local errorPixels = (Vector2.new(screen.X, screen.Y) - center).Magnitude
        local now = os.clock()
        if config.AutoFire and activeTool and activeTool.Enabled and errorPixels <= 5 then
            if now - lastFire >= config.FireInterval then
                stopFire(); lastFire = now; firingTool = activeTool
                if Adapter.Fire then Adapter.Fire(activeTool) else activeTool:Activate() end
            elseif firingTool and now - lastFire >= math.min(0.04, config.FireInterval / 2) then stopFire() end
        else stopFire() end
    else stopFire() end
    frameTick = frameTick + dt
    if frameTick >= 0.05 then
        frameTick = 0; updateEsp(); movement(); redux()
        local now = os.clock()
        for partObject, expires in pairs(traceParts) do
            if now >= expires then partObject:Destroy(); traceParts[partObject] = nil end
        end
    end
end)
print("[Robish] Loaded. RightShift: menu. RMB: aim. All master toggles default OFF.")
