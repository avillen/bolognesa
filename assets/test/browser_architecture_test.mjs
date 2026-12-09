import test from "node:test"
import assert from "node:assert/strict"
import {readdir} from "node:fs/promises"
import {join} from "node:path"
import {build} from "esbuild"

async function modules(directory, extension = /\.mjs$/) {
  const entries = await readdir(directory, {withFileTypes: true})
  const nested = await Promise.all(entries.map(entry => entry.isDirectory()
    ? modules(join(directory, entry.name), extension)
    : extension.test(entry.name) ? [join(directory, entry.name)] : []))
  return nested.flat()
}

const player = "assets/js/music/player/"
for (const [layer, allowed] of [
  ["model", ["model"]],
  ["operations", ["operations", "model"]],
  ["adapters", ["adapters", "model"]],
  ["ui", ["ui", "model"]],
]) {
  test(`music ${layer} dependency graph stays inside its allowed layers`, async () => {
    const entryPoints = await modules(`${player}${layer}`)
    assert.ok(entryPoints.length > 0)
    const result = await build({entryPoints, bundle: true, write: false, metafile: true,
      outdir: "tmp/architecture-check", platform: "neutral", logLevel: "silent"})
    for (const dependency of Object.keys(result.metafile.inputs)) {
      const sharedObserver = layer === "operations" && dependency === "assets/js/shared/observed_playback.mjs"
      assert.ok(sharedObserver || allowed.some(folder => dependency.startsWith(`${player}${folder}/`)),
        `${layer} imports forbidden dependency ${dependency}; inject the effect or command instead`)
    }
  })
}


test("shared playback observation has no module dependencies", async () => {
  const entry = "assets/js/shared/observed_playback.mjs"
  const result = await build({entryPoints: [entry], bundle: true, write: false, metafile: true,
    platform: "neutral", logLevel: "silent"})
  assert.deepEqual(Object.keys(result.metafile.inputs), [entry])
})

test("shared modules never import music or video code", async () => {
  const entryPoints = await modules("assets/js/shared", /\.m?js$/)
  assert.ok(entryPoints.length > 0)
  const result = await build({entryPoints, bundle: true, write: false, metafile: true,
    outdir: "tmp/architecture-check", platform: "neutral", logLevel: "silent"})
  for (const dependency of Object.keys(result.metafile.inputs)) {
    assert.ok(dependency.startsWith("assets/js/shared/"),
      `shared code imports ${dependency}; inject the dependency from the context instead`)
  }
})
