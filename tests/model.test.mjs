import assert from "node:assert/strict"
import fs from "node:fs"
import path from "node:path"
import vm from "node:vm"
import { fileURLToPath } from "node:url"

const testDir = path.dirname(fileURLToPath(import.meta.url))
const source = fs.readFileSync(path.join(testDir, "..", "StationModel.js"), "utf8")
// QML's JavaScript engine does not provide the browser/Node URL constructor.
const model = { Array, Boolean, JSON, Math, Number, Object, RegExp, String }
vm.createContext(model)
vm.runInContext(source, model)
const plain = (value) => JSON.parse(JSON.stringify(value))

assert.equal(model.normalizeOrigin(" https://radio.example.com/path/ "), "https://radio.example.com")
assert.equal(model.normalizeOrigin("https://user:pass@radio.example.com"), "")
assert.equal(model.normalizeOrigin("file:///tmp/stream"), "")

assert.equal(model.localOrigin("http://localhost:7700"), "http://localhost:7700")
assert.equal(model.localOrigin("http://127.0.0.1"), "http://127.0.0.1")
assert.equal(model.localOrigin("http://localhost:7700/admin"), "")
assert.equal(model.localOrigin("http://localhost.evil.example:7700"), "")
assert.equal(model.localOrigin("https://radio.example.com"), "")

assert.equal(model.publicOrigin("https://radio.example.com"), "https://radio.example.com")
assert.equal(model.publicOrigin("http://radio.example.com"), "")
assert.equal(model.publicOrigin("https://radio.example.com/x"), "")
assert.equal(model.publicOrigin("https://radio.example.com; rm -rf"), "")

// Before the first status arrives.
assert.equal(model.hostView({}).state, "checking")
assert.equal(model.hostView(null).action, "")

let view = model.hostView({ cli: false })
assert.equal(view.state, "no-cli")
assert.equal(view.action, "install")

view = model.hostView({ cli: true, outdated: true })
assert.equal(view.state, "outdated")
assert.equal(view.action, "update")

view = model.hostView({ cli: true, installed: false })
assert.equal(view.state, "no-station")
assert.equal(view.action, "init")

// installed:false wins over anything else the status claims, and a missing
// installed field is not an install.
const stale = { cli: true, outdated: false, installed: false, running: true, env: "prod",
  onAir: { reachable: true, streamOnline: true }, tunnel: { mode: "quick", running: true, url: "https://x.trycloudflare.com" } }
view = model.hostView(stale)
assert.equal(view.state, "no-station")
assert.equal(view.canStop, false)
assert.equal(view.canListen, false)
assert.equal(model.visibilityView(stale).available, false)
assert.equal(model.hostView({ cli: true, outdated: false }).state, "no-station")
assert.equal(model.hostView({ cli: true, outdated: false, installed: null, onAir: null, tunnel: null }).state, "no-station")
assert.equal(model.visibilityView({ cli: true, installed: false, tunnel: null }).available, false)

view = model.hostView({ cli: true, installed: true, running: false, docker: "unavailable" })
assert.equal(view.state, "docker")
assert.equal(view.action, "")

view = model.hostView({ cli: true, installed: true, running: false, docker: "ok" })
assert.equal(view.state, "stopped")
assert.equal(view.action, "start")
assert.equal(view.canStop, false)

const up = { cli: true, installed: true, running: true, env: "prod", docker: "ok", web: "http://localhost:7700" }
view = model.hostView({ ...up, servicesUp: 3, servicesTotal: 7, onAir: { reachable: false } })
assert.equal(view.state, "starting")
assert.equal(view.detail, "3 of 7 services running")
assert.equal(view.canStop, true)
assert.equal(view.canListen, false)

view = model.hostView({ ...up, onAir: { reachable: true, needsSetup: true } })
assert.equal(view.state, "setup")
assert.equal(view.action, "open web")

view = model.hostView({
  ...up,
  onAir: { reachable: true, streamOnline: true, listeners: 1, title: "Track\n", artist: "Artist", dj: "Frequency", show: "Night Drive" }
})
assert.equal(view.state, "on-air")
assert.equal(view.badge, "ON AIR")
assert.equal(view.live, true)
assert.equal(view.canListen, true)
assert.equal(view.headline, "Track — Artist")
assert.equal(view.detail, "Night Drive · with Frequency · 1 listener")
assert.equal(view.action, "")

// A stream that is not up cannot be listened to, and a web address that is
// not loopback is never played or opened.
view = model.hostView({ ...up, onAir: { reachable: true, streamOnline: false } })
assert.equal(view.badge, "NO STREAM")
assert.equal(view.canListen, false)
view = model.hostView({ ...up, web: "https://evil.example", onAir: { reachable: true, streamOnline: true } })
assert.equal(view.canListen, false)
assert.equal(view.canOpen, false)
assert.equal(view.web, "")

let vis = model.visibilityView({ ...up, tunnel: { mode: "", running: false } })
assert.equal(vis.available, true)
assert.equal(vis.isPublic, false)
assert.equal(vis.actionLabel, "GO PUBLIC")

// Only the bundled-edge shape can be tunnelled, and only while it is up.
assert.equal(model.visibilityView({ ...up, env: "prod-byo" }).available, false)
assert.equal(model.visibilityView({ ...up, running: false }).available, false)
assert.equal(model.visibilityView({ cli: false }).available, false)

vis = model.visibilityView({ ...up, tunnel: { mode: "quick", running: true, url: "https://blue-sky.trycloudflare.com" } })
assert.equal(vis.isPublic, true)
assert.equal(vis.temporary, true)
assert.equal(vis.url, "https://blue-sky.trycloudflare.com")
assert.equal(vis.actionLabel, "MAKE PRIVATE")

vis = model.visibilityView({ ...up, tunnel: { mode: "named", running: true, url: "javascript:alert(1)" } })
assert.equal(vis.isPublic, true)
assert.equal(vis.url, "")
assert.equal(vis.headline, "Connecting to Cloudflare…")

vis = model.visibilityView({ ...up, tunnel: { mode: "named", running: false, saved: true } })
assert.equal(vis.isPublic, false)
assert.match(vis.detail, /saved/)

assert.equal(model.barTooltip({ online: false }, { running: false }), "SUB/WAVE\nOff air")
assert.equal(
  model.barTooltip({ online: true, title: "Track", artist: "Artist", listeners: 3 }, { running: true, paused: false, volume: 65 }),
  "Track — Artist\nOn air · 3 listeners · Listening · 65%"
)
assert.equal(
  model.barTooltip({ online: true, station: "Example FM", listeners: null }, { running: false }),
  "Example FM\nOn air"
)

assert.deepEqual(plain(model.toggleCommand()), ["omarchy-shell", "shell", "toggle", "getsubwave.radio", "{}"])

console.log("StationModel tests passed")
