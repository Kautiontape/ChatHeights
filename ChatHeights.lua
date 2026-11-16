-------------------------------------------------------------------------------
--  ChatHeights: switch the main chat between a short and a tall height.
--  The bottom edge stays put, so the window grows upward.
--
--  EllesmereUIChat owns the main chat's size. Its resize grip saves
--  profile.chat.chatSize {w, h} and profile.chat.chatPosition, and its own
--  code re-anchors ChatFrame1 from them (it never calls SetSize: that would
--  run Blizzard's dock relayout tainted and break whisper windows; see
--  EUI_Chat_Position.lua). This addon writes the same two keys the grip
--  writes when you let go of it, then wakes Ellesmere's interaction follower
--  so its size-drift heal (SyncChatFrameState) applies them. It never moves,
--  sizes or hooks a Blizzard frame.
--
--  Ellesmere internals used (underscore names, which an update can change):
--    _G._ECHAT_DB.profile.chat                      the table ECHAT.DB() returns
--    EllesmereUI._chatCFD(ChatFrame1).resizeGrip    its OnEnter/OnLeave arm the follower
--    EllesmereUI._chatCFD(ChatFrame1).sidebar, .scrollBtn   where the button sits
--  If they're missing, the toggle turns itself off and says so once.
-------------------------------------------------------------------------------
local ADDON = ...

local floor, min, max, abs = math.floor, math.min, math.max, math.abs

local MIN_H = 100         -- Ellesmere's grip minimum
local TALL_MARGIN = 50    -- kept free above the chat for its tab strip
local ICON_SIZE = 22      -- Ellesmere's sidebar icon size, spacing and alphas
local ICON_GAP = 10
local ICON_ALPHA, ICON_HOVER_ALPHA, ICON_COMBAT_ALPHA = 0.4, 0.9, 0.15
local ICON_UP = "Interface\\AddOns\\EllesmereUI\\media\\icons\\eui-arrow-up3.png"
local ICON_DOWN = "Interface\\AddOns\\EllesmereUI\\media\\icons\\eui-arrow-down3.png"

BINDING_NAME_CHATHEIGHTS_TOGGLE = "Toggle tall chat"

local db
local button
local warned = {}

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff0cd29fChatHeights|r: " .. msg)
end

local function WarnOnce(key, msg)
    if warned[key] then return end
    warned[key] = true
    Print(msg)
end

-- Rect reads can be secret values in protected content.
local function Num(v)
    if v == nil or (issecretvalue and issecretvalue(v)) or type(v) ~= "number" then return nil end
    return v
end

-------------------------------------------------------------------------------
--  Ellesmere access
-------------------------------------------------------------------------------
local function ChatCfg()
    local d = rawget(_G, "_ECHAT_DB")
    local p = type(d) == "table" and d.profile
    local c = type(p) == "table" and p.chat
    if type(c) == "table" then return c end
end

local function ChatData()
    local eui = rawget(_G, "EllesmereUI")
    local cfd = eui and eui._chatCFD
    if type(cfd) == "function" and ChatFrame1 then return cfd(ChatFrame1) end
end

local function Grip()
    local d = ChatData()
    local g = d and d.resizeGrip
    if g and g.GetScript and g:GetScript("OnEnter") and g:GetScript("OnLeave") then return g end
end

local function Problem()
    if not ChatCfg() then return "EllesmereUI's chat settings weren't found" end
    if not Grip() then return "EllesmereUI's chat resize grip wasn't found" end
    local eui = rawget(_G, "EllesmereUI")
    if eui and eui._unlockActive then return "close EllesmereUI's unlock mode first" end
    if EditModeManagerFrame and EditModeManagerFrame:IsShown() then return "close Edit Mode first" end
end

-- Hover-arm then release Ellesmere's interaction follower, which then runs
-- for its 4 s linger. Its next tick's size-drift heal sees the saved size
-- differ from the window and re-applies the saved rect through Ellesmere's
-- own ApplyChatPosition (panels, tabs and the Edit Mode store included).
local function WakeEllesmere()
    local g = Grip()
    if not g then return false end
    g:GetScript("OnEnter")(g)
    g:GetScript("OnLeave")(g)
    return true
end

-------------------------------------------------------------------------------
--  Geometry, in ChatFrame1's own units (the ones Ellesmere saves and compares)
-------------------------------------------------------------------------------
local function LiveRect()
    local cf = ChatFrame1
    if not cf then return end
    local l, b, w, h = Num(cf:GetLeft()), Num(cf:GetBottom()), Num(cf:GetWidth()), Num(cf:GetHeight())
    if l and b and w and h then return l, b, w, h end
end

-- Tallest height that still leaves room for the tab strip under the screen top.
local function MaxHeight(bottom)
    local top = Num(UIParent:GetTop())
    if not top then return nil end
    top = top * UIParent:GetEffectiveScale() / ChatFrame1:GetEffectiveScale()
    return max(MIN_H, floor(top - bottom - TALL_MARGIN))
end

local function UpdateButton()
    if not button then return end
    button.icon:SetTexture(db.state == "tall" and ICON_DOWN or ICON_UP)
    button.icon:SetVertexColor(1, 1, 1, InCombatLockdown() and ICON_COMBAT_ALPHA
        or (button:IsMouseOver() and ICON_HOVER_ALPHA or ICON_ALPHA))
end

local function Apply(target)
    local cfg = ChatCfg()
    local l, b, w = LiveRect()
    if not (cfg and l) then
        Print("can't read the chat window right now; try again in a moment.")
        return false
    end
    local cap = MaxHeight(b)
    if cap then target = min(target, cap) end
    target = floor(max(MIN_H, target) + 0.5)
    local cw = (type(cfg.chatSize) == "table" and Num(cfg.chatSize.w)) or floor(w + 0.5)
    -- Exactly what the grip saves on release, with the bottom-left corner as
    -- the fixed point instead of the top-left.
    cfg.chatSize = { w = cw, h = target }
    cfg.chatPosition = { point = "BOTTOMLEFT", relPoint = "BOTTOMLEFT", x = l, y = b }
    db.applied = target
    WakeEllesmere()
    C_Timer.After(1, function()
        local _, _, _, nh = LiveRect()
        if nh and abs(nh - target) > 2 then
            WarnOnce("noapply", ("EllesmereUI didn't apply the new height (wanted %d, chat is %d). "
                .. "Hovering the chat tabs may finish it; if this keeps happening, an Ellesmere "
                .. "update has probably changed how chat sizing works."):format(target, floor(nh + 0.5)))
        end
    end)
    return true
end

-------------------------------------------------------------------------------
--  Toggle
-------------------------------------------------------------------------------
local function CurrentHeight()
    local cfg = ChatCfg()
    local h = cfg and type(cfg.chatSize) == "table" and Num(cfg.chatSize.h)
    if h then return floor(h + 0.5) end
    local _, _, _, lh = LiveRect()
    return lh and floor(lh + 0.5)
end

local function TallTarget(bottom)
    return db.tall or MaxHeight(bottom) or 600
end

function ChatHeights_Toggle()
    if InCombatLockdown() then
        Print("chat can't change size in combat (EllesmereUI blocks its own resize too).")
        return
    end
    local why = Problem()
    if why then
        if why:find("^close") then Print(why .. ".") else WarnOnce("problem", why .. ", so ChatHeights is off. An EllesmereUI update may have renamed it.") end
        return
    end
    local _, b = LiveRect()
    local cur = CurrentHeight()
    if not (b and cur) then
        Print("can't read the chat window right now; try again in a moment.")
        return
    end
    local state = db.state == "tall" and "tall" or "short"
    -- A height that isn't the one we last applied came from Ellesmere's grip:
    -- it becomes this state's size, so resizing with the grip updates
    -- whichever size you're in.
    if cur ~= db.applied then db[state] = cur end
    local nextState = state == "short" and "tall" or "short"
    local target = nextState == "tall" and TallTarget(b) or (db.short or cur)
    if Apply(target) then
        db.state = nextState
        UpdateButton()
    end
end

-------------------------------------------------------------------------------
--  Sidebar button, just above Ellesmere's scroll-to-bottom button
-------------------------------------------------------------------------------
local function BuildButton()
    if button then return true end
    local d = ChatData()
    local sidebar = d and d.sidebar
    if not sidebar then return false end
    local b = CreateFrame("Button", "ChatHeightsButton", sidebar)
    b:SetSize(ICON_SIZE, ICON_SIZE)
    if d.scrollBtn then
        b:SetPoint("BOTTOM", d.scrollBtn, "TOP", 0, ICON_GAP)
    else
        b:SetPoint("BOTTOM", sidebar, "BOTTOM", 0, ICON_SIZE + 2 * ICON_GAP)
    end
    b:SetFrameLevel(sidebar:GetFrameLevel() + 5)
    -- Hover keeps reaching the sidebar, so Ellesmere's own hover state
    -- (fade, follower) behaves as if the pointer were on the sidebar.
    if b.SetPropagateMouseMotion then b:SetPropagateMouseMotion(true) end
    b:RegisterForClicks("LeftButtonUp")
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetDesaturated(true)
    b.icon = icon
    b:SetScript("OnClick", ChatHeights_Toggle)
    b:SetScript("OnEnter", function(self)
        UpdateButton()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(db.state == "tall" and "Shorter chat" or "Taller chat")
        local key = GetBindingKey and GetBindingKey("CHATHEIGHTS_TOGGLE")
        GameTooltip:AddLine(key and ("Keybind: " .. key) or "/chatheights", 0.7, 0.7, 0.7)
        if InCombatLockdown() then GameTooltip:AddLine("Not in combat", 1, 0.3, 0.3) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function()
        GameTooltip:Hide()
        UpdateButton()
    end)
    button = b
    UpdateButton()
    return true
end

-------------------------------------------------------------------------------
--  Slash command
-------------------------------------------------------------------------------
local function ApplyIfIn(state)
    if db.state ~= state or InCombatLockdown() or Problem() then return end
    local _, b = LiveRect()
    if b then Apply(state == "tall" and TallTarget(b) or db.short) end
end

local function Status()
    local _, b, _, lh = LiveRect()
    local fill = b and MaxHeight(b)
    Print(("now %s. Short %s, tall %s. Chat is %s high.%s"):format(
        db.state,
        db.short and tostring(db.short) or "not saved yet",
        db.tall and tostring(db.tall) or ("fill" .. (fill and (" (" .. fill .. ")") or "")),
        lh and tostring(floor(lh + 0.5)) or "?",
        Problem() and (" Off: " .. Problem() .. ".") or ""))
end

SLASH_CHATHEIGHTS1 = "/chatheights"
SLASH_CHATHEIGHTS2 = "/cht"
SlashCmdList.CHATHEIGHTS = function(msg)
    local cmd, arg = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    if cmd == "" or cmd == "toggle" then
        ChatHeights_Toggle()
    elseif cmd == "status" then
        Status()
    elseif cmd == "tall" or cmd == "short" then
        local n = tonumber(arg)
        if cmd == "tall" and arg == "fill" then
            db.tall = nil
        elseif n and n >= MIN_H then
            db[cmd] = floor(n + 0.5)
        else
            Print(("/chatheights %s <height>%s (at least %d)"):format(cmd, cmd == "tall" and " or fill" or "", MIN_H))
            return
        end
        ApplyIfIn(cmd)
        Status()
    else
        Print("/chatheights (or /cht) toggles. Also: status, short <height>, tall <height>, tall fill. "
            .. "Resizing with EllesmereUI's grip also updates the size you're in.")
    end
end

-------------------------------------------------------------------------------
--  Events
-------------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        ChatHeightsDB = type(ChatHeightsDB) == "table" and ChatHeightsDB or {}
        db = ChatHeightsDB
        if db.state ~= "tall" then db.state = "short" end
        self:UnregisterEvent("ADDON_LOADED")
    elseif event == "PLAYER_LOGIN" then
        -- Ellesmere builds its sidebar in a deferred skin pass; poll briefly.
        local tries = 0
        local function Try()
            if BuildButton() then return end
            tries = tries + 1
            if tries < 30 then
                C_Timer.After(1, Try)
            else
                WarnOnce("button", "couldn't find EllesmereUI's chat sidebar, so there's no button. "
                    .. "The keybind and /chatheights still work.")
            end
        end
        Try()
    else
        UpdateButton()
    end
end)
