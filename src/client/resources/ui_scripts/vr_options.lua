-- MWR VR: Options > VR. Every VR setting this build registers, grouped like
-- the launcher (game:vrsettings reads the launcher schema and locales).
-- Values are the same saved dvars the launcher edits.
local language = 0
pcall(function()
    language = Engine.GetCurrentLanguage()
end)

local function t(key)
    return game:vrsettingtext(language, key)
end

local korean = language == 15 -- LANGUAGE_KOREAN
local extra = korean and {
    button_desc = "VR 설정을 게임 안에서 바꿉니다.",
    measure = "지금 키 측정",
    measure_desc = "T자 자세로 서서 양손 트리거를 게이지가 찰 때까지 2초간 누르세요. 키·어깨·팔 길이를 함께 측정합니다. 메뉴 밖에서는 X 버튼을 3초 누르면 측정 화면을 엽니다."
} or {
    button_desc = "Change VR settings in game.",
    measure = "Measure height now",
    measure_desc = "Stand in a T-pose and hold both triggers for 2 seconds until the gauge fills. Measures height, shoulders and arm length together. Outside menus, hold X for 3 seconds to open the measurement screen."
}

local settings = game:vrsettings(language)
local current_category = nil

local function get(name)
    return game:vrsettingget(name)
end

local function visible(entry)
    if entry.whenName ~= "" and get(entry.whenName) ~= entry.whenValue then return false end
    if entry.conditions then
        for _, condition in ipairs(entry.conditions) do
            if get(condition.name) ~= condition.value then return false end
        end
    end
    return true
end

local function controls_visibility(name)
    for i = 1, #settings do
        if settings[i].whenName == name then
            return true
        end
        if settings[i].conditions then
            for _, condition in ipairs(settings[i].conditions) do
                if condition.name == name then return true end
            end
        end
    end
    return false
end

local function decimals(entry)
    local step = entry.step / entry.scale
    local digits = 0
    while step < 0.999 and digits < 3 do
        step = step * 10
        digits = digits + 1
    end
    return digits
end

local function number_text(entry)
    local value = (tonumber(get(entry.name)) or 0) / entry.scale
    return string.format("%." .. decimals(entry) .. "f", value)
end

local function reopen(menu)
    LUI.FlowManager.RequestLeaveMenu(menu)
    LUI.FlowManager.RequestAddMenu(nil, "vr_options_category")
end

local function changed(menu, entry)
    if controls_visibility(entry.name) then
        reopen(menu)
    end
end

local function add_toggle(menu, entry)
    local function on()
        local value = get(entry.name)
        return value ~= "" and value ~= "0"
    end
    local function flip()
        game:vrsettingset(entry.name, on() and "0" or tostring(entry.enabledLevel))
        changed(menu, entry)
    end
    LUI.Options.AddButtonOptionVariant(menu, GenericButtonSettings.Variants.Select, entry.label, entry.description,
        function()
            return t(on() and "choice.enabled" or "choice.disabled")
        end, flip, flip)
end

local function add_choice(menu, entry)
    local function index()
        local value = get(entry.name)
        for i = 1, #entry.options do
            if entry.options[i].value == value then
                return i
            end
        end
        return 1
    end
    local function step(delta)
        local count = #entry.options
        local next_index = ((index() - 1 + delta) % count) + 1
        game:vrsettingset(entry.name, entry.options[next_index].value)
        changed(menu, entry)
    end
    LUI.Options.AddButtonOptionVariant(menu, GenericButtonSettings.Variants.Select, entry.label, entry.description,
        function()
            return entry.options[index()].label
        end, function()
            step(-1)
        end, function()
            step(1)
        end)
end

local function add_number(menu, entry)
    local function step(delta)
        local value = tonumber(get(entry.name)) or entry.min
        local steps = math.floor((value - entry.min) / entry.step + 0.5) + delta
        local next_value = math.max(entry.min, math.min(entry.max, entry.min + steps * entry.step))
        game:vrsettingset(entry.name, string.format("%.6g", next_value))
    end
    LUI.Options.AddButtonOptionVariant(menu, GenericButtonSettings.Variants.Select, entry.label, entry.description,
        function()
            return number_text(entry)
        end, function()
            step(-1)
        end, function()
            step(1)
        end)
end

local function add_divider(menu, label)
    if not LUI.MenuBuilder.m_types_build["h1_option_menu_titlebar"] or label == "" then
        return
    end
    local element = LUI.UIElement.new({
        leftAnchor = true,
        rightAnchor = true,
        left = 0,
        right = 0,
        topAnchor = true,
        bottomAnchor = false,
        top = 0,
        bottom = 33.33
    })
    element.scrollingToNext = true
    element:addElement(LUI.MenuBuilder.BuildRegisteredType("h1_option_menu_titlebar", {
        title_bar_text = label
    }))
    menu.list:addElement(element)
end

local measure_text = korean and {
    title = "키 · 팔 길이 측정",
    instruction = "똑바로 서서 두 팔을 어깨 높이로 쭉 뻗으세요",
    states = {
        "양손 트리거를 놓은 뒤 시작하세요",
        "T자 자세로 양손 트리거를 계속 누르세요",
        "자세를 유지하세요 · 측정 중",
        "똑바로 서세요 · VR 바닥 높이 설정도 확인하세요",
        "헤드셋과 양손 컨트롤러의 추적을 확인하세요",
        "게임에 들어가 손이 표시된 뒤 측정해 주세요",
        "측정 완료"
    },
    result = "키 %s cm  ·  팔 길이 %.1f cm",
    restart = "다시 측정"
} or {
    title = "Height & arm length",
    instruction = "Stand upright with both arms straight out at shoulder height",
    states = {
        "Release both triggers to begin",
        "Hold both triggers in a T-pose",
        "Keep your pose · measuring",
        "Stand upright · check your VR floor setup",
        "Check headset and both controller tracking",
        "Enter the game and let your hands appear first",
        "Measurement complete"
    },
    result = "Height %s cm  ·  Arm length %.1f cm",
    restart = "Measure again"
}

-- Native LUI has no SVG material loader. These merged white-image spans are
-- generated from height-tpose.svg and embedded with the menu resources.
LUI.MenuBuilder.registerType("vr_height_measure", function(root)
    if Engine.GetDvarInt("vr_heightState") == 0 or Engine.GetDvarInt("vr_heightState") == 7 then
        Engine.ExecNow("vr_measure_height begin")
    end
    local menu = LUI.MenuTemplate.new(root, {menu_title = measure_text.title, uppercase_title = true})
    local function bounds(left, top, right, bottom)
        return {leftAnchor = false, rightAnchor = false, topAnchor = false, bottomAnchor = false,
            left = left, right = right, top = top, bottom = bottom}
    end
    local panel = LUI.UIElement.new(bounds(-300, -200, 300, 210))
    menu:addElement(panel)
    local function rectangle(left, top, right, bottom, color)
        local properties = bounds(left, top, right, bottom)
        properties.material = RegisterMaterial("white")
        properties.color = color
        local image = LUI.UIImage.new(properties)
        panel:addElement(image)
        return image
    end
    local function label(top, bottom, size)
        local properties = bounds(-300, top, 300, bottom)
        properties.font = CoD.TextSettings.BodyFont.Font
        properties.fontSize = size
        properties.alignment = LUI.Alignment.Center
        local text = LUI.UIText.new(properties)
        panel:addElement(text)
        return text
    end
    local instruction = label(-190, -165, 20)
    instruction:setText(measure_text.instruction)
    for _, span in ipairs(VRHeightSilhouette) do
        rectangle((span[1]-160)*0.8, -150+span[2]*0.8,
            (span[3]-160)*0.8, -150+span[4]*0.8, {r = 0.86, g = 0.9, b = 0.94})
    end
    rectangle(-180, 108, 180, 120, {r = 0.17, g = 0.2, b = 0.24})
    local gauge = rectangle(-180, 108, -180, 120, {r = 0.34, g = 0.85, b = 0.65})
    local status = label(134, 158, 20)
    local result = label(166, 190, 20)
    local function refresh()
        Engine.ExecNow("vr_measure_height tick")
        local state = Engine.GetDvarInt("vr_heightState")
        local progress = math.max(0, math.min(1000, Engine.GetDvarInt("vr_heightProgress")))
        gauge:registerAnimationState("fill", bounds(-180, 108, -180+360*progress/1000, 120))
        gauge:animateToState("fill", 0)
        status:setText((measure_text.states[state] or measure_text.states[2]) ..
            (state == 3 and string.format("  %d%%", math.floor(progress/10)) or ""))
        result:setText(state == 7 and string.format(measure_text.result,
            get("vr_playerHeight"), (tonumber(get("vr_measuredArmLength")) or 0)*100) or "")
    end
    menu:registerEventHandler("vr_height_refresh", refresh)
    menu:addElement(LUI.UITimer.new(50, "vr_height_refresh"))
    menu:registerEventHandler("menu_close", function()
        Engine.ExecNow("vr_measure_height cancel")
    end)
    menu:AddButton(measure_text.restart, function() Engine.ExecNow("vr_measure_height begin") end)
    -- Keep the restart button below the measurement panel.
    menu.list:registerAnimationState("height_footer", bounds(-180, 225, 180, 265))
    menu.list:animateToState("height_footer", 0)
    menu:AddBackButton()
    refresh()
    return menu
end)

-- Gunstock calibration page. Shows the prompts that used to need the console
-- or the head-locked panel, the live countdown and the saved offsets.
local gunstock_text = korean and {
    title = "개머리판 보정",
    open = "개머리판 보정 열기",
    open_desc = "개머리판을 어깨에 대고 먼 지점을 조준해 각도 오프셋을 저장합니다. 결과와 현재 값을 이 화면에서 바로 확인할 수 있습니다.",
    instructions = "버튼을 누른 뒤 개머리판을 어깨에 대고, 개머리판을 따라 먼 지점(이 창 옆)을 바라보세요. 카운트다운이 끝나면 앞손·뒷손 컨트롤러 방향을 기준으로 각도가 저장됩니다.",
    calibrate = "5초 뒤 보정",
    mode_button = "개머리판 모드: %s",
    front_button = "앞손 그립: %s",
    hold = "누르고 있기",
    toggle = "토글",
    reset = "오프셋 초기화",
    ready = "준비됨 · 보정을 시작하세요",
    waiting = "머리와 양손 컨트롤러 추적을 기다리는 중",
    countdown = "%.1f초 뒤 측정 · 개머리판을 따라 먼 곳을 바라보세요",
    armed = "앞손 트리거를 당기면 측정합니다 (%.0f초 남음)",
    mode = "개머리판 모드: %s  ·  앞손 그립: %s",
    on = "켜짐",
    off = "꺼짐",
    angles = "각도(도)  피치 %.1f  요 %.1f  롤 %.1f",
    position = "위치  오른쪽 %.1f cm  위 %.1f cm  앞 %.1f cm",
    disabled_note = "개머리판 모드가 꺼져 있으면 저장된 값이 적용되지 않습니다."
} or {
    title = "Gunstock calibration",
    open = "Calibrate gunstock",
    open_desc = "Shoulder the stock and sight a distant point to save the angle offsets. Shows the prompts, the result and the current values in game.",
    instructions = "Press Calibrate, shoulder the stock and look along it at a distant point beside this panel. When the countdown ends, the rear controller's angle is saved as the offset.",
    calibrate = "Calibrate in 5 seconds",
    mode_button = "Gunstock mode: %s",
    front_button = "Front grip: %s",
    hold = "Hold",
    toggle = "Toggle",
    reset = "Reset offsets",
    ready = "Ready · press Calibrate to start",
    waiting = "Waiting for head and controller tracking",
    countdown = "Capturing in %.1f s · look along the stock at a distant point",
    armed = "Pull the FRONT hand trigger to capture (%.0f s left)",
    mode = "Gunstock mode: %s  ·  Front grip: %s",
    on = "On",
    off = "Off",
    angles = "Angle (degrees)  pitch %.1f  yaw %.1f  roll %.1f",
    position = "Position  right %.1f cm  up %.1f cm  forward %.1f cm",
    disabled_note = "Gunstock mode is off; the saved offsets apply once it is on."
}

-- Greedy word wrap by byte count. LUI text wraps on its own too, but a wrapped
-- row would land on top of the next line, so every line has to fit its box.
-- Korean syllables are three bytes but about twice as wide as Latin letters.
local wrap_width = korean and 72 or 48
local function wrap(text, width, max_lines)
    local lines, line = {}, ""
    for word in string.gmatch(text or "", "%S+") do
        if line ~= "" and #line + 1 + #word > width then
            table.insert(lines, line)
            line = ""
            if #lines >= max_lines then
                return lines
            end
        end
        line = line == "" and word or (line .. " " .. word)
    end
    if line ~= "" and #lines < max_lines then
        table.insert(lines, line)
    end
    return lines
end

LUI.MenuBuilder.registerType("vr_gunstock", function(root)
    local menu = LUI.MenuTemplate.new(root, {menu_title = gunstock_text.title, uppercase_title = true})
    local function bounds(left, top, right, bottom)
        return {leftAnchor = false, rightAnchor = false, topAnchor = false, bottomAnchor = false,
            left = left, right = right, top = top, bottom = bottom}
    end
    -- The page title sits top left down to about y -230; the panel starts below it.
    local panel = LUI.UIElement.new(bounds(-300, -215, 300, 150))
    menu:addElement(panel)
    local function rectangle(left, top, right, bottom, color)
        local properties = bounds(left, top, right, bottom)
        properties.material = RegisterMaterial("white")
        properties.color = color
        local image = LUI.UIImage.new(properties)
        panel:addElement(image)
        return image
    end
    local function label(top, size)
        local properties = bounds(-300, top, 300, top + size + 4)
        properties.font = CoD.TextSettings.BodyFont.Font
        properties.fontSize = size
        properties.alignment = LUI.Alignment.Center
        local text = LUI.UIText.new(properties)
        panel:addElement(text)
        return text
    end
    local function lines(top, count, size)
        local result = {}
        for i = 1, count do
            result[i] = label(top + (i - 1) * (size + 5), size)
        end
        return result
    end
    local function show(targets, text, width)
        local wrapped = wrap(text, width, #targets)
        for i = 1, #targets do
            targets[i]:setText(wrapped[i] or "")
        end
    end
    show(lines(-215, 4, 16), gunstock_text.instructions, wrap_width)
    rectangle(-280, -126, 280, -124, {r = 0.4, g = 0.45, b = 0.5})
    local status = label(-116, 20)
    local message = lines(-86, 3, 16)
    rectangle(-240, -18, 240, -8, {r = 0.17, g = 0.2, b = 0.24})
    local gauge = rectangle(-240, -18, -240, -8, {r = 0.34, g = 0.85, b = 0.65})
    local mode = label(4, 18)
    local angles = label(30, 18)
    local position = label(56, 18)
    local note = label(86, 16)

    local function refresh()
        Engine.ExecNow("vr_gunstock_menu tick")
        local s = game:vrgunstock()
        local progress = 0
        if s.phase == "countdown" then
            if not s.tracking then
                status:setText(gunstock_text.waiting)
            else
                status:setText(string.format(gunstock_text.countdown, s.remaining))
            end
            if s.countdown > 0 then
                progress = math.max(0, math.min(1, 1 - s.remaining / s.countdown))
            end
        elseif s.phase == "armed" then
            status:setText(s.tracking and string.format(gunstock_text.armed, s.remaining) or gunstock_text.waiting)
        else
            status:setText(s.tracking and gunstock_text.ready or gunstock_text.waiting)
        end
        show(message, s.messageAge < 600 and s.message or "", wrap_width)
        gauge:registerAnimationState("fill", bounds(-240, -18, -240 + 480 * progress, -8))
        gauge:animateToState("fill", 0)
        mode:setText(string.format(gunstock_text.mode, s.enabled and gunstock_text.on or gunstock_text.off,
            get("vr_gunstockSupportLatch") == "1" and gunstock_text.toggle or gunstock_text.hold))
        angles:setText(string.format(gunstock_text.angles, s.pitch, s.yaw, s.roll))
        position:setText(string.format(gunstock_text.position, s.right * 100, s.up * 100, s.forward * 100))
        note:setText(s.enabled and "" or gunstock_text.disabled_note)
    end
    menu:registerEventHandler("vr_gunstock_refresh", refresh)
    menu:addElement(LUI.UITimer.new(100, "vr_gunstock_refresh"))
    -- Countdown only: a trigger pull here would also click whatever the ray points at.
    menu:AddButton(gunstock_text.calibrate, function()
        Engine.ExecNow("vr_gunstockCalibrate 5")
    end)
    -- Each switch names its current value; selecting it flips the value and
    -- rebuilds the page so the label follows.
    local function flip(name)
        game:vrsettingset(name, get(name) == "1" and "0" or "1")
        LUI.FlowManager.RequestLeaveMenu(menu)
        LUI.FlowManager.RequestAddMenu(nil, "vr_gunstock")
    end
    menu:AddButton(string.format(gunstock_text.mode_button,
        get("vr_gunstockMode") == "1" and gunstock_text.on or gunstock_text.off), function()
        flip("vr_gunstockMode")
    end)
    menu:AddButton(string.format(gunstock_text.front_button,
        get("vr_gunstockSupportLatch") == "1" and gunstock_text.toggle or gunstock_text.hold), function()
        flip("vr_gunstockSupportLatch")
    end)
    menu:AddButton(gunstock_text.reset, function()
        Engine.ExecNow("vr_gunstockReset")
    end)
    -- Keep the buttons below the panel.
    menu.list:registerAnimationState("gunstock_footer", bounds(-200, 160, 200, 340))
    menu.list:animateToState("gunstock_footer", 0)
    menu:AddBackButton()
    refresh()
    return menu
end)

local function add_gunstock(menu)
    menu:AddButton(gunstock_text.open, function()
        LUI.FlowManager.RequestAddMenu(nil, "vr_gunstock")
    end, nil, true, nil, {
        desc_text = gunstock_text.open_desc
    })
end

local function add_measure(menu)
    menu:AddButton(extra.measure, function()
        LUI.FlowManager.RequestAddMenu(nil, "vr_height_measure")
    end, nil, true, nil, {
        desc_text = extra.measure_desc
    })
end

LUI.MenuBuilder.registerType("vr_options_category", function(root)
    local title = "VR"
    for i = 1, #settings do
        if settings[i].category == current_category then
            title = settings[i].categoryLabel
            break
        end
    end
    local menu = LUI.MenuTemplate.new(root, {
        menu_title = title,
        uppercase_title = true,
        menu_top_indent = LUI.MenuTemplate.spMenuOffset,
        menu_width = GenericMenuDims.OptionMenuWidth
    })
    local group = nil
    for i = 1, #settings do
        local entry = settings[i]
        if entry.category == current_category and visible(entry) then
            if entry.group ~= group then
                group = entry.group
                add_divider(menu, entry.groupLabel)
            end
            if entry.type == "toggle" then
                add_toggle(menu, entry)
            elseif entry.type == "choice" then
                add_choice(menu, entry)
            else
                add_number(menu, entry)
            end
            if entry.name == "vr_playerHeight" then
                add_measure(menu)
            elseif entry.name == "vr_gunstockMode" then
                add_gunstock(menu)
            end
        end
    end
    LUI.Options.InitScrollingList(menu.list, nil, {
        rows = 11
    })
    LUI.Options.AddOptionTextInfo(menu)
    menu:AddBackButton()
    return menu
end)

LUI.MenuBuilder.registerType("vr_options_menu", function(root)
    local menu = LUI.MenuTemplate.new(root, {
        menu_title = "VR",
        uppercase_title = true
    })
    local seen = {}
    for i = 1, #settings do
        local category = settings[i].category
        if not seen[category] then
            seen[category] = true
            menu:AddButton(settings[i].categoryLabel, function()
                current_category = category
                LUI.FlowManager.RequestAddMenu(nil, "vr_options_category")
            end, nil, true, nil, {
                desc_text = extra.button_desc
            })
        end
    end
    LUI.Options.InitScrollingList(menu.list, nil)
    LUI.Options.AddOptionTextInfo(menu)
    menu:AddBackButton()
    return menu
end)

LUI.addmenubutton("pc_controls", {
    text = "VR",
    description = extra.button_desc,
    callback = function()
        LUI.FlowManager.RequestAddMenu(nil, "vr_options_menu")
    end
})

print("[VR options] loaded; settings=" .. #settings .. " language=" .. tostring(language) .. " titlebar=" ..
    tostring(LUI.MenuBuilder.m_types_build["h1_option_menu_titlebar"] ~= nil))
