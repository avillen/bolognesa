// Run with a directory containing synthetic sample.mp4, damaged.mkv and index.m3u8 + its segments.
// The browser loads the production hook and Video.js bundle; server events are captured at the LiveView boundary.
import assert from "node:assert/strict"
import {createServer} from "node:http"
import {mkdtemp, readFile, rm} from "node:fs/promises"
import {tmpdir} from "node:os"
import {join, resolve} from "node:path"
import {build} from "esbuild"
import {openBrowser} from "../lib/browser.mjs"

const mediaDirectory = process.argv[2]
if (!mediaDirectory) throw new Error("Pass a directory with synthetic sample.mp4 and HLS index.m3u8 fixtures.")
const fixtureProbe = process.argv[3] ? JSON.parse(await readFile(process.argv[3], "utf8")) : null
const temporary = await mkdtemp(join(tmpdir(), "bolognesa-player-"))
const bundle = join(temporary, "player.js")
const buildConfig = await readFile("config/config.exs", "utf8")
const target = buildConfig.match(/--target=([^\s]+)/)[1].split(",")
await build({stdin: {contents: `import hook from './assets/js/video/hooks/video_player.js';
window.events = [];
window.context = {el: document.querySelector('#frame'), pushEvent: (...event) => {
  window.events.push(event);
  // Emulates the server: one session prepared at the saved position the viewer continues from.
  if (new URLSearchParams(location.search).get('recovery') === 'hls' && event[0] === 'playback_capabilities') {
    window.sessions = (window.sessions || 0) + 1;
    setTimeout(() => {
      const data = window.context.el.dataset;
      delete data.playbackProbe;
      Object.assign(data, {playbackPhase: "ready", transport: "hls_js", sessionId: 'restored', videoId: 'restored',
        offsetMs: data.startMs ?? "0", durationMs: "600000", src: '/index.m3u8?restored',
        autoplay: String(new URLSearchParams(location.search).get('playing') === 'true'), pausedServer: "true"});
      hook.updated.call(window.context);
    }, 0);
  }
}};
window.hook = hook;
hook.mounted.call(window.context);`, resolveDir: process.cwd()}, bundle: true, target, format: "esm", outfile: bundle})
const playerStyles = (await readFile("assets/css/app.css", "utf8")).split("/* Video.js owns")[1]
const html = `<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><style>/* Video.js owns${playerStyles}</style></head><body>
<div id="frame" data-video-id="video-1" data-attempt-id="fixture-attempt" data-file-id="1" data-src="/sample.mp4" data-autoplay="true" data-paused-server="false" class="bolognesa-video-frame" style="width:800px">
<media-i18n lang="en"><video muted playsinline style="width:100%;aspect-ratio:16/9"></video></media-i18n>
</div><script type="module" src="/player.js"></script></body></html>`
const server = createServer(async (request, response) => {
  try {
    const name = new URL(request.url, "http://localhost").pathname.slice(1)
    const files = {"player.js": bundle, "images/bolognesa-cat.svg": resolve("priv/static/images/bolognesa-cat.svg")}
    const path = files[name] ?? resolve(mediaDirectory, name)
    if (name && !files[name] && !/^(sample\.mp4|damaged\.mkv|index\.m3u8|segment\d+\.ts|seg-\d{6}\.ts)$/.test(name)) {
      response.writeHead(404).end()
      return
    }
    const types = {svg: "image/svg+xml", js: "text/javascript", mp4: "video/mp4", mkv: "video/x-matroska", m3u8: "application/vnd.apple.mpegurl", ts: "video/mp2t"}
    let document = html
    const recovery = new URL(request.url, "http://localhost").searchParams.get("recovery")
    if (recovery) document = document.replace('data-file-id="1"', 'data-file-id="1" data-recovery-scope="1:movie:1"')
    const start = new URL(request.url, "http://localhost").searchParams.get("start")
    if (start) document = document.replace('data-file-id="1"', `data-file-id="1" data-start-ms="${Number(start)}"`)
    if (recovery === "hls") document = document.replace('data-src="/sample.mp4" data-autoplay="true"',
      `data-playback-phase="checking" data-autoplay="false" data-playback-probe="${JSON.stringify({generation: "restore",
        candidates: [{id: "c0", transports: ["hls_js"], configuration: {mime: "video/mp4", video: {codec_string: "avc1.42C029"},
          audio: null}}]}).replaceAll('"', '&quot;')}"`)
    const parts = new URL(request.url, "http://localhost").searchParams.get("parts")
    if (parts) document = document.replace('data-file-id="1"', 'data-file-id="1" data-recovery-scope="1:episode:123"')
    if (parts === "hls") document = document.replace('data-src="/sample.mp4"',
      'data-src="/index.m3u8" data-transport="hls_js" data-session-id="part-1" data-offset-ms="0"')
    const checking = new URL(request.url, "http://localhost").searchParams.get("checking")
    if (checking) {
      const probe = checking === "fixture" ? fixtureProbe : {generation: "browser-gate", candidates: [{id: "c0", transports: ["file"],
        configuration: {mime: "video/mp4", video: {codec_string: "avc1.42C029", width: 1920,
          height: 1080, frame_rate: 30, bit_rate: 8000000}, audio: {codec_string: "mp4a.40.2",
          sample_rate: 48000, channels: 2, bit_rate: 128000}}}]}
      document = document.replace('data-src="/sample.mp4" data-autoplay="true"',
        `data-playback-phase="checking" data-autoplay="false" data-playback-probe="${JSON.stringify(probe).replaceAll('"', '&quot;')}"`)
    }
    if (new URL(request.url, "http://localhost").searchParams.has("damaged")) {
      document = document.replace('data-src="/sample.mp4"', 'data-src="/damaged.mkv"')
    }
    const content = name ? await readFile(path) : Buffer.from(document)
    const headers = {"Content-Type": types[name.split(".").pop()] ?? "text/html", "Accept-Ranges": "bytes"}
    const range = /^bytes=(\d+)-(\d*)$/.exec(request.headers.range || "")
    if (range) {
      const start = Number(range[1]), end = range[2] ? Number(range[2]) : content.length - 1
      const body = content.subarray(start, end + 1)
      response.writeHead(206, {...headers, "Content-Length": body.length, "Content-Range": `bytes ${start}-${end}/${content.length}`})
      response.end(body)
    } else {
      response.writeHead(200, {...headers, "Content-Length": content.length})
      response.end(content)
    }
  } catch { response.writeHead(404).end() }
})
await new Promise(resolve => server.listen(0, "127.0.0.1", resolve))
const browser = await openBrowser()
try {
  if (fixtureProbe) {
    const fixture = await browser.newPage()
    const requests = []
    fixture.on("request", request => {
      if (/\.(mp4|m3u8|ts)(\?|$)/.test(request.url())) requests.push(request.url())
    })
    await fixture.goto(`http://127.0.0.1:${server.address().port}/?checking=fixture`)
    await fixture.waitForFunction(() => window.events?.some(([name]) => name === "playback_capabilities"))
    const report = await fixture.evaluate(() => window.events.find(([name]) => name === "playback_capabilities")[1])
    assert.equal(report.results[0].support, "supported", "Actual source-derived output must pass the exact probe")
    assert.equal(report.results[0].transport, "hls_js")
    assert.deepEqual(requests, [], "Exact fixture probe must not open media")
    await fixture.evaluate(() => {
      Object.assign(window.context.el.dataset, {playbackPhase: "ready", transport: "hls_js",
        sessionId: "fixture", src: "/index.m3u8", autoplay: "true"})
      delete window.context.el.dataset.playbackProbe
      window.hook.updated.call(window.context)
    })
    await fixture.waitForFunction(() => document.querySelector("video").currentTime > 1)
    assert.ok(requests.some(url => url.includes(".ts")), "Accepted fixture must decode actual HLS segments")
    assert.equal(await fixture.evaluate(() => document.querySelector("video").error), null)
    await fixture.close()
    console.log("Source-derived fixture: exact positive probe, no early media and actual HLS playback passed.")
  }
  for (const mode of ["hold", "timeout"]) {
    const gate = await browser.newPage()
    const requests = []
    gate.on("request", request => {
      if (/\.(mp4|m3u8|ts)(\?|$)/.test(request.url())) requests.push(request.url())
    })
    if (mode === "timeout") await gate.addInitScript(() => {
      Object.defineProperty(navigator, "mediaCapabilities", {value: {decodingInfo: () => new Promise(() => {})}})
    })
    await gate.goto(`http://127.0.0.1:${server.address().port}/?checking=${mode}`)
    await gate.waitForFunction(() => window.events?.some(([name]) => name === "playback_capabilities"))
    const report = await gate.evaluate(() => {
      window.mountedFrame = document.querySelector("#frame")
      window.mountedVideo = document.querySelector("video")
      return window.events.find(([name]) => name === "playback_capabilities")[1]
    })
    assert.deepEqual(requests, [], "Checking must not request any media")
    assert.equal(await gate.locator("video").getAttribute("src"), null)
    if (mode === "hold") {
      assert.equal(report.results[0].support, "supported")
      await gate.evaluate(() => {
        Object.assign(window.context.el.dataset, {playbackPhase: "ready", src: "/sample.mp4", autoplay: "true"})
        delete window.context.el.dataset.playbackProbe
        window.hook.updated.call(window.context)
      })
      await gate.waitForFunction(() => document.querySelector("video").currentTime > 0.1)
      assert.ok(requests.length > 0, "Accepted delivery must begin")
    } else {
      assert.equal(report.results[0].support, "unknown", "Deadline must not infer support")
      assert.deepEqual(requests, [], "Timeout must not attach the original")
    }
    assert.equal(await gate.evaluate(() => window.mountedFrame === document.querySelector("#frame") &&
      window.mountedVideo === document.querySelector("video")), true)
    await gate.close()
  }
  console.log("Negotiation: held reports and the three-second deadline request no media; acceptance preserves frame/video identity.")
  const legacyPage = await browser.newPage({viewport: {width: 1000, height: 800}})
  legacyPage.setDefaultTimeout(15000)
  const legacyErrors = []
  legacyPage.on("pageerror", error => legacyErrors.push(error.message))
  await legacyPage.addInitScript(() => {
    const NativeNumberFormat = Intl.NumberFormat
    Intl.NumberFormat = class extends NativeNumberFormat {
      constructor(locale, options) {
        super(locale, options?.style === "unit" ? {} : options)
        this.unsupportedUnit = options?.style === "unit"
      }
      get format() {
        if (this.unsupportedUnit) throw new TypeError("Unit format accessor is unavailable")
        return super.format
      }
    }
  })
  await legacyPage.goto(`http://127.0.0.1:${server.address().port}`)
  await legacyPage.waitForFunction(() => document.querySelector("video").currentTime > 0.1)
  assert.deepEqual(legacyErrors, [], "Timeline must work with delayed unit NumberFormat TypeErrors")
  await legacyPage.locator("video").hover()
  await legacyPage.locator("media-play-button[role=button]:not(.video-controls-center-play)").click()
  await legacyPage.waitForFunction(() => document.querySelector("video").paused)
  const legacySlider = legacyPage.locator("media-time-slider")
  const legacyTrack = await legacySlider.locator("media-slider-track").boundingBox()
  assert.ok(legacyTrack && legacyTrack.width > 100 && legacyTrack.height > 0)
  const times = await legacyPage.locator("media-time").allTextContents()
  assert.ok(times.length === 2 && times.every(time => /\d+:\d{2}/.test(time)))
  await legacySlider.focus()
  await legacyPage.keyboard.press("ArrowRight")
  await legacyPage.waitForFunction(() => document.querySelector("video").currentTime > 1)
  await legacyPage.locator("media-i18n").evaluate(element => { element.lang = "es" })
  await legacyPage.waitForFunction(() => document.querySelector("video-skin").shadowRoot.querySelector("media-time").getAttribute("aria-label")?.includes("Tiempo reproducido"))
  await legacyPage.evaluate(() => {
    Object.assign(window.context.el.dataset, {videoId: "legacy-hls", transport: "hls_js", sessionId: "legacy", src: "/index.m3u8", offsetMs: "120000", durationMs: "600000"})
    window.hook.updated.call(window.context)
  })
  await legacyPage.waitForFunction(() => document.querySelector("bolognesa-video-player").store.state.duration === 600)
  await legacySlider.focus()
  await legacyPage.keyboard.press("ArrowRight")
  await legacyPage.waitForFunction(() => window.events.some(([name, data]) => name === "playback_seek" && data.session_id === "legacy"))
  assert.deepEqual(legacyErrors, [])
  await legacyPage.evaluate(() => window.hook.destroyed.call(window.context))
  await legacyPage.close()
  console.log("Compatibility: timeline, English/Spanish time labels and seeking with delayed unit NumberFormat TypeErrors passed.")
  const page = await browser.newPage({viewport: {width: 1000, height: 800}})
  const errors = []
  page.on("pageerror", error => { errors.push(error.message); console.error(error.stack) })
  let releaseInitialLoad
  const initialLoad = new Promise(resolve => { releaseInitialLoad = resolve })
  await page.route("**/sample.mp4", async route => {
    await initialLoad
    await route.continue()
  })
  await page.goto(`http://127.0.0.1:${server.address().port}`, {waitUntil: "domcontentloaded"})
  await page.waitForFunction(() => !!window.context?.sync)
  assert.equal(await page.locator("video-skin").getAttribute("data-initial-loading"), "")
  assert.match(await page.locator("video-skin").evaluate(skin => getComputedStyle(skin, "::after").backgroundImage), /images\/bolognesa-cat.svg/)
  assert.equal(await page.locator("video-skin").evaluate(skin => getComputedStyle(skin, "::after").backgroundColor), "rgb(194, 110, 84)")
  if (process.env.BOLOGNESA_OPENING_SCREENSHOT) {
    await page.screenshot({path: process.env.BOLOGNESA_OPENING_SCREENSHOT})
  }
  releaseInitialLoad()
  await page.waitForFunction(() => document.querySelector("video").currentTime > 0.1).catch(async error => {
    console.error(await page.evaluate(() => ({
      video: {
        error: document.querySelector("video").error?.message,
        src: document.querySelector("video").src,
        ready: document.querySelector("video").readyState,
      },
      events: window.events,
    })))
    throw error
  })
  assert.equal(await page.locator("video-skin").getAttribute("data-initial-loading"), null)
  await page.locator("video").evaluate(video => video.dispatchEvent(new Event("waiting")))
  assert.equal(await page.locator("video-skin").getAttribute("data-initial-loading"), null)
  assert.equal(await page.locator("media-time-slider").count(), 1)
  assert.equal(await page.locator("video").evaluate(video => video.controls), false)
  await page.locator("video").hover()
  await page.locator("media-play-button[role=button]:not(.video-controls-center-play)").click()
  await page.waitForFunction(() => document.querySelector("video").paused)
  const slider = page.locator("media-time-slider")
  assert.equal(await slider.locator("media-slider-track").count(), 1)
  if (process.env.BOLOGNESA_PLAYER_SCREENSHOT) await page.screenshot({path: process.env.BOLOGNESA_PLAYER_SCREENSHOT})
  await slider.focus()
  await page.keyboard.press("ArrowRight")
  await page.waitForFunction(() => document.querySelector("video").currentTime > 1)
  assert.deepEqual(await page.evaluate(() => window.events.filter(([name]) => name !== "playback_diagnostic")), [])
  const mounted = await page.evaluate(() => window.events.find(([name, data]) => name === "playback_diagnostic" && data.diagnostic === "mounted"))
  assert.equal(mounted[1].file_id, "1")
  assert.match(mounted[1].tab_id, /^[0-9a-f-]{36}$/)
  await page.evaluate(() => {
    window.hook.disconnected.call(window.context)
    window.hook.reconnected.call(window.context)
  })
  const connectionEvents = await page.evaluate(() => window.events
    .filter(([name, data]) => name === "playback_diagnostic" && ["mounted", "disconnected", "reconnected"].includes(data.diagnostic)).map(([, data]) => data.diagnostic))
  assert.deepEqual(connectionEvents, ["mounted", "disconnected", "reconnected"])
  console.log("Direct: Video.js play/pause and keyboard seeking passed.")

  await page.evaluate(() => {
    Object.assign(window.context.el.dataset, {videoId: "video-a", transport: "hls_js", sessionId: "a", src: "/index.m3u8", offsetMs: "120000", durationMs: "600000"})
    window.hook.updated.call(window.context)
  })
  await page.waitForFunction(() => document.querySelector("video").currentTime > 0.1)
  const readTime = () => page.evaluate(() => document.querySelector("bolognesa-video-player").store.state)
  assert.equal((await readTime()).duration, 600)
  assert.ok((await readTime()).currentTime >= 120)
  await slider.focus()
  await page.keyboard.press("ArrowRight")
  await page.waitForFunction(() => window.events.some(([name]) => name === "playback_seek"))
  let events = await page.evaluate(() => window.events)
  let seeks = events.filter(([name]) => name === "playback_seek")
  assert.equal(seeks.length, 1)
  assert.equal(seeks[0][1].session_id, "a")
  assert.ok(Number(seeks[0][1].position_ms) > 120000)
  assert.equal(seeks[0][1].playing, true)
  console.log("HLS: full-file duration/offset and keyboard seek emit one server request.")

  // The server replaces the FFmpeg session. The container and fullscreen must survive.
  await page.locator("video").hover()
  await page.locator("media-fullscreen-button[role=button]").click()
  await page.waitForFunction(() => document.fullscreenElement)
  await page.evaluate(() => {
    window.originalPlayer = document.querySelector("bolognesa-video-player")
    Object.assign(window.context.el.dataset, {videoId: "video-b", transport: "hls_js", sessionId: "b", src: "/index.m3u8?session=b", offsetMs: "400000"})
    window.hook.updated.call(window.context)
  })
  await page.waitForFunction(() => document.querySelector("video").currentTime > 0.1 && document.querySelector("video").id === "video-b")
  assert.equal(await page.evaluate(() => window.originalPlayer === document.querySelector("bolognesa-video-player") && !!document.fullscreenElement), true)
  assert.ok((await readTime()).currentTime >= 400)
  await page.locator("video").hover()
  await page.locator("media-play-button[role=button]:not(.video-controls-center-play)").click()
  await page.waitForFunction(() => window.events.some(([name, data]) => name === "playback_pause" && data.session_id === "b"))
  await page.evaluate(() => {
    window.context.el.dataset.pausedServer = "true"
    window.hook.updated.call(window.context)
  })
  await page.locator("video").hover()
  await page.locator("media-play-button[role=button]:not(.video-controls-center-play)").click()
  await page.waitForFunction(() => window.events.some(([name, data]) => name === "playback_resume" && data.session_id === "b"))
  events = await page.evaluate(() => window.events)
  assert.ok(Number(events.find(([name]) => name === "playback_resume")[1].position_ms) >= 400000)
  console.log("HLS: session replacement preserves fullscreen; pause/resume uses file time.")
  // Drag outside the generated 400–420 second fragment while paused.
  await page.evaluate(() => {
    window.context.el.dataset.pausedServer = "false"
    window.hook.updated.call(window.context)
  })
  await page.locator("video").hover()
  await page.locator("media-play-button[role=button]:not(.video-controls-center-play)").click()
  await page.waitForFunction(() => document.querySelector("video").paused)
  await page.evaluate(() => {
    window.context.el.dataset.pausedServer = "true"
    window.hook.updated.call(window.context)
  })
  const bounds = await slider.boundingBox()
  await page.mouse.move(bounds.x + bounds.width * 0.2, bounds.y + bounds.height / 2)
  await page.mouse.down()
  await page.mouse.move(bounds.x + bounds.width * 0.75, bounds.y + bounds.height / 2, {steps: 4})
  assert.equal(await page.evaluate(() => window.events.filter(([name]) => name === "playback_seek").length), 1)
  await page.mouse.up()
  await page.waitForFunction(() => window.events.filter(([name]) => name === "playback_seek").length === 2)
  seeks = await page.evaluate(() => window.events.filter(([name]) => name === "playback_seek"))
  const lastSeek = seeks[1][1]
  assert.ok(Number(lastSeek.position_ms) > 440000 && Number(lastSeek.position_ms) < 460000)
  assert.equal(lastSeek.playing, false)
  await page.evaluate(offset => {
    Object.assign(window.context.el.dataset, {videoId: "video-c", transport: "hls_js", sessionId: "c", src: "", offsetMs: offset, autoplay: "false"})
    window.hook.updated.call(window.context)
  }, lastSeek.position_ms)
  await page.waitForFunction(() => document.querySelector("video").readyState === 0)
  assert.equal(await page.locator("video-skin").getAttribute("data-initial-loading"), null)
  await page.evaluate(() => {
    window.context.el.dataset.src = "/index.m3u8?session=c"
    window.hook.updated.call(window.context)
  })
  await page.waitForFunction(() => document.querySelector("video").readyState >= 2)
  assert.equal(await page.locator("video").evaluate(video => video.paused), true)
  assert.equal(await page.evaluate(() => window.events.some(([name, data]) => data.session_id === "c")), false)
  assert.ok(Math.abs((await readTime()).currentTime - Number(lastSeek.position_ms) / 1000) < 1)
  console.log("HLS: dragging commits once outside the generated fragment and preserves pause.")
  await page.locator("media-i18n").evaluate(element => { element.lang = "es" })
  await page.waitForFunction(() => document.querySelector("video-skin").shadowRoot.querySelector("media-play-button[role=button]").getAttribute("aria-label") === "Reproducir")
  // A newly selected file gets its own opening, including time spent preparing HLS.
  await page.evaluate(() => {
    Object.assign(window.context.el.dataset, {fileId: "2", videoId: "video-2", src: ""})
    window.hook.updated.call(window.context)
  })
  assert.equal(await page.locator("video-skin").getAttribute("data-initial-loading"), "")
  await page.evaluate(() => {
    window.context.el.dataset.src = "/index.m3u8?file=2"
    window.hook.updated.call(window.context)
  })
  await page.waitForFunction(() => document.querySelector("video").readyState >= 2)
  assert.equal(await page.locator("video-skin").getAttribute("data-initial-loading"), null)
  console.log("Opening logo: initial load, later buffering, session replacement and new-file preparation passed.")
  // Diagnostics precede the correlated failure report; the server decides whether recovery is eligible.
  const failurePage = await browser.newPage()
  await failurePage.route("**/sample.mp4", route => route.abort("failed"))
  await failurePage.goto(`http://127.0.0.1:${server.address().port}`, {waitUntil: "domcontentloaded"})
  await failurePage.waitForFunction(() => window.events?.some(([name]) => name === "playback_error"))
  const errorOrder = await failurePage.evaluate(() => window.events.map(([name, data]) =>
    name === "playback_diagnostic" ? data.diagnostic : name))
  assert.ok(errorOrder.indexOf("error") >= 0 && errorOrder.indexOf("error") < errorOrder.indexOf("playback_error"),
    `Expected error diagnostic before playback failure: ${JSON.stringify(errorOrder)}`)
  const failure = await failurePage.evaluate(() => window.events.find(([name]) => name === "playback_error")[1])
  assert.equal(failure.attempt_id, "fixture-attempt")
  assert.ok(["network", "unknown"].includes(failure.error_kind),
    "An aborted download must never qualify for automatic conversion")
  await failurePage.close()
  console.log("Diagnostics: aborted download reports a correlated non-decode error after its diagnostic.")
  const recoveryPage = await browser.newPage()
  recoveryPage.on("pageerror", error => errors.push(error.message))
  const recoveryUrl = `http://127.0.0.1:${server.address().port}/?recovery=direct&start=8000`
  await recoveryPage.goto(recoveryUrl)
  await recoveryPage.waitForFunction(() => document.querySelector("video").currentTime >= 8 && !document.querySelector("video").paused)
  await recoveryPage.locator("video").evaluate(video => video.pause())
  assert.deepEqual(await recoveryPage.evaluate(() => window.events.filter(([name]) => name === "save_playback_position")), [],
    "Positions under 30 seconds are not saved")
  await recoveryPage.addInitScript(() => {
    // Autoplay is rejected once, as browsers do without a user gesture.
    const play = HTMLMediaElement.prototype.play
    let rejected = false
    HTMLMediaElement.prototype.play = function() {
      if (new URLSearchParams(location.search).get("playing") === "true" && !rejected) {
        rejected = true
        return Promise.reject(new DOMException("blocked", "NotAllowedError"))
      }
      return play.call(this)
    }
  })
  const hlsRecovery = `http://127.0.0.1:${server.address().port}/?recovery=hls&start=360000`
  await recoveryPage.goto(hlsRecovery)
  await recoveryPage.waitForFunction(() => document.querySelector("video").readyState >= 2 && window.context.el.dataset.sessionId === "restored")
  assert.equal(await recoveryPage.locator("video").evaluate(video => video.paused), true)
  const restored = await recoveryPage.evaluate(() => ({
    time: document.querySelector("bolognesa-video-player").store.state.currentTime,
    sessions: window.sessions,
    hint: window.events.find(([name]) => name === "playback_capabilities")[1].initial,
    other: window.events.filter(([name]) => !["playback_capabilities", "playback_diagnostic", "save_playback_position"].includes(name))
      .map(([name]) => name),
  }))
  assert.ok(Math.abs(restored.time - 360) < 1)
  assert.equal(restored.sessions, 1)
  assert.equal(restored.hint, undefined, "The server already holds the saved position")
  assert.deepEqual(restored.other, [], "Paused restore issues no seek, resume or restore request")
  // A later seek requests its own position, never the saved one, and saves it.
  await recoveryPage.evaluate(() => document.querySelector("video").fileTimeline.seek(400))
  const seek = await recoveryPage.evaluate(() => window.events.find(([name]) => name === "playback_seek")[1])
  assert.equal(seek.position_ms, "400000")
  await recoveryPage.goto(`${hlsRecovery}&playing=true`)
  await recoveryPage.waitForFunction(() => window.events?.some(([name, data]) => name === "playback_diagnostic" && data.diagnostic === "autoplay_blocked"))
  assert.equal(await recoveryPage.evaluate(() => window.sessions), 1)
  assert.equal(await recoveryPage.locator("video").evaluate(video => video.paused), true)
  await recoveryPage.locator("video").evaluate(video => video.play())
  await recoveryPage.waitForFunction(() => window.events.some(([name]) => name === "playback_resume"))
  const resume = await recoveryPage.evaluate(() => window.events.find(([name]) => name === "playback_resume")[1])
  assert.ok(Number(resume.position_ms) >= 360000)
  await recoveryPage.locator("video").evaluate(video => video.pause())
  await recoveryPage.waitForFunction(() => window.events.some(([name]) => name === "save_playback_position"))
  const saved = await recoveryPage.evaluate(() => window.events.find(([name]) => name === "save_playback_position")[1])
  assert.equal(saved.file_id, "1")
  assert.ok(saved.position_ms >= 360000, "Pausing saves the whole-file position")
  await recoveryPage.close()
  console.log("Saved position: direct seeks after metadata; HLS starts one session there, keeps pause, survives rejected autoplay and saves on pause.")
  for (const delivery of ["direct", "hls"]) {
    const partsPage = await browser.newPage()
    partsPage.on("pageerror", error => errors.push(error.message))
    await partsPage.goto(`http://127.0.0.1:${server.address().port}/?parts=${delivery}`)
    await partsPage.waitForFunction(() => document.querySelector("video").readyState >= 2)
    await partsPage.locator("video").hover()
    await partsPage.locator("media-fullscreen-button[role=button]").click()
    await partsPage.waitForFunction(() => !!document.fullscreenElement)
    for (const file of [1, 2, 3]) {
      if (file > 1) {
        await partsPage.evaluate(({file, delivery}) => {
          Object.assign(window.context.el.dataset, {
            fileId: String(file), videoId: `part-${file}`, autoplay: "true",
            src: delivery === "hls" ? `/index.m3u8?part=${file}` : `/sample.mp4?part=${file}`,
            ...(delivery === "hls" ? {transport: "hls_js", sessionId: `part-${file}`, offsetMs: "0"} : {})
          })
          window.hook.updated.call(window.context)
        }, {file, delivery})
      }
      await partsPage.waitForFunction(() => document.querySelector("video").currentTime > 0.1 &&
        document.querySelector("video").readyState >= 2)
      assert.equal(await partsPage.evaluate(() => !!document.fullscreenElement), true,
        "Changing files must retain fullscreen")
      assert.ok(await partsPage.locator("video").evaluate(video => video.currentTime < 5),
        "A new part must start at its own beginning")
      await partsPage.locator("video").evaluate(async video => {
        video.currentTime = video.duration - 0.25
        await video.play()
      })
      await partsPage.waitForFunction(count => window.events.filter(([name]) => name === "playback_ended").length === count, file)
      const events = await partsPage.evaluate(() => window.events.filter(([name]) => name === "playback_ended"))
      assert.equal(events.length, file)
      assert.equal(events.at(-1)[1][delivery === "hls" ? "session_id" : "file_id"],
        delivery === "hls" ? `part-${file}` : String(file))
    }
    await partsPage.close()
  }
  // One corrupt audio packet at 12 s: a real decode error that only a reload past it survives.
  const damagedPage = await browser.newPage()
  damagedPage.on("pageerror", error => errors.push(error.message))
  await damagedPage.goto(`http://127.0.0.1:${server.address().port}/?recovery=direct&damaged&start=5000`)
  await damagedPage.waitForFunction(() => window.events?.some(([name]) => name === "playback_error") ||
    (document.querySelector("video").currentTime > 18 && !document.querySelector("video").paused), null, {timeout: 60000})
  const damaged = await damagedPage.evaluate(() => window.events.map(([name, data]) =>
    name === "playback_diagnostic" ? data.diagnostic : name))
  assert.ok(damaged.filter(name => name === "error").length >= 2,
    `The damaged fixture must fail to decode again after the first jump: ${JSON.stringify(damaged)}`)
  assert.ok(!damaged.includes("autoplay_blocked"), `A jump is not a blocked autoplay: ${JSON.stringify(damaged)}`)
  assert.ok(!damaged.includes("playback_error"), `Direct playback must skip the damage: ${JSON.stringify(damaged)}`)
  await damagedPage.close()
  console.log("Damaged media: direct playback skipped a real decode error without asking for conversion.")
  const errorPage = await browser.newPage()
  errorPage.setDefaultTimeout(15000)
  await errorPage.goto(`http://127.0.0.1:${server.address().port}/?recovery=direct`)
  await errorPage.waitForFunction(() => document.querySelector("video").readyState >= 2)
  await errorPage.locator("video").hover()
  await errorPage.locator("media-fullscreen-button[role=button]").click()
  await errorPage.waitForFunction(() => !!document.fullscreenElement)
  await errorPage.locator("video").evaluate(video => { video.currentTime = 5 })
  await errorPage.waitForFunction(() => document.querySelector("video").currentTime >= 5 && !document.querySelector("video").paused)
  await errorPage.evaluate(() => {
    window.originalVideo = window.context.video
    Object.assign(window.context.el.dataset, {playbackError: "Conversion interrupted", retryFileId: "1", retryLabel: "Retry playback"})
    window.hook.updated.call(window.context)
  })
  await errorPage.getByRole("button", {name: "Retry playback"}).click()
  assert.deepEqual(await errorPage.evaluate(() => window.events.filter(([name]) => name === "play")),
    [["play", {file_id: "1"}]])
  assert.equal(await errorPage.evaluate(() => !!document.fullscreenElement && document.querySelector("video").paused), true)
  await errorPage.evaluate(() => {
    delete window.context.el.dataset.playbackError
    window.hook.updated.call(window.context)
  })
  await errorPage.waitForFunction(() => document.querySelector("video").currentTime >= 5 && !document.querySelector("video").paused)
  assert.equal(await errorPage.evaluate(() => !!document.fullscreenElement && window.originalVideo === document.querySelector("video")), true)
  await errorPage.close()
  console.log("Playback errors: fullscreen, visible retry, source recovery, and video identity preserved.")
  console.log("Consecutive files: direct/HLS parts start at zero and emit one completion with the current file/session identity.")
  const transitionPage = await browser.newPage()
  transitionPage.on("pageerror", error => errors.push(error.message))
  await transitionPage.goto(`http://127.0.0.1:${server.address().port}`)
  await transitionPage.waitForFunction(() => document.querySelector("video").readyState >= 2)
  await transitionPage.evaluate(() => {
    window.originalVideo = document.querySelector("video")
    Object.assign(window.context.el.dataset, {videoId: "outgoing-hls", transport: "hls_js", sessionId: "outgoing", src: "/index.m3u8", offsetMs: "120000", durationMs: "600000"})
    window.hook.updated.call(window.context)
  })
  await transitionPage.waitForFunction(() => document.querySelector("video").currentTime > 0.1 && !!document.querySelector("video").fileTimeline)
  await transitionPage.locator("video").hover()
  await transitionPage.locator("media-fullscreen-button[role=button]").click()
  await transitionPage.waitForFunction(() => !!document.fullscreenElement)
  await transitionPage.evaluate(() => {
    window.originalFullscreen = document.fullscreenElement
    delete window.context.el.dataset.sessionId
    Object.assign(window.context.el.dataset, {videoId: "incoming-direct", src: "/sample.mp4?incoming"})
    window.hook.updated.call(window.context)
  })
  await transitionPage.waitForFunction(() => document.querySelector("video").readyState >= 2 && document.querySelector("video").currentTime > 0.1)
  const transition = await transitionPage.evaluate(() => {
    const video = document.querySelector("video")
    window.events = []
    for (const name of ["pause", "play", "error", "ended"]) video.dispatchEvent(new Event(name))
    return {sameVideo: video === window.originalVideo, sameFullscreen: document.fullscreenElement === window.originalFullscreen,
      hasFileTimeline: !!video.fileTimeline, events: window.events}
  })
  assert.equal(transition.sameVideo, true)
  assert.equal(transition.sameFullscreen, true)
  assert.equal(transition.hasFileTimeline, false)
  assert.equal(transition.events.some(([, data]) => data?.session_id === "outgoing"), false,
    "Outgoing HLS listeners must not emit after the direct source replaces them")
  assert.equal(transition.events.filter(([name]) => name === "playback_error").length, 1)
  assert.equal(transition.events.find(([name]) => name === "playback_error")[1].attempt_id, "fixture-attempt")
  assert.equal(transition.events.find(([name]) => name === "playback_error")[1].error_kind, "unknown",
    "A synthetic error without MediaError evidence must not qualify for conversion")
  assert.equal(transition.events.filter(([name]) => name === "playback_ended").length, 1)
  const afterDestroy = await transitionPage.evaluate(() => {
    window.hook.destroyed.call(window.context)
    window.events = []
    for (const name of ["pause", "play", "error", "ended"]) document.querySelector("video").dispatchEvent(new Event(name))
    return window.events
  })
  assert.deepEqual(afterDestroy, [])
  await transitionPage.close()
  console.log("Source lifecycle: HLS to direct retains fullscreen/video identity and removes outgoing listeners; teardown stops events.")
  assert.deepEqual(errors, [])
  await page.evaluate(() => window.hook.destroyed.call(window.context))
  console.log(`Video.js browser checks passed in Chromium ${browser.version()}.`)
} finally {
  await browser.close()
  await new Promise(resolve => server.close(resolve))
  await rm(temporary, {recursive: true, force: true})
}
