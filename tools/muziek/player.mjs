// Each player owns a score snapshot and one WASM instance.
// The host schedules notes against its own clock at 96 ticks per beat.
const int32 = n => Number.isInteger(n) && (n | 0) === n
const numeric = (row, width, integers) =>
  Array.isArray(row) && row.length === width && row.every(Number.isFinite) &&
  integers.every(i => int32(row[i]))

export async function createPlayer(bytes, source) {
  const score = structuredClone(source)
  const wasm = bytes instanceof WebAssembly.Module ? bytes : await WebAssembly.compile(bytes)
  const m = new WebAssembly.Instance(wasm).exports
  if (score.version !== 1 || !int32(score.seed) || ![score.human, score.breath].every(Number.isFinite)) throw new RangeError("Invalid music score header")
  const session = m.music_create()
  const roles = []
  function load(rows, add, width, integers, name) {
    for (const [i, row] of rows.entries()) {
      if (!numeric(row, width, integers) || !add(session, ...row))
        throw new RangeError("Invalid " + name + " " + i)
    }
  }
  load(score.acts, m.music_act, 10, [0], "act")
  load(score.phrases, m.music_phrase, 6, [0, 1, 2, 3], "phrase")
  load(score.layers, m.music_layer, 11, [0, 3], "layer")
  load(score.bindings, m.music_bind, 2, [0, 1], "binding")
  const stingers = Object.keys(score.stings[0] ?? {})
  for (const table of score.stings) {
    for (const name of stingers) {
      if (!Object.hasOwn(table, name) || !Array.isArray(table[name])) throw new RangeError("Missing stinger " + name)
      for (const row of table[name]) {
        if (!numeric(row, 7, [0,1,2,3,5,6]) || !score.voices[row[0]] || row[1] < 0 ||
            row[1] > 127 || row[2] < 0 || row[3] < 1 || row[4] < 0 || row[6] < 0 || row[6] >= row[5])
          throw new RangeError("Invalid stinger " + name)
      }
    }
  }
  const owners = []
  for (const [act, role, id, count] of score.phrases) {
    if (score.pages[id]?.length !== count || typeof score.names[id] !== "string" ||
        (roles[id] !== undefined && (roles[id] !== role || owners[id] !== act)) ||
        score.pages[id].some(variants => !Array.isArray(variants) || !variants.length))
      throw new RangeError("Invalid phrase " + id)
    if (owners[id] !== undefined) continue
    owners[id] = act
    roles[id] = role
    for (const page of score.pages[id].flat()) {
      if (page.chords.length !== score.acts[act][0] || page.chords.some(i => !int32(i) || !score.stings[i]))
        throw new RangeError("Invalid beat map")
      for (const row of page.notes) {
        if (!numeric(row, 13, [0,1,2,3,4,10,11,12]) ||
            !score.layers[row[0]] || !score.voices[row[1]] || row[2] < 0 || row[2] > 127 ||
            row[3] < 0 || row[4] <= 0 || row[5] < 0 || row[5] > 16 || row[6] < 0 || row[6] > 10000 ||
            row[7] < 0 || row[7] > 1 || row[8] < 0 || row[8] > 1 || row[9] < row[8] || row[9] > 2 ||
            row[11] < 0 || row[11] >= row[10] || ![0,1].includes(row[12]))
          throw new RangeError("Invalid note in phrase " + id)
      }
    }
  }
  let page, lastBeat, human = 1
  // How human the players are, over what the score says: 0 plays it as written.
  function feel(amount) {
    if (!m.music_settings(session, leaving, lingers, 0.05, Math.min(4, score.human * amount), score.breath))
      throw new RangeError("Invalid feel")
    human = amount
  }
  let leaving = 4, lingers = false
  const rounds = new Map(), pending = new Set()
  function clear() {
    page = null
    lastBeat = -1
    pending.clear()
    rounds.clear()
  }
  function play(progress = 0, {leaveEvery = 4, linger = false} = {}) {
    if (!Number.isFinite(progress) || !int32(leaveEvery) || leaveEvery < 1 ||
        !m.music_play(session, progress, score.seed, leaveEvery, linger))
      throw new RangeError("Invalid start or act without a playable phrase")
    leaving = leaveEvery
    lingers = linger
    feel(human)
    clear()
  }
  function bar({progress, pressure, rest, seconds = -1, target = -1}) {
    if (![progress, pressure, rest, seconds, target].every(Number.isFinite))
      throw new RangeError("Invalid cue")
    const id = m.music_bar(session, progress, pressure, rest, seconds, target)
    if (id === -2) throw new RangeError("Invalid cue")
    if (id === -1) { clear(); return null }
    const index = m.music_index(session), act = m.music_current_act(session), tempo = m.music_tempo(session)
    const axes = [0,1,2,3].map(i => m.music_axis(session, i))
    const parts = score.layers.flatMap((_, i) => m.music_active(session, i) ? [i] : [])
    const variants = score.pages[id][index]
    page = variants[m.music_round(session) % variants.length]
    lastBeat = -1
    const notes = []
    for (const row of page.notes) {
      const velocity = m.music_note(session, ...row)
      if (velocity < 0) throw new RangeError("Rejected note in " + score.names[id])
      // Written: where the page has it. Tick, pitch: as it is played, a little
      // before or after that (below zero: before the bar line) and beside the key.
      if (velocity > 0) notes.push({voice: score.voices[row[1]], midi: row[2], pitch: m.music_pitch(session),
                                  written: row[3], tick: m.music_tick(session), duration: m.music_length(session), velocity})
    }
    notes.sort((a,b) => a.tick - b.tick)
    const resting = roles[id] === 2 || roles[id] === 3
    const controls = []
    for (const c of score.controls) {
      if (c.acts.length && !c.acts.includes(act + 1)) continue
      if (c.tide && (c.tide === 2) !== resting) continue
      const t = (axes[c.axis] - c.from) / Math.max(c.to - c.from, 0.0001)
      const value = c.low + (c.high - c.low) * Math.max(0, Math.min(1, t)) ** c.curve
      controls.push({instrument: c.instrument, parameter: c.parameter, value})
    }
    return {act, phrase: score.names[id], index, beats: page.chords.length,
            tempo, axes, parts, notes, controls}
  }
  function beat(index) {
    if (!page || !Number.isInteger(index) || index < 0 || index >= page.chords.length)
      throw new RangeError("Beat outside current bar")
    if (index <= lastBeat) return []
    lastBeat = index
    const table = score.stings[page.chords[index]], notes = []
    for (const id of pending) {
      const round = rounds.get(id) ?? 0
      rounds.set(id, round + 1)
      for (const [voice,midi,tick,duration,velocity,period,turn] of table[id]) {
        if (round % period === turn)
          notes.push({voice: score.voices[voice], midi, tick: index * 96 + tick, duration, velocity})
      }
    }
    pending.clear()
    return notes.sort((a,b) => a.tick - b.tick)
  }
  play()
  return {play, bar, beat, feel,
    sting(id) {
      if (!page || !stingers.includes(id)) return false
      pending.add(id)
      return true
    },
    mute(i, muted) {
      if (!Number.isInteger(i) || !score.layers[i] || !m.music_mute(session, i, muted))
        throw new RangeError("Unknown or stopped layer")
    },
    finish(won) { m.music_finish(session, won) },
    stop() { m.music_stop(session); clear() }
  }
}
