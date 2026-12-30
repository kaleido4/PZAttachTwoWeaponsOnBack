-- A hotbar mod below this one in the mod list can replace ISHotbar functions
-- with its own instead of calling the ones before it, which drops everything
-- that hooked them earlier. Here the vanilla functions are put back once every
-- file has loaded, as such a mod would, before OnGameBoot.
dofile(ROOT .. "/tests/harness.lua")
dofile(VANILLA .. "shared/NPCs/AttachedLocations.lua")
dofile(VANILLA .. "client/Hotbar/ISHotbarAttachDefinition.lua")
dofile(VANILLA .. "client/Hotbar/ISHotbar.lua")
dofile(VANILLA .. "shared/TimedActions/ISAttachItemHotbar.lua")
dofile(VANILLA .. "client/TimedActions/ISDetachItemHotbar.lua")
local vanilla = {}
for _, name in ipairs({ "loadPosition", "update", "haveThisSlot", "refresh", "canBeAttached", "attachItem" }) do
    vanilla[name] = ISHotbar[name]
end
MODEL_SCRIPTS = loadCharacterModels()
dofile(MOD .. "shared/AttachTwoWeaponsOnBack/ATWOB_Shared.lua")
dofile(MOD .. "client/AttachTwoWeaponsOnBack/ATWOB_Hotbar.lua")
for name, fn in pairs(vanilla) do ISHotbar[name] = fn end
fire("OnGameBoot")

print("ATWOB compatibility: a mod that replaces the hotbar's functions")

test("the slot is there and stays when worn items change", function()
    local chr = newCharacter()
    local hotbar = newHotbar(chr)
    hotbar:update()
    eq(slotTypes(hotbar), "Back,ATWOB_Back2", "a new character")
    local gun = chr:addItem(newItem("Rifle", { name = "Shotgun" }))
    attach(hotbar, gun, 2)
    chr:wear(newBelt())
    chr:wear(newBackpack())
    clothingUpdated(hotbar)
    eq(slotTypes(hotbar), "Back,ATWOB_Back2,SmallBeltLeft,SmallBeltRight", "with a belt")
    eq(gun:getAttachedToModel(), "ATWOB Rifle On Back with Bag", "shotgun with a bag")
    checkModel(hotbar)
end)

test("the slot is back when the next session loads", function()
    local chr = newCharacter()
    local hotbar = newHotbar(chr)
    local gun = chr:addItem(newItem("Rifle", { name = "Shotgun" }))
    attach(hotbar, gun, 2)
    chr.attached = {}
    hotbar = newHotbar(chr)
    hotbar:update()
    eq(slotTypes(hotbar), "Back,ATWOB_Back2", "slots")
    eq(hotbar.attachedItems[2], gun, "shotgun on Back Extra")
    checkModel(hotbar)
end)

finish("ATWOB compatibility: replaced functions")
