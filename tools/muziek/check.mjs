import assert from "node:assert/strict"
import {readFileSync} from "node:fs"
import {join} from "node:path"
import {pathToFileURL} from "node:url"

const bundle = process.argv[2]
const {createPlayer} = await import(pathToFileURL(join(bundle, "player.mjs")))
const read = name => readFileSync(join(bundle, name))
const module = await WebAssembly.compile(read("music.wasm"))
assert.deepEqual(WebAssembly.Module.imports(module), [])
const cue = {progress: 0, pressure: 0, rest: 0}

for (const id of ["gildehof", "zomeravond", "windeken", "dwaallicht", "springtij"]) {
  const score = JSON.parse(read(id + ".json"))
  const oracle = JSON.parse(readFileSync(join(process.argv[3], id + ".live.json")))
  assert.ok(oracle.length >= 132)
  const a = await createPlayer(module, score)
  const b = await createPlayer(module, score)
  assert.throws(() => a.bar({...cue, pressure: NaN}), RangeError)
  assert.throws(() => a.bar({...cue, progress: 1.01}), RangeError)
  assert.throws(() => a.feel(NaN), RangeError)
  const first = a.bar(cue)
  assert.deepEqual(first, b.bar(cue))
  assert.ok(first.notes.length)
  const sting = Object.keys(score.stings[0])[0]
  assert.equal(a.sting("not-a-stinger"), false)
  assert.ok(a.sting(sting) && a.sting(sting) && b.sting(sting))
  const notes = a.beat(1)
  assert.ok(notes.length && notes.every(n => n.tick >= 96))
  assert.deepEqual(notes, b.beat(1))
  assert.deepEqual(a.beat(1), [])
  a.stop()
  assert.equal(a.bar(cue), null)
  assert.equal(a.sting(sting), false)
  a.play()
  assert.deepEqual(a.bar(cue), first)
  for (let i = 0; i < score.layers.length; i++) a.mute(i, true)
  assert.deepEqual(a.bar(cue).notes, [])
  assert.ok(b.bar(cue).notes.length)
  const broken = structuredClone(score)
  broken.phrases[0][3] = 0
  await assert.rejects(createPlayer(module, broken), RangeError)
  a.play()
  b.play()
  for (const {cue} of oracle) assert.deepEqual(a.bar(cue), b.bar(cue))

  const straight = structuredClone(score)
  straight.human = 0
  for (const page of straight.pages.flat(2)) for (const row of page.notes) row[7] = 1
  await compare(id, score, oracle, "live")
  await compare(id, straight, JSON.parse(readFileSync(join(process.argv[3], id + ".straight.json"))), "straight")
}

async function compare(id, score, oracle, mode) {
  const p = await createPlayer(module, score)
  let count = 0, responses = 0
  for (const [i, expected] of oracle.entries()) {
    if (expected.finish) p.finish(true)
    const actual = p.bar(expected.cue)
    const at = id + " " + mode + " bar " + i
    for (const field of ["act", "phrase", "index", "parts"])
      assert.deepEqual(actual[field], expected[field], at + " " + field)
    assert.ok(Math.abs(actual.tempo - expected.tempo) < 1e-6, at + " tempo")
    actual.axes.forEach((v,j) => assert.ok(Math.abs(v - expected.axes[j]) < 1e-6, at + " axis " + j))
    assert.ok(p.sting(expected.sting))
    const response = p.beat(expected.beat)
    const answer = expected.answer.sort((a,b) => a[2] - b[2])
    assert.deepEqual(response.map(n => [n.voice, n.midi, n.tick, n.duration, n.velocity, n.midi]), answer, at + " sting")
    responses += response.length
    const sorted = expected.notes.sort((a,b) => a[2] - b[2])
    assert.equal(actual.notes.length, sorted.length, at + " notes")
    for (const [j, [voice, midi, tick, duration, velocity, pitch]] of sorted.entries()) {
      const n = actual.notes[j]
      assert.deepEqual([n.voice, n.midi, n.duration], [voice,midi,duration], at + " note " + j)
      for (const [field, value] of Object.entries({tick, velocity, pitch}))
        assert.ok(Math.abs(n[field] - value) < 1e-6, at + " " + field + " " + j)
      // Only a rolled chord is off its place then, and never before it.
      if (mode === "straight") assert.ok(n.tick >= n.written && n.pitch === n.midi, at + " exact " + j)
      count++
    }
  }
  if (oracle.length === 132) p.finish(true)  // No written ending.
  assert.equal(p.bar(cue), null)
  console.log(id, mode, oracle.length, "bars,", count, "scheduled notes and", responses, "stinger notes match")
}
