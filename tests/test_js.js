// Запуск: node tests/test_js.js
const fs = require("fs"), path = require("path"), assert = require("assert")
function load(name, names) {
    const src = fs.readFileSync(path.join(__dirname, "../shell/js", name), "utf8").replace(/^\.pragma library/m, "")
    return new Function(src + "; return {" + names + "}")()
}
const net = fs.readFileSync(path.join(__dirname, "../settings-ui/pages/Net.js"), "utf8").replace(/^\.pragma library/m, "")
const N = new Function(net + "; return { fields, networks, devices, links, details, saved }")()
assert.deepStrictEqual(N.fields("*:70:WPA2:дом\\:5G"), ["*", "70", "WPA2", "дом:5G"])
assert.deepStrictEqual(N.networks(" :40:WPA2:a\n*:30:WPA2:a\n :90::b\n :10:WPA2:").map(n => [n.ssid, n.active, n.secure]),
    [["a", true, true], ["b", false, false]])
assert.deepStrictEqual(N.devices("Device AA:BB:CC:DD:EE:0F Мои наушники\nмусор"), [{ mac: "AA:BB:CC:DD:EE:0F", name: "Мои наушники" }])
assert.deepStrictEqual(N.networks("*:80:WPA2:a:270 Mbit/s:5180 MHz").map(n => [n.rate, n.frequency]), [["270 Mbit/s", "5180 MHz"]])
assert.deepStrictEqual(N.links("ethernet:unavailable:enp1s0:\nwifi:connected:wlan0:дом\\:5G\nloopback:connected (externally):lo:lo"),
    { wifi: { device: "wlan0", state: "connected", connection: "дом:5G" }, wired: { device: "enp1s0", state: "unavailable", connection: "" } })
assert.deepStrictEqual(N.details("IP4.ADDRESS[1]:192.168.1.5/24\nIP4.GATEWAY:192.168.1.1\nIP4.DNS[1]:1.1.1.1\nIP4.DNS[2]:8.8.8.8\n"),
    { address: "192.168.1.5/24", gateway: "192.168.1.1", dns: "1.1.1.1, 8.8.8.8" })
assert.deepStrictEqual(N.saved("дом:802-11-wireless\nкабель:802-3-ethernet"), ["дом"])
const hw = fs.readFileSync(path.join(__dirname, "../settings-ui/pages/System.js"), "utf8").replace(/^\.pragma library/m, "")
const H = new Function(hw + "; return { cpu, gpu, parse }")()
assert.strictEqual(H.cpu("Intel(R) Pentium(R) CPU 6405U @ 2.40GHz"), "Intel Pentium 6405U")
assert.strictEqual(H.cpu("12th Gen Intel(R) Core(TM) i5-12450H"), "Intel Core i5-12450H")
assert.strictEqual(H.cpu("AMD Ryzen 5 5500U with Radeon Graphics"), "AMD Ryzen 5 5500U")
assert.strictEqual(H.cpu("AMD Ryzen 7 5800X 8-Core Processor"), "AMD Ryzen 7 5800X")
assert.strictEqual(H.gpu("Intel Corporation Comet Lake-U GT2 [UHD Graphics] (rev 02)"), "Intel UHD Graphics")
assert.strictEqual(H.gpu("Advanced Micro Devices, Inc. [AMD/ATI] Lucienne (rev c1)"), "AMD Lucienne")
assert.strictEqual(H.gpu("NVIDIA Corporation GA106M [GeForce RTX 3060 Mobile / Max-Q] (rev a1)"), "NVIDIA GeForce RTX 3060 Mobile / Max-Q")
assert.strictEqual(H.gpu("Red Hat, Inc. Virtio 1.0 GPU (rev 01)"), "Red Hat, Inc. Virtio 1.0 GPU")
assert.strictEqual(H.parse("host=a\ngpu=Intel Corporation HD Graphics 620\ngpu=NVIDIA Corporation GM108M [GeForce 940MX]\n").gpu,
    "Intel HD Graphics 620\nNVIDIA GeForce 940MX")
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
const screensSrc = fs.readFileSync(path.join(__dirname, "../settings-ui/pages/Displays.js"), "utf8").replace(/^\.pragma library/m, "")
const M = new Function(screensSrc + "; return { parse, size, resolutions, rates, snap, store }")()
const mode = (width, height, refresh, current) => ({ width, height, refresh, current })
const found = M.parse(JSON.stringify([
    { name: "eDP-1", enabled: true, scale: 1.25, position: { x: 0, y: 0 }, modes: [mode(1920, 1080, 60.01, true), mode(1280, 720, 60)] },
    { name: "HDMI-A-1", enabled: true, position: { x: 1536, y: 0 }, modes: [mode(2560, 1440, 144, true), mode(2560, 1440, 59.95)] }]))
assert.deepStrictEqual(M.size(found[0]), { w: 1536, h: 864 })
assert.deepStrictEqual(M.resolutions(found[0]), ["1920x1080", "1280x720"])
assert.deepStrictEqual(M.rates(found[1], 2560, 1440), [144, 59.95])
// брошенный левее встаёт вплотную слева и ровняется по верху, внахлёст не остаётся
assert.deepStrictEqual(M.snap(found, 1, -2400, 40), { x: -2560, y: 0 })
assert.deepStrictEqual(M.snap(found, 1, 100, 900), { x: 0, y: 864 })
found[1].x = -2560
assert.deepStrictEqual(M.store(found, [{ name: "DP-9", mode: "off" }]).map(s => [s.name, s.mode, s.x]),
    [["DP-9", "off", undefined], ["eDP-1", "1920x1080@60010", 2560], ["HDMI-A-1", "2560x1440@144000", 0]])
console.log("all ok")

// значки рабочего стола
const K = load("Desk.js", "fit, defaults, drop, add, takeOut, removeFromFolder, dissolve, tidy, find")
const start = K.defaults(5)
assert.deepStrictEqual(start.map(i => [i.id, i.col, i.row]), [["firefox", 0, 0], ["arven-settings", 0, 1], ["arven-update", 0, 2]])
const foldered = K.drop(start, 1, 0, 0, 8, 5)
assert.deepStrictEqual(foldered[0], { folder: "Папка", apps: ["firefox", "arven-settings"], col: 0, row: 0 })
assert.strictEqual(foldered.length, 2)
assert.deepStrictEqual(K.drop(foldered, 1, 0, 0, 8, 5)[0].apps.length, 3)
assert.strictEqual(K.removeFromFolder(foldered, 0, "firefox")[0].id, "arven-settings")
assert.deepStrictEqual(K.takeOut(foldered, 0, "firefox", 4, 4, 8, 5).pop(), { id: "firefox", col: 4, row: 4 })
assert.strictEqual(K.dissolve(foldered, 0, 8, 5).length, 3)
// папку на значок не кладём: она встаёт рядом
assert.strictEqual(K.drop(foldered, 0, 0, 2, 8, 5).length, 2)
assert.strictEqual(K.add(start, "firefox", undefined, undefined, 8, 5).length, 3)
assert.deepStrictEqual(K.add(start, "kitty", undefined, undefined, 8, 5).pop(), { id: "kitty", col: 0, row: 3 })
assert.strictEqual(K.add(start, "kitty", 0, 0, 8, 5)[0].apps[1], "kitty")
assert.deepStrictEqual(K.fit([{ id: "a", col: 20, row: 9 }, { id: "b", col: 20, row: 9 }], 3, 3).map(i => [i.col, i.row]), [[2, 2], [1, 2]])

// несколько значков сразу
const M2 = load("Desk.js", "move, shift, paste, group, newFolder, inRect, sort, step, match, remove")
const cells = list => list.map(i => [i.col, i.row])
const three = K.defaults(5)
assert.deepStrictEqual(cells(M2.move(three, [0, 1, 2], 1, 3, 2, 8, 5)), [[3, 1], [3, 2], [3, 3]])
// группа не выезжает за край и сохраняет форму
assert.deepStrictEqual(cells(M2.move(three, [0, 1, 2], 0, 20, 20, 8, 5)), [[7, 2], [7, 3], [7, 4]])
assert.deepStrictEqual(cells(M2.move(three, [0, 1], 0, 0, 1, 8, 5))[2], [0, 2])
// группу программ бросили на значок — всё легло в одну папку
assert.deepStrictEqual(M2.move(three, [0, 1], 0, 0, 2, 8, 5), [{ folder: "Папка", apps: ["arven-update", "firefox", "arven-settings"], col: 0, row: 2 }])
assert.deepStrictEqual(M2.group(three, [0, 2], "Папка").map(i => i.apps || i.id), [["firefox", "arven-update"], "arven-settings"])
assert.deepStrictEqual(cells(M2.paste(three, [2, 1], 4, 0, 8, 5)), [[0, 0], [4, 0], [4, 1]])
assert.deepStrictEqual(M2.remove(three, [0, 2]).map(i => i.id), ["arven-settings"])
const two = M2.newFolder(M2.newFolder([], 0, 0, 8, 5, "Новая папка"), 0, 0, 8, 5, "Новая папка")
assert.deepStrictEqual(two.map(i => i.folder), ["Новая папка", "Новая папка (2)"])
assert.deepStrictEqual(M2.inRect(three, 90, 90, 20, 20, 100, 108, 12), [0])
assert.deepStrictEqual(M2.inRect(three, 20, 20, 90, 300, 100, 108, 12), [0, 1, 2])
assert.deepStrictEqual(M2.inRect(three, 300, 20, 400, 300, 100, 108, 12), [])
assert.deepStrictEqual(M2.sort(foldered, ["Я", "А"], true, 5)[0].folder, "Папка")
assert.deepStrictEqual(M2.sort(three, ["в", "а", "б"], false, 5).map(i => i.id), ["arven-settings", "arven-update", "firefox"])
assert.strictEqual(M2.step(three, 0, 0, 1), 1)
assert.strictEqual(M2.step(three, 0, 1, 0), 0)
// папка остаётся той же папкой, даже если переехала или из неё что-то вынули
const before = [{ key: "folder:1", item: foldered[0] }]
assert.deepStrictEqual(M2.match(before, [{ folder: "Папка", apps: ["arven-settings", "kitty"], col: 5, row: 1 }], 1).keys, ["folder:1"])
assert.deepStrictEqual(M2.match(before, [{ folder: "Другая", apps: [], col: 6, row: 0 }, three[0]], 1), { keys: ["folder:2", "firefox"], serial: 2 })
console.log("desk ok")
