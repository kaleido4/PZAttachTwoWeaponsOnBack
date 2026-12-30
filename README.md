# Carry 2 weapons on back

Project Zomboid (Build 42) mod that lets you carry two weapons on your back, like a shotgun and a crowbar, each on its own hotbar key.

```
[1 Back: Crowbar] [2 Back Extra: Shotgun] [3 Belt Left] [4 Belt Right] ...
```

- "Back Extra" sits right after "Back" (key 2). Belts, holsters and other slots move up one.
- It takes every item the vanilla back slot takes: rifles and shotguns, axes, bats, crowbars, swords, shovels, rackets, pans, guitars.
- The second item is mirrored across the back, so the two cross instead of clipping into each other.
- With a backpack on, both go beside the bag, one on each side. Guitars come off, like in vanilla.
- Can be added to existing saves: the slots after Back move up one and keep their items.
- Before removing the mod, take the item off Back Extra.

## Sandbox options

| Option | Values | Default |
|---|---|---|
| Required Strength Level | 0-10 | 0 |

The Strength level a character needs for Back Extra; 0 means every character has it from the start. Strength is the skill that sets how much a character can carry. Only the level in the Skills panel counts (`getPerkLevel`, which both read): moodles like hunger, starving or nicotine withdrawal do not change it. In B42.21 that level only goes down through the XP decay below or debug and admin tools, since `XP.AddXP` takes a level away only when XP drops under the level's threshold, and the decay is the only thing that removes Strength or Fitness XP. The slot shows up when the level is reached and goes away if Strength drops below it: its item then comes off the back and stays in the inventory, and the slot comes back once Strength is trained back up. That is rare: the game only takes Strength XP from a character who has not trained it for about 7 in-game weeks, 1 XP every 20 in-game hours (`XpUpdate.everyTenMinutes`, B42.21). This is checked when the hotbar is made and in its `update()`, which runs every frame, so the slot follows right away. During a timed action, which may be about to use a slot index, it waits until the action is done.

## How it works

### Locations

A character holds one item per attached location ("Rifle On Back", "Blade On Back", ...), and the vanilla back slot uses them all, so the second slot needs its own: an item put on a vanilla location would knock the first one off the model. Every vanilla back location, and every "with Bag" one, gets a twin named `ATWOB <location>` (`ATWOB_Shared.lua`). They are made in `shared/` because the server checks locations too: in B42 the client sends attached items to the server (`GameCharacterAttachedItemPacket`), which fails with "no such location" on one it does not know.

Each twin points at a new model attachment, made at boot from the vanilla one mirrored across the spine, on every model that has the vanilla back attachments: the vanilla bodies (`Base.FemaleBody`, `Base.MaleBody`), and the models body mods draw characters with instead (`HumanVisual:setForceModelScript`; any body mod has to carry the vanilla back attachments for the vanilla back slot to work). A model without them would draw a Back Extra item at its root, between the legs. The model a player is drawn with is also checked in the hotbar's `update()`, in case a body mod picks it, or scripts are loaded again, after boot; a line in `console.txt` says when a model other than the vanilla bodies got them. Only clients make them: a server does not draw models. Left and right attachments on the body differ by the sign of Y (`belt_left`/`belt_right` on the pelvis, `webbing_left`/`webbing_right` on the spine, `backpack_left` on the back bone), so the mirror flips the Y offset.

A model cannot be mirrored, only turned, so the item is also turned over across one of its own directions. On the back bone X points out of the back, Y to the side and Z up; the game rotates about X, then Y, then Z (`rotateXYZ` in `ModelInstanceRenderData.makeAttachmentTransform`). The direction picked runs across the item's length (the model's own Y, which is along the item) and lies in the back, worked out from each attachment's rotation. Then every part of the item stays exactly as far out of the back as on the first back slot, and its length is mirrored; the item is only flipped across its own length line, which looks the same for most items.

| | offset | rotate |
|---|---|---|
| `rifle_back` (vanilla) | 0.008 -0.102 0.061 | -49 11 0 |
| `atwob_rifle_back` | 0.008 0.102 0.061 | -131 11 0 |

Two earlier attempts and what they did in game:

- Flipping the rotations about X and Z (`-x, y, -z`) also flips the item's length: with a bag on, a crowbar on Back Extra stood up over the head instead of hanging down beside the bag.
- Turning the item over across its own X (`-x, y, 180 - z`, which is also how the game's right and left belt attachments relate) turns it over across the direction out of the back. A crowbar or a shotgun is thin that way, so it looked right, but whatever stands out from the back went into the body: a frying pan came out of the chest.

An item's own model can also have an attachment with the same name: the game looks for the location's attachment name on the body and on the item (`AttachedModelNames.initFrom`), and draws the item at bone × body attachment × inverse of item attachment × mesh (`transformToParent`). In vanilla only `FryingPanForged` has them (`fryingpan_back` turns its hand mesh 90° about Y), weapon mods can have more. Those get a Back Extra copy, unchanged and with no bone; without it, such an item on Back Extra would be drawn without its own placement. The body attachment already keeps every part of the item as far out of the back, whatever the item's own attachment does.

In vanilla a crowbar (`blade_back`, -61 0 0) and a shotgun (`rifle_back`, -49 11 0) sit at almost the same angle, so mirroring is what keeps them apart. The values are read from the game's attachments when the game starts, so they follow any changes to the vanilla ones. If a model attachment cannot be made, the twin location falls back to the vanilla attachment: the slot still works, and the two items overlap.

### Hotbar

`ISHotbar` and the attach action are hooked, not copied (`ATWOB_Hotbar.lua`). All hooks go in at `OnGameBoot`, once every mod has loaded, so another mod that replaces one of these functions cannot drop the slot, whatever the mod list's order (`tests/test_compat_replaced.lua`). The game fires that event at startup and after every Lua reload (`Core.ResetLua`), so also when a save or a server switches mods.

- **`haveThisSlot`**: `refresh()` drops every slot that is not the back slot or one a worn item provides. It checks that through `haveThisSlot(type, list)`, the only call with a list, so the hook keeps "Back Extra" there, like the back slot.
- **`loadPosition`**: adds "Back Extra" after "Back" on a new character, and to saves made without the mod, or takes it away when the character is below the required Strength. Items save both their slot number and their slot type, so the items on the slots that moved get their number back from their type (and are synced in MP). The same happens in `update` when the slot comes or goes while playing.
- **`refresh`**: does two things the vanilla one does not.
  - When worn items change, vanilla puts every hotbar item on the back again, also one in the hands, and `update` only takes that one off once no action is running. During a reload the gun was then in the hands and on the back, with or without this mod. The hook takes it off right away. An item in the hands that is already on the back is being put away, and stays there.
  - Vanilla's `update` drops any item whose slot number points at a slot that cannot hold it, and other hotbar mods can mix the numbers up. After every refresh, items whose number does not match their slot type get their number back from their type.
- **`attachItem` / `canBeAttached`**: vanilla moves back items beside a worn bag only for slots named "Back" (the bag's `AttachmentReplacement`). "Back Extra" is not named "Back", or vanilla would use the same bag locations as the first slot. The hook does the same move with the mirrored "with Bag" locations, and refuses items that cannot be on the back with a bag (guitars). The attach action's `complete` and `perform` are hooked too: while an item goes on Back Extra, the hooked code sees an empty bag list (`hotbar.replacements`), so another mod cannot move the item a second time. Vanilla only reads that list for the slot named "Back", so it does not see the difference.

The slot's type is still `ATWOB_Back2`, its first name: characters and items save it, so changing it would empty the slot in every save.


The slot's item types are copied from the vanilla back slot at boot, so items other mods add to it work on "Back Extra" too, as long as they use a vanilla back location.

### Compatibility

- **Reorder The Hotbar** (workshop 2903771337) replaces `refresh`. Before a full refresh (whenever worn items change, and when loading) it moves every slot except "Back" and the worn items' slots to the end, since those are about to be removed. Back Extra stays, so its `reorderTheHotbar` then sorts the slots back into the player's order, but matches the items to them by their old numbers. With a belt on, the Back Extra item and the belt items then pointed at the wrong slots and came off the hotbar. The `refresh` hook above puts them back, and `tests/test_compat.lua` runs that mod's own code when it is installed.
- **Alice's Weapon Sling** (workshop 3775549570) replaces `attachItem` and the attach action, and with a bag on moves every item whose location has " Back" in its name beside the bag, not only on the slot named "Back". Back Extra's locations are named `ATWOB ... On Back ...`, so it moved Back Extra's items to the vanilla bag locations, on the same side as the first back slot. The empty bag list above keeps them on the mirrored ones, whichever of the two mods is higher in the mod list; the sling's own slots still go beside the bag. `tests/test_compat_sling.lua` and `test_compat_sling_first.lua` run its hotbar code in both orders when it is installed.
- **Equipment UI** wraps `refresh` and calls the original, so it works as is.

## Layout

```
Contents/mods/PZAttachTwoWeaponsOnBack/
  42/mod.info
  common/media/lua/
    shared/AttachTwoWeaponsOnBack/ATWOB_Shared.lua   locations and model attachments
    client/AttachTwoWeaponsOnBack/ATWOB_Hotbar.lua   the "Back Extra" hotbar slot
    shared/Translate/EN/IG_UI.json
    shared/Translate/EN/Sandbox.json
  common/media/sandbox-options.txt
tests/                                               Kahlua test runner and tests
```

## Tests

```
tests/run_tests.sh
```

The tests run on Kahlua from the game's jar and load the vanilla hotbar code (`ISHotbar`, the attach and detach actions, the slot and location definitions) and the body models from the game folder, so they check the mod against the game's own code. `test_compat_replaced.lua` stands in for a mod that replaces the hotbar functions. `test_compat.lua` and `test_compat_sling*.lua` also load other hotbar mods from the Steam Workshop folder next to the game, and skip them when they are not installed. Set `PZ_DIR` if the game is not in `D:/Games/Steam/steamapps/common/ProjectZomboid`.
