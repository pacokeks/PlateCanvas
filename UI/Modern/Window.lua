local _, namespace = ...

-- The Modern settings window: tabs on the left, the preview fixed at the top, the rows of
-- the open tab scrolling below it, and a search over all rows.

local Shared = namespace.MenuShared
local COLORS = Shared.COLORS
local Rows = namespace.ModernRows
local Config = namespace.Config

local Modern = {}
namespace.ModernMenu = Modern

local WIDTH, HEIGHT = 820, 640
local CONTENT_X = 204
local PREVIEW_HEIGHT = 176
local MAX_RESULTS = 12
local NOTHING = {}

-- Preview ------------------------------------------------------------------------------------

-- shows: the text element, Extras feature and field, level tier, color sample or cast color
-- the preview takes, and the parts listed in UI/Preview.lua. Without it: what the tab shows.
function Modern:ShowOnPreview(shows)
    -- The color being picked stays in view while the mouse crosses other rows.
    if self.menu:IsPickingColor() then return end
    shows = shows or self.page and self.page.shows or NOTHING
    if type(shows) == "function" then shows = shows() end
    self.menu.textCategory, self.feature, self.field, self.tier = shows.text, shows.feature, shows.field, shows.tier
    local preview = namespace.Preview
    preview.shows, preview.castColorKey = shows, shows.cast
    if shows.color or self.sampled then
        self.sampled = shows.color
        preview.colorCategory = shows.color or "safe"
    end
    preview:Refresh()
end

-- Closing a picker undoes the color being edited.
function Modern:ClosePickers()
    for _, owner in ipairs({namespace.ColorMenu, namespace.FontMenu, namespace.ExtrasMenu, namespace.PlateTypeMenu}) do
        self.menu:CloseColorPicker(owner)
    end
end

-- Tabs ---------------------------------------------------------------------------------------

-- Stacks the rows that apply now; a heading shows when a row below it does.
local function layout(page)
    local y = 0
    local function place(row, shown)
        row.holder:SetShown(shown)
        if not shown then return end
        if row.y ~= y then
            row.y = y
            row.holder:SetPoint("TOPLEFT", page.frame, "TOPLEFT", 0, -y)
        end
        y = y + row.holder:GetHeight()
    end
    local index = 1
    while index <= #page.rows do
        local row = page.rows[index]
        if row.kind == "heading" then
            local last = index + 1
            local shown = false
            while page.rows[last] and page.rows[last].kind ~= "heading" do
                shown = shown or not page.rows[last].when or not not page.rows[last].when()
                last = last + 1
            end
            place(row, shown)
        else
            place(row, not row.when or not not row.when())
        end
        index = index + 1
    end
    page.height = y + 12
    page.frame:SetHeight(page.height)
end

function Modern:Refresh()
    local page = self.page
    if self.busy or not page or not self.frame:IsShown() then return end
    layout(page)
    self.refreshing = true
    for _, row in ipairs(page.rows) do
        if row.holder.Refresh and row.holder:IsShown() then row.holder:Refresh() end
    end
    self.refreshing = false
    namespace.Preview:Refresh()
end

-- Changes a setting; the refreshes Core asks for meanwhile become a single one.
function Modern:Change(set, ...)
    self.busy = true
    local ok, message = pcall(set, ...)
    self.busy = false
    self:Refresh()
    if not ok then error(message, 0) end
end

function Modern:Choose(page)
    if not page.frame then
        page.frame = CreateFrame("Frame", nil, self.scroll)
        page.frame:Hide()
        page.frame:SetSize(Rows.WIDTH, 1)
        for _, row in ipairs(page.rows) do row.holder = Rows:Create(page.frame, row) end
    end
    self:ClosePickers()
    if self.page then
        self.page.frame:Hide()
        self.page.button:SetPicked(false)
    end
    self.page = page
    page.button:SetPicked(true)
    self.scroll:SetScrollChild(page.frame)
    page.frame:Show()
    self.scroll:SetVerticalScroll(0)
    -- Shared settings show on a sample without the values of its unit type.
    local preview = namespace.Preview
    preview:SetPlateType(nil)
    preview:SetPlateType(page.types and namespace.PlateTypeMenu.type or "all")
    self.sampled = nil
    self:ShowOnPreview()
    self:Refresh()
end

-- Search -------------------------------------------------------------------------------------

local function matches(text, words)
    for _, word in ipairs(words) do
        if not text:find(word, 1, true) then return false end
    end
    return true
end

-- Rows that contain every word, with their tab and section names.
function Modern:Find(query)
    local words = {}
    for word in query:lower():gmatch("%S+") do words[#words + 1] = word end
    local found = {}
    if #words == 0 then return found end
    for _, page in ipairs(self.pages) do
        if page.search and matches((page.label .. " " .. page.search):lower(), words) then
            found[#found + 1] = {page = page, text = page.label}
        end
        for _, row in ipairs(page.rows) do
            local setting = row.kind ~= "heading" and row.kind ~= "note" and row.kind ~= "panel" and row.kind ~= "tabs"
            if setting and (not row.when or row.when()) then
                local path = page.label .. " / " .. (row.section and row.section .. " / " or "") .. row.label
                if matches((path .. " " .. (row.desc or "")):lower(), words) then
                    found[#found + 1] = {page = page, row = row, text = path}
                end
            end
        end
    end
    return found
end

function Modern:Open(result)
    self.search:SetText("")
    self.search:ClearFocus()
    self:Choose(result.page)
    local row = result.row
    if not row then return end
    local lowest = math.max(0, result.page.height - self.scroll:GetHeight())
    self.scroll:SetVerticalScroll(math.min(row.y, lowest))
    row.holder:LockHighlight()
    C_Timer.After(2, function() row.holder:UnlockHighlight() end)
end

local function showResults(self, query)
    local panel = self.results
    local found = self:Find(query)
    self.found = found
    panel:SetShown(query:match("%S") ~= nil)
    for index = 1, MAX_RESULTS do
        local button = panel.buttons[index]
        button:SetShown(found[index] ~= nil)
        if found[index] then button:SetText(found[index].text) end
    end
    local more = #found - MAX_RESULTS
    panel.more:SetText(#found == 0 and "No setting matches your search." or
        more > 0 and ("%d more. Add a word to narrow it down."):format(more) or "")
    local lines = math.min(#found, MAX_RESULTS)
    panel.more:SetPoint("TOPLEFT", 14, -12 - lines * 26)
    panel:SetHeight(16 + lines * 26 + ((#found == 0 or more > 0) and 20 or 0))
end

local function createSearch(self, frame)
    local box = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    self.search = box
    box:SetSize(190, 22)
    box:SetPoint("TOPRIGHT", -52, -10)
    box:SetAutoFocus(false)
    local hint = self.menu:CreateText(box, "Search settings", 4, -5, "GameFontHighlightSmall", COLORS.muted)
    local panel = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    self.results = panel
    panel:Hide()
    panel:SetSize(460, 40)
    panel:SetPoint("TOPRIGHT", box, "BOTTOMRIGHT", 0, -4)
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:EnableMouse(true)
    self.menu:StyleFrame(panel)
    panel.more = self.menu:CreateText(panel, "", 14, -12, "GameFontHighlightSmall", COLORS.muted)
    panel.buttons = {}
    for index = 1, MAX_RESULTS do
        local button = Rows.Button(panel, "", 444, 24, function() self:Open(self.found[index]) end)
        button:SetPoint("TOPLEFT", 8, -8 - (index - 1) * 26)
        button.label:ClearAllPoints()
        button.label:SetPoint("LEFT", 8, 0)
        button.label:SetPoint("RIGHT", -8, 0)
        button.label:SetWordWrap(false)
        panel.buttons[index] = button
    end
    box:SetScript("OnTextChanged", function()
        local query = box:GetText() or ""
        hint:SetShown(query == "")
        showResults(self, query)
    end)
    box:SetScript("OnEnterPressed", function() if self.found and self.found[1] then self:Open(self.found[1]) end end)
    box:SetScript("OnEscapePressed", function()
        box:SetText("")
        box:ClearFocus()
    end)
end

-- Window -------------------------------------------------------------------------------------

local function createTabs(self, frame)
    local y, group = -52, nil
    for _, page in ipairs(self.pages) do
        if page.group ~= group then
            -- A gap between the groups.
            if group then y = y - 8 end
            group = page.group
            self.menu:CreateText(frame, group, 18, y - 4, "GameFontNormalSmall", COLORS.muted)
            y = y - 22
        end
        local button = Rows.Button(frame, page.label, 176, 28, function() self:Choose(page) end)
        button:SetPoint("TOPLEFT", 14, y)
        button.label:ClearAllPoints()
        button.label:SetPoint("LEFT", 12, 0)
        button:SetScript("OnEnter", function()
            GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
            GameTooltip:SetText(page.label)
            GameTooltip:AddLine(page.hint, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)
        page.button = button
        y = y - 31
    end
end

local function titleBar(self, frame)
    local strip = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    strip:SetPoint("TOPLEFT", 1, -1)
    strip:SetPoint("TOPRIGHT", -1, -1)
    strip:SetHeight(42)
    strip:SetColorTexture(unpack(COLORS.titleStrip))
    self.menu:CreateText(frame, namespace.Identity.name, 18, -14, "GameFontNormalLarge", COLORS.gold)
    local drag = CreateFrame("Frame", nil, frame)
    drag:SetPoint("TOPLEFT")
    -- Ends before the search box and the close button.
    drag:SetPoint("TOPRIGHT", -260, 0)
    drag:SetHeight(42)
    drag:EnableMouse(true)
    drag:RegisterForDrag("LeftButton")
    drag:SetScript("OnDragStart", function() frame:StartMoving() end)
    drag:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)
end

-- Only the height changes: rows have a fixed width. It is kept for all profiles.
local function createResizeGrip(self, frame)
    local saved = namespace.Profiles.database
    local function fit(height) self.scroll:SetHeight(height - 74 - PREVIEW_HEIGHT) end
    local function highest() return math.max(HEIGHT, UIParent:GetHeight()) end
    local height = tonumber(saved.windowHeight) or HEIGHT
    height = math.min(math.max(height, HEIGHT), highest())
    frame:SetHeight(height)
    fit(height)
    frame:SetResizable(true)
    frame:SetScript("OnSizeChanged", function(_, _, new) fit(new) end)

    local grip = CreateFrame("Button", nil, frame)
    self.grip = grip
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function()
        GameTooltip:Hide()
        frame:SetResizeBounds(WIDTH, HEIGHT, WIDTH, highest())
        frame:StartSizing("BOTTOM")
    end)
    grip:SetScript("OnMouseUp", function()
        frame:StopMovingOrSizing()
        saved.windowHeight = math.floor(frame:GetHeight() + 0.5)
    end)
    grip:SetScript("OnEnter", function()
        GameTooltip:SetOwner(grip, "ANCHOR_RIGHT")
        GameTooltip:SetText("Drag to change the height")
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function Modern:CreateWindow(menu)
    self.menu = menu
    menu.modern = self
    menu.controls, menu.panels, menu.switches = {}, {}, {}
    local frame = menu:CreateDialog("PlateCanvasMenu", UIParent, HEIGHT)
    self.frame, menu.frame = frame, frame
    frame:SetWidth(WIDTH)
    frame:SetPoint("CENTER")
    frame:SetMovable(true)
    titleBar(self, frame)
    Rows.Button(frame, "X", 24, 24, function() frame:Hide() end):SetPoint("TOPRIGHT", -10, -9)

    local host = CreateFrame("Frame", nil, frame)
    host:SetPoint("TOPLEFT", CONTENT_X, -52)
    host:SetSize(Rows.WIDTH, PREVIEW_HEIGHT)
    frame.previewHost = host

    local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    self.scroll = scroll
    scroll:SetPoint("TOPLEFT", CONTENT_X, -60 - PREVIEW_HEIGHT)
    scroll:SetWidth(Rows.WIDTH)
    createResizeGrip(self, frame)

    self.pages = namespace.ModernPages:Build(Config.nameplateMode == "blizzard")
    createTabs(self, frame)
    createSearch(self, frame)

    frame:SetScript("OnShow", function()
        namespace.FontSettings:RefreshOptions()
        namespace.Preview:Show(frame)
        self:Choose(self.page or self.pages[1])
    end)
    frame:SetScript("OnHide", function()
        frame:StopMovingOrSizing()
        self:ClosePickers()
        self.search:SetText("")
        namespace.Preview.shows = NOTHING
        namespace.Preview:SetPlateType(nil)
        namespace.Preview:Hide()
    end)
    -- The reload button waits for the end of combat.
    frame:RegisterEvent("PLAYER_REGEN_DISABLED")
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    frame:SetScript("OnEvent", function() self:Refresh() end)
    table.insert(UISpecialFrames, "PlateCanvasMenu")
end
