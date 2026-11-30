var MAX_FIELD = 512
var PLUGIN_ID = "getsubwave.radio"

function singleLine(value, limit) {
  var cap = Math.max(0, Math.min(MAX_FIELD, Number(limit) || MAX_FIELD))
  return String(value || "").replace(/[\r\n\t\u0000-\u001f\u007f]+/g, " ").trim().slice(0, cap)
}

function normalizeOrigin(value) {
  var raw = String(value || "").trim()
  if (!raw || /[\u0000-\u001f\u007f]/.test(raw)) return ""
  var matched = raw.match(/^(https?):\/\/([^\/@?#\s]+)(?:\/[^?#]*)?\/?$/i)
  if (!matched) return ""
  return matched[1].toLowerCase() + "://" + matched[2]
}

// The station this plugin controls lives on this machine, so the only origin
// it plays or opens is a loopback one.
function localOrigin(value) {
  var raw = String(value || "").trim()
  return /^http:\/\/(localhost|127\.0\.0\.1)(:[0-9]{1,5})?$/.test(raw) ? raw : ""
}

function publicOrigin(value) {
  var raw = String(value || "").trim()
  return /^https:\/\/[A-Za-z0-9.-]{1,253}$/.test(raw) ? raw : ""
}

function listenersText(count) {
  if (typeof count !== "number" || !(count >= 0)) return ""
  var n = Math.floor(count)
  return n + (n === 1 ? " listener" : " listeners")
}

function trackText(title, artist) {
  var t = singleLine(title, MAX_FIELD)
  var a = singleLine(artist, MAX_FIELD)
  return t ? t + (a ? " — " + a : "") : ""
}

// Turns `subwave-host status` into what the panel shows: one state, the words
// for it, and the single action that moves the station forward from there.
// `action` is a subwave-host command; "" means there is nothing to press.
function hostView(value) {
  var s = value && typeof value === "object" ? value : ({})
  var air = s.onAir && typeof s.onAir === "object" ? s.onAir : ({})
  var web = localOrigin(s.web)
  var view = {
    state: "checking",
    badge: "CHECKING",
    headline: "Looking for your station…",
    detail: "",
    actionLabel: "",
    action: "",
    live: false,
    canListen: false,
    canStop: false,
    canOpen: false,
    web: web
  }
  if (s.cli === undefined) return view

  if (s.cli !== true) {
    view.state = "no-cli"
    view.badge = "NOT INSTALLED"
    view.headline = "Host your own radio station"
    view.detail = "An AI DJ plays your music library and talks between tracks. "
      + "It runs in Docker on this machine and stays private until you choose to share it."
    view.actionLabel = "INSTALL SUB/WAVE"
    view.action = "install"
    return view
  }
  if (s.outdated === true) {
    view.state = "outdated"
    view.badge = "UPDATE NEEDED"
    view.headline = "The subwave CLI is too old for this panel"
    view.detail = "Updating it does not touch your station."
    view.actionLabel = "UPDATE CLI"
    view.action = "update"
    return view
  }
  if (s.installed !== true) {
    view.state = "no-station"
    view.badge = "NO STATION"
    view.headline = "No station on this machine yet"
    view.detail = "Setup creates one in ~/subwave and puts it on air with a demo library."
    view.actionLabel = "CREATE STATION"
    view.action = "init"
    return view
  }
  if (s.running !== true) {
    if (s.docker === "unavailable") {
      view.state = "docker"
      view.badge = "DOCKER DOWN"
      view.headline = "Docker is not running"
      view.detail = "Start Docker, then start the station."
      return view
    }
    if (s.docker === "permission-denied") {
      view.state = "docker"
      view.badge = "DOCKER"
      view.headline = "Your user cannot talk to Docker"
      view.detail = "Add yourself to the docker group, then log out and back in."
      return view
    }
    view.state = "stopped"
    view.badge = "OFF AIR"
    view.headline = "Your station is stopped"
    view.detail = "Nothing is broadcasting."
    view.actionLabel = "START STATION"
    view.action = "start"
    return view
  }

  view.canStop = true
  view.canOpen = web !== ""
  if (air.reachable !== true) {
    view.state = "starting"
    view.badge = "STARTING"
    view.headline = "Your station is starting"
    var total = Math.max(0, Math.floor(Number(s.servicesTotal) || 0))
    var up = Math.max(0, Math.min(total, Math.floor(Number(s.servicesUp) || 0)))
    view.detail = total ? up + " of " + total + " services running" : ""
    return view
  }
  if (air.needsSetup === true) {
    view.state = "setup"
    view.badge = "SETUP"
    view.headline = "Finish setting up your station"
    view.detail = "Connect a music library and choose how the DJ thinks and speaks."
    view.actionLabel = "FINISH SETUP"
    view.action = "open web"
    return view
  }

  view.state = "on-air"
  view.live = air.streamOnline === true
  view.badge = view.live ? "ON AIR" : "NO STREAM"
  view.canListen = view.live && web !== ""
  view.headline = trackText(air.title, air.artist) || (view.live ? "On air" : "The stream is not up yet")
  var parts = []
  var dj = singleLine(air.dj, 100)
  var show = singleLine(air.show, 160)
  if (show) parts.push(show)
  if (dj) parts.push("with " + dj)
  var listeners = listenersText(air.listeners)
  if (listeners) parts.push(listeners)
  view.detail = parts.join(" · ")
  return view
}

// Who can reach the station. Private is the resting state; public only while a
// tunnel the operator started is up.
function visibilityView(value) {
  var s = value && typeof value === "object" ? value : ({})
  var t = s.tunnel && typeof s.tunnel === "object" ? s.tunnel : ({})
  var url = publicOrigin(t.url)
  var view = {
    available: s.cli === true && s.outdated !== true && s.installed === true && s.running === true && s.env === "prod",
    isPublic: false,
    badge: "PRIVATE",
    headline: "Only this machine and your network can listen",
    detail: "Go public through a Cloudflare Tunnel. No router or firewall changes.",
    url: "",
    actionLabel: "GO PUBLIC",
    temporary: false
  }
  if (t.running !== true || (t.mode !== "quick" && t.mode !== "named")) {
    if (t.saved === true) view.detail = "Your tunnel is saved. Going public brings it back at the same address."
    return view
  }
  view.isPublic = true
  view.badge = "PUBLIC"
  view.url = url
  view.temporary = t.mode === "quick"
  view.headline = url || "Connecting to Cloudflare…"
  view.detail = view.temporary
    ? "Temporary address. It changes the next time the tunnel starts."
    : "Anyone with this address can listen. Submit it at getsubwave.com/stations to be listed."
  view.actionLabel = "MAKE PRIVATE"
  return view
}

// Hover text for the bar mark. `pulse` is `subwave-host pulse`; `player` is the
// local mpv state.
function barTooltip(pulse, player) {
  var p = pulse && typeof pulse === "object" ? pulse : ({})
  var m = player && typeof player === "object" ? player : ({})
  var volume = Math.max(0, Math.min(100, Math.round(Number(m.volume) || 0)))
  var listening = m.running === true ? (m.paused === true ? "Paused" : "Listening") + " · " + volume + "%" : ""
  if (p.online !== true) return "SUB/WAVE\nOff air" + (listening ? " · " + listening : "")
  var first = trackText(p.title, p.artist) || singleLine(p.station, 160) || "SUB/WAVE"
  var parts = ["On air"]
  var listeners = listenersText(p.listeners)
  if (listeners) parts.push(listeners)
  if (listening) parts.push(listening)
  return first + "\n" + parts.join(" · ")
}

function toggleCommand() {
  return ["omarchy-shell", "shell", "toggle", PLUGIN_ID, "{}"]
}
