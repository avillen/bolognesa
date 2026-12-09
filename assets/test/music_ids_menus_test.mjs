import test from "node:test"
import assert from "node:assert/strict"
import {isPositiveId} from "../js/music/player/model/ids.mjs"
import {closeMenus, closeMenusOutside} from "../js/music/player/ui/menus.mjs"

test("only positive safe integers are ids", () => {
  for (const id of [1, 42, Number.MAX_SAFE_INTEGER]) assert.equal(isPositiveId(id), true)
  for (const id of [0, -1, 1.5, Number.MAX_SAFE_INTEGER + 1, "1", null, undefined, NaN]) assert.equal(isPositiveId(id), false)
})

function fakeMenu(inside = []) {
  const focused = []
  return {open: true, focused, contains: node => inside.includes(node), querySelector: () => ({focus: () => focused.push("summary")})}
}
const rootOf = menus => ({querySelectorAll: () => menus})

test("closeMenus closes every open menu but the kept one and counts them", () => {
  const [a, b] = [fakeMenu(), fakeMenu()]
  assert.equal(closeMenus(rootOf([a, b]), {keep: a}), 1)
  assert.deepEqual([a.open, b.open], [true, false])
  assert.deepEqual(b.focused, [])
})

test("closeMenus returns focus to the summary when asked", () => {
  const menu = fakeMenu()
  assert.equal(closeMenus(rootOf([menu]), {restoreFocus: true}), 1)
  assert.deepEqual(menu.focused, ["summary"])
})

test("closeMenus tolerates a root without menus", () => {
  assert.equal(closeMenus({}), 0)
})

test("closeMenusOutside keeps the menu that holds the target", () => {
  const target = {}
  const [inside, outside] = [fakeMenu([target]), fakeMenu()]
  closeMenusOutside(rootOf([inside, outside]), target)
  assert.deepEqual([inside.open, outside.open], [true, false])
})
