// Запуск: node tests/test_js.js
const fs = require("fs"), path = require("path"), assert = require("assert")
function load(name, names) {
    const src = fs.readFileSync(path.join(__dirname, "../shell/js", name), "utf8").replace(/^\.pragma library/m, "")
    return new Function(src + "; return {" + names + "}")()
}
const net = fs.readFileSync(path.join(__dirname, "../settings-ui/pages/Net.js"), "utf8").replace(/^\.pragma library/m, "")
const N = new Function(net + "; return { fields, networks, devices }")()
assert.deepStrictEqual(N.fields("*:70:WPA2:дом\\:5G"), ["*", "70", "WPA2", "дом:5G"])
assert.deepStrictEqual(N.networks(" :40:WPA2:a\n*:30:WPA2:a\n :90::b\n :10:WPA2:").map(n => [n.ssid, n.active, n.secure]),
    [["a", true, true], ["b", false, false]])
assert.deepStrictEqual(N.devices("Device AA:BB:CC:DD:EE:0F Мои наушники\nмусор"), [{ mac: "AA:BB:CC:DD:EE:0F", name: "Мои наушники" }])
const S = load("Search.js", "layoutSwap, calc, rank, frequent, remember")
const T = load("Tiles.js", "pack, drop, remove, ungroup")
const D = load("Dock.js", "items, covered")
const entries = { kitty: { id: "kitty", icon: "kitty" }, files: { id: "files", icon: "folder" } }
const docked = D.items(["kitty", "missing"], [{ appId: "files" }, { appId: "kitty" }, { appId: "game" }, { appId: "kitty" }], name => entries[name] || null)
assert.deepStrictEqual(docked.map(i => [i.key, i.icon, i.windows.length]), [["kitty", "kitty", 2], ["files", "folder", 1], ["game", "game", 1]])
const area = { left: 0.3, right: 0.7, top: 0.9 }
const at = (x, y, w, h, space = 0) => D.covered([{ space, x, y, w, h }], 0, area)
assert.deepStrictEqual([at(0.2, 0.2, 0.5, 0.5), at(0, 0, 1, 1), at(0, 0.5, 0.2, 0.5), at(0.6, 0.6, 0.3, 0.35), at(0, 0, 1, 1, 1)],
    [false, true, false, true, false])

const apps = [{ name: "Files", id: "files" }, { name: "Firefox", id: "firefox" }, { name: "Profile Editor", id: "profile" }]
const now = Date.now()
let usage = {}
for (let i = 0; i < 20; i++) usage = S.remember(usage, "firefox", now)
assert.strictEqual(S.rank("fi", apps, 10, {}, now)[0].name, "Files")
assert.strictEqual(S.rank("fi", apps, 10, usage, now)[0].name, "Firefox")
assert.strictEqual(S.rank("ашку", apps, 10, {}, now)[0].name, "Firefox")
for (let i = 0; i < 99; i++) usage = S.remember(usage, "profile", now)
assert.strictEqual(S.rank("fir", apps, 10, usage, now)[0].name, "Firefox")
assert.deepStrictEqual(S.frequent(apps, usage, 2, now).map(a => a.id), ["profile", "firefox"])
assert.strictEqual(S.calc("2+2*2"), "6")
assert.strictEqual(S.calc("process.exit()"), null)

const tiles = [{ type: "clock" }, { type: "weather" }, { type: "app", id: "a" }, { type: "app", id: "b" }]
assert.deepStrictEqual(T.pack(tiles, 4).places.map(p => [p.x, p.y]), [[0, 0], [2, 0], [0, 2], [1, 2]])
let next = T.drop(tiles, 3, 0.5, 2.5, 4)          // b на середину a: группа
assert.deepStrictEqual(next[2], { type: "group", name: "Группа", items: ["a", "b"] })
assert.strictEqual(T.ungroup(next, 2).length, 4)
next = T.drop(tiles, 3, 0.05, 2.5, 4)             // b к краю a: встаёт перед ней
assert.deepStrictEqual(next.slice(2).map(t => t.id), ["b", "a"])
assert.strictEqual(T.drop(tiles, 0, 3.5, 6, 4)[3].type, "clock")
assert.deepStrictEqual(T.drop(tiles, 0, 0.5, 0.5, 4), tiles)
assert.strictEqual(T.remove(tiles, 0).length, 3)
assert.strictEqual(tiles.length, 4)
console.log("all ok")
