-- Roblox Adopt Me! Simplified Fake Trade Script
-- Created by Antigravity AI Coding Assistant

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local CoreGui = game:GetService("CoreGui")

-- 1. Configuration Settings
local CONFIG = {
    PARTNER_NAME = "PartnerName",
    PARTNER_USER_ID = 12345678,
    AUTO_ACCEPT = true,
    AUTO_ACCEPT_DELAY = 1.0,
    AUTO_CONFIRM_DELAY = 1.0,
    BLOCK_REAL_TRADES = true,
}

-- 2. Mock Trade State
local mockState = {
    active = false,
    trade = nil,
    isAddingItem = false,
    blockedTradeRequests = {},
    originalFunctions = {},
    originalDialogFunction = nil,
}

-- Resolve appropriate GUI parent (will be done dynamically in createUI)
local function getSafeGuiParent()
    if gethui then
        local success, hui = pcall(gethui)
        if success and hui then return hui end
    end
    local success, core = pcall(function()
        local test = Instance.new("ScreenGui")
        test.Parent = CoreGui
        test:Destroy()
        return CoreGui
    end)
    if success and core then return core end
    return Players.LocalPlayer:WaitForChild("PlayerGui")
end

-- 3. Load game services/modules
local set_identity = setidentity or setthreadcontext or setthreadidentity or function() end
local get_identity = getidentity or getthreadcontext or getthreadidentity or function() return 2 end

local raw_load = nil
pcall(function()
    local Fsys = game:GetService("ReplicatedStorage"):WaitForChild("Fsys", 5)
    if Fsys then
        raw_load = require(Fsys).load
    end
end)

local load = function(moduleName)
    if not raw_load then return nil end
    local success, result = pcall(raw_load, moduleName)
    if success then return result end
    warn("Failed to load module '" .. tostring(moduleName) .. "':", result)
    return nil
end

local UIManager, TradeApp, BackpackApp, DialogApp
local function getServices()
    local success, err = pcall(function()
        assert(raw_load, "Adopt Me! module loader 'load' is nil. Could not find Fsys.")
        UIManager = load("UIManager")
        TradeApp = load("TradeApp")
        BackpackApp = load("BackpackApp")
        assert(UIManager, "UIManager module is nil")
        assert(TradeApp, "TradeApp module is nil")
        assert(BackpackApp, "BackpackApp module is nil")
        DialogApp = UIManager.apps.DialogApp
        assert(DialogApp, "DialogApp module is nil")
    end)
    if not success then
        warn("getServices failed: " .. tostring(err))
    end
    return success
end

-- 4. Create Fake Player & Items Objects
local function createMockPartner()
    local partnerObj = {
        Name = CONFIG.PARTNER_NAME,
        DisplayName = CONFIG.PARTNER_NAME,
        UserId = CONFIG.PARTNER_USER_ID,
        Character = nil,
    }
    return setmetatable(partnerObj, {
        __index = function(tbl, key)
            if key == "Parent" then
                return Players
            elseif key == "ClassName" then
                return "Player"
            elseif key == "IsA" then
                return function(self, className)
                    return className == "Player"
                end
            elseif key == "GetChildren" then
                return function() return {} end
            end
            return nil
        end,
        __tostring = function()
            return CONFIG.PARTNER_NAME
        end
    })
end

local function createMockTrade()
    local localPlayer = Players.LocalPlayer
    local partner = createMockPartner()
    
    return {
        sender = localPlayer,
        recipient = partner,
        sender_offer = {
            items = {},
            negotiated = false,
            confirmed = false,
        },
        recipient_offer = {
            items = {},
            negotiated = false,
            confirmed = false,
        },
        current_stage = "negotiation", -- "negotiation", "confirmation"
        offer_version = 1,
        trade_id = HttpService:GenerateGUID(false),
    }
end

local function createMockItem(petName, isNeon, isMega, isRide, isFly)
    return {
        unique = HttpService:GenerateGUID(false),
        id = petName,
        kind = petName,
        properties = {
            neon = isNeon or false,
            mega_neon = isMega or false,
            rideable = isRide or false,
            flyable = isFly or false,
            age = 6,
        }
    }
end

-- Process real trade requests that were queued while fake was active
local function showBlockedTradeRequests()
    if #mockState.blockedTradeRequests > 0 then
        local RouterClient = pcall(function() return load('RouterClient') end) and load('RouterClient')
        if RouterClient then
            for _, requestingPlayer in ipairs(mockState.blockedTradeRequests) do
                pcall(function()
                    RouterClient.get('TradeAPI/AcceptOrDeclineTradeRequest'):InvokeServer(requestingPlayer, false)
                end)
            end
        end
        mockState.blockedTradeRequests = {}
    end
end

-- 5. Hook TradeApp Functions
local function hookTradeFunctions()
    if mockState.originalFunctions._overwrite_local_trade_state then return end -- Already hooked
    
    -- Save original functions
    mockState.originalFunctions._overwrite_local_trade_state = TradeApp._overwrite_local_trade_state
    mockState.originalFunctions._get_local_trade_state = TradeApp._get_local_trade_state
    mockState.originalFunctions._get_my_offer = TradeApp._get_my_offer
    mockState.originalFunctions._get_partner_offer = TradeApp._get_partner_offer
    mockState.originalFunctions._get_my_player = TradeApp._get_my_player
    mockState.originalFunctions._get_partner = TradeApp._get_partner
    mockState.originalFunctions._get_current_trade_stage = TradeApp._get_current_trade_stage
    mockState.originalFunctions._change_local_trade_state = TradeApp._change_local_trade_state
    mockState.originalFunctions._get_lock_time = TradeApp._get_lock_time
    mockState.originalFunctions._lock_trade_for_appropriate_time = TradeApp._lock_trade_for_appropriate_time
    mockState.originalFunctions._add_item_to_my_offer = TradeApp._add_item_to_my_offer
    mockState.originalFunctions._remove_item_from_my_offer = TradeApp._remove_item_from_my_offer
    mockState.originalFunctions._on_accept_pressed = TradeApp._on_accept_pressed
    mockState.originalFunctions._on_confirm_pressed = TradeApp._on_confirm_pressed
    mockState.originalFunctions._on_unaccept_pressed = TradeApp._on_unaccept_pressed
    mockState.originalFunctions._decline_trade = TradeApp._decline_trade
    
    -- Implement Custom Overrides
    TradeApp._overwrite_local_trade_state = function(self, newState)
        if mockState.active then
            self.local_trade_state = newState
            if self._on_local_trade_state_changed then
                self:_on_local_trade_state_changed(newState, newState)
            end
            if self.refresh_all then
                self:refresh_all()
            end
        else
            return mockState.originalFunctions._overwrite_local_trade_state(self, newState)
        end
    end
    
    TradeApp._get_local_trade_state = function(self)
        if mockState.active and mockState.trade then
            return mockState.trade
        end
        return mockState.originalFunctions._get_local_trade_state(self)
    end
    
    TradeApp._get_my_offer = function(self)
        local state = self:_get_local_trade_state()
        if mockState.active and state then
            if Players.LocalPlayer == state.sender then
                return state.sender_offer, 'sender_offer'
            else
                return state.recipient_offer, 'recipient_offer'
            end
        end
        return mockState.originalFunctions._get_my_offer(self)
    end
    
    TradeApp._get_partner_offer = function(self)
        local state = self:_get_local_trade_state()
        if mockState.active and state then
            if Players.LocalPlayer == state.sender then
                return state.recipient_offer, 'recipient_offer'
            else
                return state.sender_offer, 'sender_offer'
            end
        end
        return mockState.originalFunctions._get_partner_offer(self)
    end
    
    TradeApp._get_my_player = function(self)
        if mockState.active and mockState.trade then
            return Players.LocalPlayer
        end
        return mockState.originalFunctions._get_my_player(self)
    end
    
    TradeApp._get_partner = function(self)
        if mockState.active and mockState.trade then
            return mockState.trade.recipient
        end
        return mockState.originalFunctions._get_partner(self)
    end
    
    TradeApp._get_current_trade_stage = function(self)
        if mockState.active and mockState.trade then
            return mockState.trade.current_stage
        end
        return mockState.originalFunctions._get_current_trade_stage(self)
    end
    
    TradeApp._change_local_trade_state = function(self, changes)
        if mockState.active then
            local function recursiveMerge(target, source)
                for k, v in pairs(source) do
                    if type(v) == 'table' and target[k] and type(target[k]) == 'table' then
                        recursiveMerge(target[k], v)
                    else
                        target[k] = v
                    end
                end
                return target
            end
            self:_overwrite_local_trade_state(recursiveMerge(self:_get_local_trade_state(), changes))
        else
            return mockState.originalFunctions._change_local_trade_state(self, changes)
        end
    end
    
    TradeApp._get_lock_time = function(self)
        if mockState.active and mockState.trade then
            if self:_get_current_trade_stage() == 'negotiation' then
                return 0
            else
                return 5
            end
        end
        return mockState.originalFunctions._get_lock_time(self)
    end
    
    TradeApp._lock_trade_for_appropriate_time = function(self)
        if mockState.active then
            if self.lock_countdown then
                self.lock_countdown:stop()
                self.lock_countdown:set_duration(self:_get_lock_time())
                self.lock_countdown:start()
            end
        else
            return mockState.originalFunctions._lock_trade_for_appropriate_time(self)
        end
    end
    
    TradeApp._add_item_to_my_offer = function(self)
        if mockState.active and mockState.trade then
            if mockState.isAddingItem then return end
            mockState.isAddingItem = true
            
            local pickedItem = BackpackApp:pick_item({
                keep_cached_scroll_positions_on_open = true,
                allow_callback = function(item) return true end,
            })
            
            if pickedItem then
                local alreadyInTrade = false
                for _, item in ipairs(mockState.trade.sender_offer.items) do
                    if item.unique == pickedItem.unique then
                        alreadyInTrade = true
                        break
                    end
                end
                
                if not alreadyInTrade then
                    table.insert(mockState.trade.sender_offer.items, pickedItem)
                    mockState.trade.sender_offer.negotiated = false
                    mockState.trade.recipient_offer.negotiated = false
                    if mockState.trade.current_stage == 'confirmation' then
                        mockState.trade.current_stage = 'negotiation'
                        mockState.trade.sender_offer.confirmed = false
                        mockState.trade.recipient_offer.confirmed = false
                    end
                    mockState.trade.offer_version = mockState.trade.offer_version + 1
                    self:_overwrite_local_trade_state(mockState.trade)
                    self:_lock_trade_for_appropriate_time()
                    
                    if BackpackApp.set_item_unique_hidden then
                        BackpackApp:set_item_unique_hidden(pickedItem.unique, 'TradeApp')
                    end
                end
            end
            mockState.isAddingItem = false
        else
            return mockState.originalFunctions._add_item_to_my_offer(self)
        end
    end
    
    TradeApp._remove_item_from_my_offer = function(self, item)
        if mockState.active and mockState.trade then
            for i, v in ipairs(mockState.trade.sender_offer.items) do
                if v.unique == item.unique then
                    table.remove(mockState.trade.sender_offer.items, i)
                    mockState.trade.sender_offer.negotiated = false
                    mockState.trade.recipient_offer.negotiated = false
                    if mockState.trade.current_stage == 'confirmation' then
                        mockState.trade.current_stage = 'negotiation'
                        mockState.trade.sender_offer.confirmed = false
                        mockState.trade.recipient_offer.confirmed = false
                    end
                    mockState.trade.offer_version = mockState.trade.offer_version + 1
                    self:_overwrite_local_trade_state(mockState.trade)
                    self:_lock_trade_for_appropriate_time()
                    
                    if BackpackApp.reset_hidden_item_tag then
                        BackpackApp:reset_hidden_item_tag('TradeApp')
                    end
                    break
                end
            end
        else
            return mockState.originalFunctions._remove_item_from_my_offer(self, item)
        end
    end
    
    TradeApp._on_accept_pressed = function(self)
        if mockState.active and mockState.trade then
            if mockState.trade.sender_offer.negotiated then
                mockState.trade.sender_offer.negotiated = false
                mockState.trade.offer_version = mockState.trade.offer_version + 1
                self:_overwrite_local_trade_state(mockState.trade)
            else
                mockState.trade.sender_offer.negotiated = true
                if mockState.trade.recipient_offer.negotiated then
                    mockState.trade.current_stage = 'confirmation'
                    mockState.trade.offer_version = mockState.trade.offer_version + 1
                    self:_overwrite_local_trade_state(mockState.trade)
                    self:_lock_trade_for_appropriate_time()
                else
                    mockState.trade.offer_version = mockState.trade.offer_version + 1
                    self:_overwrite_local_trade_state(mockState.trade)
                end
            end
            
            if CONFIG.AUTO_ACCEPT and not mockState.trade.recipient_offer.negotiated and mockState.trade.sender_offer.negotiated then
                task.spawn(function()
                    task.wait(CONFIG.AUTO_ACCEPT_DELAY)
                    if mockState.active and mockState.trade and mockState.trade.sender_offer.negotiated then
                        mockState.trade.recipient_offer.negotiated = true
                        mockState.trade.current_stage = 'confirmation'
                        mockState.trade.offer_version = mockState.trade.offer_version + 1
                        self:_overwrite_local_trade_state(mockState.trade)
                        self:_lock_trade_for_appropriate_time()
                    end
                end)
            end
        else
            return mockState.originalFunctions._on_accept_pressed(self)
        end
    end
    
    TradeApp._on_confirm_pressed = function(self)
        if mockState.active and mockState.trade then
            mockState.trade.sender_offer.confirmed = true
            mockState.trade.offer_version = mockState.trade.offer_version + 1
            self:_overwrite_local_trade_state(mockState.trade)
            
            if CONFIG.AUTO_ACCEPT and not mockState.trade.recipient_offer.confirmed then
                task.spawn(function()
                    task.wait(CONFIG.AUTO_CONFIRM_DELAY)
                    if mockState.active and mockState.trade and mockState.trade.sender_offer.confirmed then
                        mockState.trade.recipient_offer.confirmed = true
                        mockState.trade.offer_version = mockState.trade.offer_version + 1
                        self:_overwrite_local_trade_state(mockState.trade)
                        
                        task.wait(0.5)
                        if mockState.active then
                            pcall(function()
                                if DialogApp and DialogApp.dialog then
                                    DialogApp:dialog({
                                        text = "Trade completed successfully! (Fake Trade)",
                                        button = "OK",
                                    })
                                end
                            end)
                            self:_decline_trade()
                        end
                    end
                end)
            end
        else
            return mockState.originalFunctions._on_confirm_pressed(self)
        end
    end
    
    TradeApp._on_unaccept_pressed = function(self)
        if mockState.active and mockState.trade then
            mockState.trade.sender_offer.negotiated = false
            if mockState.trade.current_stage == 'confirmation' then
                mockState.trade.current_stage = 'negotiation'
                mockState.trade.recipient_offer.negotiated = false
                mockState.trade.sender_offer.confirmed = false
                mockState.trade.recipient_offer.confirmed = false
            end
            mockState.trade.offer_version = mockState.trade.offer_version + 1
            self:_overwrite_local_trade_state(mockState.trade)
        else
            return mockState.originalFunctions._on_unaccept_pressed(self)
        end
    end
    
    TradeApp._decline_trade = function(self, silent)
        if mockState.active then
            if self.lock_countdown then
                self.lock_countdown:stop()
            end
            mockState.active = false
            mockState.trade = nil
            mockState.isAddingItem = false
            
            self:_overwrite_local_trade_state(nil)
            UIManager.set_app_visibility('TradeApp', false)
            
            if BackpackApp.reset_hidden_item_tag then
                BackpackApp:reset_hidden_item_tag('TradeApp')
            end
            
            showBlockedTradeRequests()
        else
            return mockState.originalFunctions._decline_trade(self, silent)
        end
    end
end

-- Hook DialogApp to prevent interruptions
local function hookDialogApp()
    if not DialogApp or not DialogApp.dialog then return end
    
    mockState.originalDialogFunction = DialogApp.dialog
    DialogApp.dialog = function(self, dialogData)
        if dialogData and dialogData.text and string.find(dialogData.text, 'has expired!') then
            return 'Okay'
        end
        if dialogData and dialogData.handle == 'trade_request' then
            if mockState.active or CONFIG.BLOCK_REAL_TRADES then
                return 'Decline'
            end
        end
        return mockState.originalDialogFunction(self, dialogData)
    end
end

-- Hook incoming server trade events to allow blocking
local function hookTradeRequestEvent()
    local RouterClient = pcall(function() return load('RouterClient') end) and load('RouterClient')
    if not RouterClient then return end
    
    local tradeRequestEvent = RouterClient.get_event('TradeAPI/TradeRequestReceived')
    if tradeRequestEvent and getconnections then
        pcall(function()
            local originalConnections = getconnections(tradeRequestEvent.OnClientEvent)
            for _, connection in pairs(originalConnections) do
                connection:Disable()
            end
            
            tradeRequestEvent.OnClientEvent:Connect(function(requestingPlayer)
                if CONFIG.BLOCK_REAL_TRADES or mockState.active then
                    table.insert(mockState.blockedTradeRequests, requestingPlayer)
                    return
                end
                
                for _, connection in pairs(originalConnections) do
                    if connection.Function then
                        connection.Function(requestingPlayer)
                    end
                end
            end)
        end)
    end
end

-- Start Mock Trade Session
local function startFakeTrade()
    if mockState.active then return end
    
    mockState.trade = createMockTrade()
    mockState.active = true
    
    UIManager.set_app_visibility('TradeApp', false)
    task.wait(0.2)
    TradeApp:_overwrite_local_trade_state(mockState.trade)
    task.wait(0.3)
    UIManager.set_app_visibility('TradeApp', true)
    
    if TradeApp.refresh_all then
        TradeApp:refresh_all()
    end
end

-- 6. GUI Creation (Premium Glassmorphism Style)
local function createUI()
    local screenGui = Instance.new("ScreenGui")
    screenGui.Name = "FakeTradeControlUI"
    screenGui.ResetOnSpawn = false
    screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    screenGui.Parent = getSafeGuiParent()
    
    local mainFrame = Instance.new("Frame")
    mainFrame.Size = UDim2.new(0, 320, 0, 420)
    mainFrame.Position = UDim2.new(0.5, -160, 0.5, -210)
    mainFrame.BackgroundColor3 = Color3.fromRGB(24, 24, 30)
    mainFrame.BorderSizePixel = 0
    mainFrame.Active = true
    mainFrame.Parent = screenGui
    
    local uiCorner = Instance.new("UICorner")
    uiCorner.CornerRadius = UDim.new(0, 8)
    uiCorner.Parent = mainFrame
    
    local uiStroke = Instance.new("UIStroke")
    uiStroke.Color = Color3.fromRGB(120, 80, 255)
    uiStroke.Thickness = 2
    uiStroke.Parent = mainFrame
    
    -- Dragging Logic
    local UserInputService = game:GetService("UserInputService")
    local dragging, dragInput, dragStart, startPos
    
    mainFrame.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = mainFrame.Position
            
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragging = false
                end
            end)
        end
    end)
    
    mainFrame.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
            dragInput = input
        end
    end)
    
    UserInputService.InputChanged:Connect(function(input)
        if input == dragInput and dragging then
            local delta = input.Position - dragStart
            mainFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end)
    
    -- Title Bar
    local titleBar = Instance.new("Frame")
    titleBar.Size = UDim2.new(1, 0, 0, 35)
    titleBar.BackgroundTransparency = 1
    titleBar.Parent = mainFrame
    
    local titleLabel = Instance.new("TextLabel")
    titleLabel.Size = UDim2.new(0.8, 0, 1, 0)
    titleLabel.Position = UDim2.new(0.05, 0, 0, 0)
    titleLabel.BackgroundTransparency = 1
    titleLabel.Text = "Fake Trade Controller"
    titleLabel.Font = Enum.Font.SourceSansBold
    titleLabel.TextSize = 18
    titleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
    titleLabel.TextXAlignment = Enum.TextXAlignment.Left
    titleLabel.Parent = titleBar
    
    local closeButton = Instance.new("TextButton")
    closeButton.Size = UDim2.new(0.1, 0, 0.8, 0)
    closeButton.Position = UDim2.new(0.85, 0, 0.1, 0)
    closeButton.BackgroundTransparency = 1
    closeButton.Text = "X"
    closeButton.Font = Enum.Font.SourceSansBold
    closeButton.TextSize = 18
    closeButton.TextColor3 = Color3.fromRGB(150, 150, 150)
    closeButton.Parent = titleBar
    
    closeButton.MouseButton1Click:Connect(function()
        screenGui:Destroy()
    end)
    
    local divider = Instance.new("Frame")
    divider.Size = UDim2.new(0.9, 0, 0, 1)
    divider.Position = UDim2.new(0.05, 0, 0, 35)
    divider.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
    divider.BorderSizePixel = 0
    divider.Parent = mainFrame
    
    -- Navigation Tabs
    local tabContainer = Instance.new("Frame")
    tabContainer.Size = UDim2.new(0.9, 0, 0, 25)
    tabContainer.Position = UDim2.new(0.05, 0, 0, 42)
    tabContainer.BackgroundTransparency = 1
    tabContainer.Parent = mainFrame
    
    local contentFrame = Instance.new("Frame")
    contentFrame.Size = UDim2.new(0.9, 0, 0, 335)
    contentFrame.Position = UDim2.new(0.05, 0, 0, 75)
    contentFrame.BackgroundTransparency = 1
    contentFrame.Parent = mainFrame
    
    local tabFrames = {}
    local currentTab = "Settings"
    local tabs = {"Settings", "Spawner", "Actions"}
    local buttons = {}
    
    -- Helper UI Components
    local function createTextBox(parent, labelText, defaultValue, callback)
        local container = Instance.new("Frame")
        container.Size = UDim2.new(1, 0, 0, 45)
        container.BackgroundTransparency = 1
        container.Parent = parent
        
        local label = Instance.new("TextLabel")
        label.Size = UDim2.new(1, 0, 0, 15)
        label.BackgroundTransparency = 1
        label.Text = labelText
        label.Font = Enum.Font.SourceSansSemibold
        label.TextSize = 12
        label.TextColor3 = Color3.fromRGB(180, 180, 180)
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.Parent = container
        
        local box = Instance.new("TextBox")
        box.Size = UDim2.new(1, 0, 0, 25)
        box.Position = UDim2.new(0, 0, 0, 18)
        box.BackgroundColor3 = Color3.fromRGB(35, 35, 45)
        box.BorderSizePixel = 0
        box.Text = tostring(defaultValue)
        box.Font = Enum.Font.SourceSans
        box.TextSize = 14
        box.TextColor3 = Color3.fromRGB(255, 255, 255)
        box.ClearTextOnFocus = false
        box.Parent = container
        
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 4)
        corner.Parent = box
        
        box.FocusLost:Connect(function()
            local oldId = get_identity()
            set_identity(2)
            pcall(callback, box.Text)
            set_identity(oldId)
        end)
        
        return box
    end
    
    local function createToggle(parent, labelText, defaultValue, callback)
        local frame = Instance.new("Frame")
        frame.Size = UDim2.new(1, 0, 0, 30)
        frame.BackgroundTransparency = 1
        frame.Parent = parent
        
        local label = Instance.new("TextLabel")
        label.Size = UDim2.new(0.7, 0, 1, 0)
        label.BackgroundTransparency = 1
        label.Text = labelText
        label.Font = Enum.Font.SourceSansSemibold
        label.TextSize = 14
        label.TextColor3 = Color3.fromRGB(200, 200, 200)
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.Parent = frame
        
        local button = Instance.new("TextButton")
        button.Size = UDim2.new(0.25, 0, 0.8, 0)
        button.Position = UDim2.new(0.75, 0, 0.1, 0)
        button.BackgroundColor3 = defaultValue and Color3.fromRGB(60, 160, 80) or Color3.fromRGB(60, 60, 70)
        button.Text = defaultValue and "ON" or "OFF"
        button.Font = Enum.Font.SourceSansBold
        button.TextSize = 12
        button.TextColor3 = Color3.fromRGB(255, 255, 255)
        button.Parent = frame
        
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 4)
        corner.Parent = button
        
        local state = defaultValue
        button.MouseButton1Click:Connect(function()
            state = not state
            button.BackgroundColor3 = state and Color3.fromRGB(60, 160, 80) or Color3.fromRGB(60, 60, 70)
            button.Text = state and "ON" or "OFF"
            local oldId = get_identity()
            set_identity(2)
            pcall(callback, state)
            set_identity(oldId)
        end)
        
        return frame
    end
    
    local function createButton(parent, text, color, callback)
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1, 0, 0, 35)
        btn.BackgroundColor3 = color
        btn.Text = text
        btn.Font = Enum.Font.SourceSansBold
        btn.TextSize = 15
        btn.TextColor3 = Color3.fromRGB(255, 255, 255)
        btn.Parent = parent
        
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 6)
        corner.Parent = btn
        
        btn.MouseButton1Click:Connect(function()
            local oldId = get_identity()
            set_identity(2)
            pcall(callback)
            set_identity(oldId)
        end)
        
        return btn
    end
    
    -- Setup tabs and scroll viewframes
    for i, tabName in ipairs(tabs) do
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0.32, 0, 1, 0)
        btn.Position = UDim2.new((i-1)*0.34, 0, 0, 0)
        btn.BackgroundColor3 = tabName == currentTab and Color3.fromRGB(120, 80, 255) or Color3.fromRGB(45, 45, 55)
        btn.Text = tabName
        btn.Font = Enum.Font.SourceSansBold
        btn.TextSize = 14
        btn.TextColor3 = Color3.fromRGB(255, 255, 255)
        btn.Parent = tabContainer
        
        local btnCorner = Instance.new("UICorner")
        btnCorner.CornerRadius = UDim.new(0, 4)
        btnCorner.Parent = btn
        
        buttons[tabName] = btn
        
        local frame = Instance.new("ScrollingFrame")
        frame.Size = UDim2.new(1, 0, 1, 0)
        frame.BackgroundTransparency = 1
        frame.ScrollBarThickness = 2
        frame.Visible = tabName == currentTab
        frame.CanvasSize = UDim2.new(0, 0, 1.2, 0)
        frame.Parent = contentFrame
        
        local layout = Instance.new("UIListLayout")
        layout.Padding = UDim.new(0, 8)
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        layout.Parent = frame
        
        tabFrames[tabName] = frame
        
        btn.MouseButton1Click:Connect(function()
            for tName, tFrame in pairs(tabFrames) do
                tFrame.Visible = tName == tabName
                buttons[tName].BackgroundColor3 = tName == tabName and Color3.fromRGB(120, 80, 255) or Color3.fromRGB(45, 45, 55)
            end
            currentTab = tabName
        end)
    end
    
    -- Tab 1: Settings
    local settingsFrame = tabFrames["Settings"]
    local idBox
    
    createTextBox(settingsFrame, "Partner Username", CONFIG.PARTNER_NAME, function(val)
        CONFIG.PARTNER_NAME = val
        task.spawn(function()
            local success, id = pcall(function()
                return Players:GetUserIdFromNameAsync(val)
            end)
            if success and id then
                CONFIG.PARTNER_USER_ID = id
                if idBox then idBox.Text = tostring(id) end
            end
        end)
    end)
    
    idBox = createTextBox(settingsFrame, "Partner UserID", CONFIG.PARTNER_USER_ID, function(val)
        local num = tonumber(val)
        if num then CONFIG.PARTNER_USER_ID = num end
    end)
    
    createToggle(settingsFrame, "Auto Accept / Confirm", CONFIG.AUTO_ACCEPT, function(val)
        CONFIG.AUTO_ACCEPT = val
    end)
    
    createTextBox(settingsFrame, "Auto Accept Delay (s)", CONFIG.AUTO_ACCEPT_DELAY, function(val)
        local num = tonumber(val)
        if num then CONFIG.AUTO_ACCEPT_DELAY = num end
    end)
    
    createTextBox(settingsFrame, "Auto Confirm Delay (s)", CONFIG.AUTO_CONFIRM_DELAY, function(val)
        local num = tonumber(val)
        if num then CONFIG.AUTO_CONFIRM_DELAY = num end
    end)
    
    createToggle(settingsFrame, "Block Real Trades", CONFIG.BLOCK_REAL_TRADES, function(val)
        CONFIG.BLOCK_REAL_TRADES = val
    end)
    
    local spacer1 = Instance.new("Frame")
    spacer1.Size = UDim2.new(1, 0, 0, 5)
    spacer1.BackgroundTransparency = 1
    spacer1.Parent = settingsFrame
    
    createButton(settingsFrame, "Start Fake Trade", Color3.fromRGB(60, 160, 80), function()
        startFakeTrade()
    end)
    
    createButton(settingsFrame, "Decline / Stop Trade", Color3.fromRGB(180, 60, 60), function()
        if mockState.active and mockState.trade then
            TradeApp:_decline_trade()
        end
    end)
    
    -- Tab 2: Spawner
    local spawnerFrame = tabFrames["Spawner"]
    local spawnPetId = "shadow_dragon"
    local isNeon, isMega, isFly, isRide = false, false, false, false
    
    createTextBox(spawnerFrame, "Pet ID (e.g. shadow_dragon, bat_dragon, dog)", spawnPetId, function(val)
        spawnPetId = val
    end)
    
    createToggle(spawnerFrame, "Neon Effect", isNeon, function(val) isNeon = val end)
    createToggle(spawnerFrame, "Mega Neon Effect", isMega, function(val) isMega = val end)
    createToggle(spawnerFrame, "Flyable (F)", isFly, function(val) isFly = val end)
    createToggle(spawnerFrame, "Rideable (R)", isRide, function(val) isRide = val end)
    
    local spacer2 = Instance.new("Frame")
    spacer2.Size = UDim2.new(1, 0, 0, 5)
    spacer2.BackgroundTransparency = 1
    spacer2.Parent = spawnerFrame
    
    createButton(spawnerFrame, "Add to Partner's Offer", Color3.fromRGB(120, 80, 255), function()
        if not mockState.active or not mockState.trade then
            pcall(function()
                if DialogApp and DialogApp.dialog then
                    DialogApp:dialog({text = "Start the fake trade first!", button = "OK"})
                end
            end)
            return
        end
        local item = createMockItem(spawnPetId, isNeon, isMega, isRide, isFly)
        table.insert(mockState.trade.recipient_offer.items, item)
        mockState.trade.offer_version = mockState.trade.offer_version + 1
        mockState.trade.sender_offer.negotiated = false
        mockState.trade.recipient_offer.negotiated = false
        if mockState.trade.current_stage == 'confirmation' then
            mockState.trade.current_stage = 'negotiation'
            mockState.trade.sender_offer.confirmed = false
            mockState.trade.recipient_offer.confirmed = false
        end
        TradeApp:_overwrite_local_trade_state(mockState.trade)
    end)
    
    createButton(spawnerFrame, "Add to My Offer", Color3.fromRGB(80, 80, 90), function()
        if not mockState.active or not mockState.trade then
            pcall(function()
                if DialogApp and DialogApp.dialog then
                    DialogApp:dialog({text = "Start the fake trade first!", button = "OK"})
                end
            end)
            return
        end
        local item = createMockItem(spawnPetId, isNeon, isMega, isRide, isFly)
        table.insert(mockState.trade.sender_offer.items, item)
        mockState.trade.offer_version = mockState.trade.offer_version + 1
        mockState.trade.sender_offer.negotiated = false
        mockState.trade.recipient_offer.negotiated = false
        if mockState.trade.current_stage == 'confirmation' then
            mockState.trade.current_stage = 'negotiation'
            mockState.trade.sender_offer.confirmed = false
            mockState.trade.recipient_offer.confirmed = false
        end
        TradeApp:_overwrite_local_trade_state(mockState.trade)
    end)
    
    -- Tab 3: Actions
    local actionsFrame = tabFrames["Actions"]
    
    createButton(actionsFrame, "Force Partner Accept", Color3.fromRGB(60, 160, 80), function()
        if mockState.active and mockState.trade then
            mockState.trade.recipient_offer.negotiated = true
            if mockState.trade.sender_offer.negotiated then
                mockState.trade.current_stage = 'confirmation'
            end
            mockState.trade.offer_version = mockState.trade.offer_version + 1
            TradeApp:_overwrite_local_trade_state(mockState.trade)
            TradeApp:_lock_trade_for_appropriate_time()
        end
    end)
    
    createButton(actionsFrame, "Force Partner Confirm", Color3.fromRGB(120, 80, 255), function()
        if mockState.active and mockState.trade and mockState.trade.current_stage == 'confirmation' then
            mockState.trade.recipient_offer.confirmed = true
            mockState.trade.offer_version = mockState.trade.offer_version + 1
            TradeApp:_overwrite_local_trade_state(mockState.trade)
            
            if mockState.trade.sender_offer.confirmed then
                task.spawn(function()
                    task.wait(0.5)
                    pcall(function()
                        if DialogApp and DialogApp.dialog then
                            DialogApp:dialog({text = "Trade completed successfully! (Fake Trade)", button = "OK"})
                        end
                    end)
                    TradeApp:_decline_trade()
                end)
            end
        end
    end)
    
    createButton(actionsFrame, "Force Partner Decline / Cancel", Color3.fromRGB(180, 60, 60), function()
        if mockState.active and mockState.trade then
            TradeApp:_decline_trade()
        end
    end)
end

-- 7. Initialization
local function initFakeTradeSystem()
    print("Loading Fake Trade System...")
    local loaded = false
    for i = 1, 10 do
        if getServices() then
            loaded = true
            break
        end
        task.wait(1.0)
    end
    
    if loaded then
        local success, err = pcall(function()
            hookTradeFunctions()
            hookDialogApp()
            hookTradeRequestEvent()
            createUI()
        end)
        
        if success then
            print("Fake Trade System loaded successfully! If you don't see the menu, check if your executor supports GUI creation.")
        else
            warn("Error during Fake Trade System initialization: " .. tostring(err))
        end
    else
        warn("Failed to load Adopt Me! services. Are you in game?")
    end
end

-- Wrap everything in Identity 2 to perfectly emulate a LocalScript and avoid React poisoning
task.spawn(function()
    local oldId = get_identity()
    pcall(function() set_identity(2) end)
    
    initFakeTradeSystem()
    
    pcall(function() set_identity(oldId) end)
end)
