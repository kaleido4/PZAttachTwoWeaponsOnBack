--[[
    Carry 2 weapons on back: the "Back Extra" slot on the hotbar.

    It takes the same items as the vanilla back slot and puts them on the
    mirrored locations from ATWOB_Shared.lua, on the left of the back.

    ISHotbar and the attach action are hooked, not copied: every function in
    the tables below gets the function it hooks as its first argument. They all
    go in at OnGameBoot, once every mod has loaded, so a mod that replaces one
    of those functions cannot drop the slot, whatever the mod list's order.
--]]

require "Hotbar/ISHotbar"
require "Hotbar/ISHotbarAttachDefinition"
require "TimedActions/ISAttachItemHotbar"

-- Saved on characters and items: changing it would empty the slot in every save.
ATWOB.SLOT_TYPE = "ATWOB_Back2"

-- Not named "Back": vanilla would then put its items on the vanilla bag
-- locations, where the back slot's items go.
local slotDef = {
    type = ATWOB.SLOT_TYPE,
    name = "Back Extra",
    animset = "back",
    attachments = {},
}
table.insert(ISHotbarAttachDefinition, slotDef)
ATWOB.slotDef = slotDef

local function isOurs(def)
    return def ~= nil and def.type == ATWOB.SLOT_TYPE
end

-- Takes every item type the vanilla back slot takes (other mods can add some),
-- as long as its location has a mirror.
function ATWOB.syncSlotDef()
    local attachments = {}
    for _, def in ipairs(ISHotbarAttachDefinition) do
        if def.type == "Back" then
            for attachmentType, location in pairs(def.attachments) do
                if ATWOB.BACK_LOCATIONS[location] then
                    attachments[attachmentType] = ATWOB.mirrorLocation(location)
                end
            end
        end
    end
    slotDef.attachments = attachments
end

ATWOB.syncSlotDef()

-- Where an item goes on our slot: with a bag on, the mirror of the vanilla bag
-- location, or "null" when it cannot be on the back with a bag (guitars).
function ATWOB.getLocation(hotbar, item, location)
    local replacement = hotbar.replacements and hotbar.replacements[item:getAttachmentType()]
    if replacement == "null" then
        return "null"
    end
    if replacement and ATWOB.BACK_LOCATIONS[replacement] then
        return ATWOB.mirrorLocation(replacement)
    end
    return location
end

-- Sandbox: the Strength level needed for our slot. 0 (the default): everyone has it.
function ATWOB.isUnlocked(chr)
    local vars = SandboxVars and SandboxVars.PZAttachTwoWeaponsOnBack
    return chr:getPerkLevel(Perks.Strength) >= (vars and vars.RequiredStrength or 0)
end

---------------------------------------------------------------------------
-- The slot and its items
---------------------------------------------------------------------------

-- Numbers the slots from 1 again, with ours right after the back slot (key 2)
-- or without it. The slots after it move by one.
local function layOutSlots(hotbar, withOurs)
    local order = {}
    for index in pairs(hotbar.availableSlot) do
        table.insert(order, index)
    end
    table.sort(order)
    local slots, place = {}, nil
    for _, index in ipairs(order) do
        local slot = hotbar.availableSlot[index]
        if slot.slotType ~= ATWOB.SLOT_TYPE then
            table.insert(slots, slot)
            place = place or (slot.slotType == "Back" and #slots + 1)
        end
    end
    if withOurs then
        table.insert(slots, place or #slots + 1, { slotType = slotDef.type, name = slotDef.name, def = slotDef })
    end
    hotbar.availableSlot = slots
end

-- Changes an item's place on the hotbar, for the other players too.
local function setPlace(hotbar, item, index, slotType, location)
    item:setAttachedSlot(index)
    item:setAttachedSlotType(slotType)
    item:setAttachedToModel(location)
    if isClient() then
        syncItemFields(hotbar.chr, item)
    end
end

-- An item saves the number of its slot and the slot's type. Once slots moved,
-- the number is wrong and the type still right, so it gives the number back.
local function renumberItems(hotbar)
    local numberOf = {}
    for index, slot in pairs(hotbar.availableSlot) do
        numberOf[slot.slotType] = index
    end
    local items = hotbar.chr:getInventory():getItems()
    for i = 0, items:size() - 1 do
        local item = items:get(i)
        local slotType, number = item:getAttachedSlotType(), item:getAttachedSlot()
        local slot, index = hotbar.availableSlot[number], slotType and numberOf[slotType]
        if index and number > -1 and not (slot and slot.slotType == slotType) then
            setPlace(hotbar, item, index, slotType, item:getAttachedToModel())
        end
    end
end

-- Our item comes off the back and stays in the inventory.
local function takeItemOff(hotbar)
    local items = hotbar.chr:getInventory():getItems()
    for i = 0, items:size() - 1 do
        local item = items:get(i)
        if item:getAttachedSlotType() == ATWOB.SLOT_TYPE then
            hotbar.chr:removeAttachedItem(item)
            setPlace(hotbar, item, -1, nil, nil)
        end
    end
    -- The inventory window lists the item with the equipped ones until it is
    -- rebuilt; the vanilla detach action asks for that the same way.
    ISInventoryPage.renderDirty = true
end

-- Adds or takes away our slot to match the Strength requirement. Returns
-- whether it did.
local function followStrength(hotbar)
    local unlocked = ATWOB.isUnlocked(hotbar.chr)
    if unlocked == (hotbar:getThisSlotIndex(ATWOB.SLOT_TYPE) ~= nil) then
        return false
    end
    if not unlocked then
        takeItemOff(hotbar)
    end
    layOutSlots(hotbar, unlocked)
    renumberItems(hotbar)
    return true
end

-- Whether an item is on a slot of another type than the one it saved.
local function isMixedUp(hotbar)
    for index, item in pairs(hotbar.attachedItems) do
        local slot = hotbar.availableSlot[index]
        local slotType = item:getAttachedSlotType()
        if slotType and not (slot and slot.slotType == slotType) then
            return true
        end
    end
    return false
end

-- The model the character is drawn with needs the mirrored attachments: a body
-- mod can draw characters with its own model (HumanVisual:setForceModelScript),
-- and scripts can be loaded again after boot. Each model is checked once.
local checkedModels = {}
local function checkModel(chr)
    local visual = chr.getHumanVisual and chr:getHumanVisual()
    local script = visual and visual:getModelScript()
    if script and not checkedModels[script] then
        checkedModels[script] = true
        if ATWOB.addMirrors(script) > 0 then
            chr:resetModelNextFrame()
        end
    end
end

-- Our slot already put its item beside the bag (ATWOB.getLocation). Some mods
-- move every item whose location has " Back" in its name beside the bag, not
-- only on the slot named "Back" like vanilla: Alice's Weapon Sling then puts it
-- on the vanilla bag location, on the back slot's side. While an item goes on
-- our slot, they see an empty bag list; vanilla does not read it for our slot.
local function withoutBagList(hotbar, fn, ...)
    local replacements = hotbar.replacements
    local empty = {}
    hotbar.replacements = empty
    local ok, result = pcall(fn, ...)
    -- Unless the list was made again in the meantime.
    if hotbar.replacements == empty then
        hotbar.replacements = replacements
    end
    if not ok then
        error(result, 0)
    end
    return result
end

---------------------------------------------------------------------------
-- Hooks
---------------------------------------------------------------------------

local hotbarHooks = {}

-- A new character gets our slot, and so does a save from before the mod.
function hotbarHooks.loadPosition(vanilla, hotbar)
    vanilla(hotbar)
    if not followStrength(hotbar) then
        renumberItems(hotbar)
    end
end

-- Strength, and the sandbox option, can change while playing: the slot follows
-- on the next frame. Not during a timed action, which may be about to use a
-- slot number.
function hotbarHooks.update(vanilla, hotbar)
    checkModel(hotbar.chr)
    local actions = ISTimedActionQueue.queues[hotbar.chr]
    if not (actions and #actions.queue > 0) and followStrength(hotbar) then
        hotbar:reloadIcons()
        hotbar:savePosition()
    end
    return vanilla(hotbar)
end

-- refresh() drops every slot that is neither the back slot nor in its list of
-- the ones worn items provide. It is the only caller that passes a list.
function hotbarHooks.haveThisSlot(vanilla, hotbar, slotType, provided)
    local isRefresh = provided ~= nil and provided ~= hotbar.availableSlot
    return isRefresh and slotType == ATWOB.SLOT_TYPE or vanilla(hotbar, slotType, provided)
end

function hotbarHooks.refresh(vanilla, hotbar)
    local chr = hotbar.chr
    -- When worn items changed, refresh() puts every hotbar item on the back
    -- again, also one in the hands. Vanilla's update() takes that one off, but
    -- not before the running actions are done: during a reload, the gun was in
    -- the hands and on the back. One that is already on the back is being put
    -- away, and stays there.
    local inHands = {}
    for _, item in pairs(hotbar.attachedItems) do
        if chr:isEquipped(item) and not chr:getAttachedItems():getLocation(item) then
            table.insert(inHands, item)
        end
    end
    vanilla(hotbar)
    for _, item in ipairs(inHands) do
        chr:removeAttachedItem(item)
    end
    -- Another hotbar mod can move slots and leave items on the wrong number, and
    -- update() then drops every item whose slot cannot hold it. Reorder The
    -- Hotbar does it whenever worn items change: it only expects "Back" to stay,
    -- moves ours to the end, then sorts the slots back before matching the items
    -- to them by their old numbers.
    if isMixedUp(hotbar) then
        renumberItems(hotbar)
        hotbar:reloadIcons()
        if ReorderTheHotbar_Mod then
            -- It also keeps each slot's item on the slot, for dragging slots around.
            for index, slot in pairs(hotbar.availableSlot) do
                slot.item = hotbar.attachedItems[index]
            end
        end
    end
end

function hotbarHooks.canBeAttached(vanilla, hotbar, slot, item)
    if slot and isOurs(slot.def) and ATWOB.getLocation(hotbar, item, nil) == "null" then
        return false
    end
    return vanilla(hotbar, slot, item)
end

-- With a bag on, vanilla moves back items beside it, but only for slots named
-- "Back". Ours does the same with the mirrored "with Bag" locations.
function hotbarHooks.attachItem(vanilla, hotbar, item, location, index, def, doAnim)
    if not isOurs(def) then
        return vanilla(hotbar, item, location, index, def, doAnim)
    end
    location = ATWOB.getLocation(hotbar, item, location)
    -- Vanilla only checks for "null" without the animation.
    if doAnim and location == "null" then
        return
    end
    return withoutBagList(hotbar, vanilla, hotbar, item, location, index, def, doAnim)
end

-- The action attaches the item when it is done; a mod can look for the bag there too.
local function finishAttaching(vanilla, action, ...)
    if action.hotbar and isOurs(action.slotDef) then
        return withoutBagList(action.hotbar, vanilla, action, ...)
    end
    return vanilla(action, ...)
end

local attachActionHooks = { complete = finishAttaching, perform = finishAttaching }

local function install(class, hooks)
    for name, hook in pairs(hooks) do
        local vanilla = class[name]
        if vanilla then
            class[name] = function(...)
                return hook(vanilla, ...)
            end
        end
    end
end

Events.OnGameBoot.Add(function()
    ATWOB.syncSlotDef()
    if not ATWOB.hooksInstalled then
        ATWOB.hooksInstalled = true
        install(ISHotbar, hotbarHooks)
        install(ISAttachItemHotbar, attachActionHooks)
    end
end)
