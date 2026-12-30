// Schedule against the audio clock. A stalled output can only show the score.
class Orchestra {
  constructor() {
    this.ctx = new AudioContext()
    const c = this.ctx
    this.samples = !!document.createElement("audio").canPlayType("audio/mpeg")
    this.silent = false
    this.buffers = new Map()
    this.playing = new Set()
    this.master = c.createGain()
    if (c.createDynamicsCompressor) {
      const limit = c.createDynamicsCompressor()
      limit.threshold.value = -13
      limit.ratio.value = 8
      limit.knee.value = 8
      this.master.connect(limit).connect(c.destination)
    } else {
      const trim = c.createGain()
      trim.gain.value = .45
      this.master.connect(trim).connect(c.destination)
    }
    this.preview = c.createGain()
    this.preview.connect(this.master)
    this.voices = new Map()
  }

  async load(id) {
    if (!this.samples || this.silent) return
    const spec = room.instruments[id]
    for (const root of spec.roots) {
      const key = id + root
      if (!this.buffers.has(key)) {
        const decoded = this.ctx.decodeAudioData(bytes(assets.bank[key]).buffer)
        this.buffers.set(key, decoded)
        decoded.then(buffer => this.buffers.set(key,buffer), () => this.buffers.delete(key))
      }
      await this.buffers.get(key)
    }
  }

  begin() {
    this.clear()
    if (this.silent) return
    const c = this.ctx
    this.bus = c.createGain()
    this.bus.connect(this.master)
    if (!c.createDelay || !c.createConvolver) return
    this.echo = c.createDelay(4)
    this.feedback = c.createGain()
    this.feedback.gain.value = 0.21
    this.echo.connect(this.feedback).connect(this.echo)
    this.echo.connect(this.bus)
    this.hall = c.createConvolver()
    if (!this.impulse) {
      this.impulse = c.createBuffer(2, Math.floor(c.sampleRate * 1.65), c.sampleRate)
      for (let ch = 0; ch < 2; ch++) {
        const data = this.impulse.getChannelData(ch)
        for (let i=0; i<data.length; i++) data[i] = (Math.random()*2-1) * (1-i/data.length)**3
      }
    }
    this.hall.buffer = this.impulse
    this.wet = c.createGain()
    this.hall.connect(this.wet).connect(this.bus)
  }

  clear() {
    for (const source of this.playing) source.stop()
    this.playing.clear()
    this.voices.clear()
    for (const node of [this.bus, this.echo, this.feedback, this.hall, this.wet]) node?.disconnect()
  }

  prepare(bar, time) {
    if (this.silent) return
    const engine = {...track.engine}, settings = {}
    for (const {instrument,parameter,value} of bar.controls) {
      const cfg = instrument ? (settings[instrument] ??= {}) : engine
      cfg[parameter] = value
    }
    this.echo?.delayTime.setValueAtTime(Math.min(4, (engine.delay_beats ?? .5) * 60/bar.tempo),time)
    this.feedback?.gain.setValueAtTime(Math.min(.72, engine.delay_feedback ?? .21),time)
    this.wet?.gain.setValueAtTime(engine.reverb_mix ?? .42,time)
    this.settings = settings
  }

  sound(note, time, length, manual=false) {
    if (this.silent) return
    const c = this.ctx, id = note.voice
    const s = {...room.instruments[id], ...(!manual && this.settings[id])}
    const root = closest(s.roots, note.midi), pitch = note.pitch ?? note.midi
    const buffer = this.buffers.get(id + root)
    const src = buffer?.duration ? c.createBufferSource() : c.createOscillator()
    if (src.playbackRate) {
      src.buffer = buffer
      src.playbackRate.value = 2 ** ((pitch-root)/12 + s.tune)
      src.loop = s.mode === 1
      if (s.mode === 2) length = buffer.duration / src.playbackRate.value
    } else {
      src.frequency.value = 440 * 2 ** ((pitch-69)/12 + s.tune)
      src.type = s.roots.length ? (s.mode===1?"triangle":"sine") :
        ["sine","triangle","square","sawtooth"][Math.round(s.osc_shape*3)]
    }
    const gain = c.createGain(), env = gain.gain
    const peak = note.velocity * s.gain ** 2 * (buffer?.duration ? .9 : .16)
    const attack = Math.min(length*.8, Math.max(.002,s.attack))
    const end = time + length, release = Math.max(.012,s.release)
    env.setValueAtTime(0,time)
    env.linearRampToValueAtTime(peak,time+attack)
    env.linearRampToValueAtTime(peak*s.sustain,Math.min(end,time+attack+s.decay))
    env.setValueAtTime(peak*s.sustain,end)
    env.linearRampToValueAtTime(0,end+release)
    src.connect(gain)
    if (manual) gain.connect(this.preview)
    else {
      let channel = this.voices.get(id)
      if (!channel) {
        const filter = c.createBiquadFilter(), pan = c.createStereoPanner()
        const echo = this.echo && c.createGain(), hall = this.hall && c.createGain()
        pan.pan.value = s.pan
        filter.connect(pan).connect(this.bus)
        if (echo) pan.connect(echo).connect(this.echo)
        if (hall) pan.connect(hall).connect(this.hall)
        channel = {filter, echo, hall, live:new Map()}
        this.voices.set(id, channel)
      }
      channel.filter.frequency.setValueAtTime(150 * 120**s.cutoff, time)
      channel.echo?.gain.setValueAtTime(s.delay*.6,time)
      channel.hall?.gain.setValueAtTime(s.reverb,time)
      gain.connect(channel.filter)
      const prior = channel.live.get(note.midi)
      if (prior && prior.end > time) {
        prior.env.cancelScheduledValues(time)
        prior.env.setTargetAtTime(0,time,.003)
        prior.src.stop(time+.018)
      }
      channel.live.set(note.midi,{src,env,end:end+release})
    }
    this.playing.add(src)
    src.onended = () => {
      this.playing.delete(src)
      const live = this.voices.get(id)?.live
      if (live?.get(note.midi)?.src === src) live.delete(note.midi)
      src.disconnect()
      gain.disconnect()
    }
    src.start(time)
    src.stop(end+release+.005)
  }
}

function closest(roots, pitch) {
  return roots.reduce((best,n) => Math.abs(n-pitch)<Math.abs(best-pitch) ? n : best, roots[0])
}

let audio, timer, upcoming, shown, nextBeat, boundary, beatIndex, count, finishedAt
let silentStart = 0, silentOffset = 0
const silentMessage = "Stille partituur · Open het bestand in Chrome voor geluid."
const nowSeconds = () => audio.silent ?
  silentOffset + (performance.now()-silentStart)/1000 : audio.ctx.currentTime
async function audioOn() {
  audio ??= new Orchestra()
  setVolume()
  if (audio.silent) return
  const c = audio.ctx
  if (c.state!=="running") await c.resume()
  if (c.currentTime===0) {
    await new Promise(resolve=>setTimeout(resolve,150))
    if (c.currentTime===0 && c.state==="running") {
      audio.silent=true
      setText("message",silentMessage)
    }
  }
}

function resetClock() {
  clearInterval(timer)
  audio?.clear()
  upcoming = shown = null
  finishedAt = 0
  count = 0
  beatIndex = 0
  historyBars = []
  $("cursor").hidden = true
}

function schedule() {
  const now = nowSeconds()
  if (finishedAt) {
    if (now >= finishedAt) stop()
    return
  }
  // Recover from a suspended tab without firing a backlog of old beats.
  if (nextBeat < now - .1) {
    nextBeat = now+.04
    beatIndex = 0
  }
  // A player may come in 45 milliseconds before the bar line.
  if (nextBeat > now+.16) return
  if (!beatIndex) {
    if (replay) updateMatch(nextBeat)
    const bar = player.bar(cue())
    if (!bar) {
      finishedAt = nextBeat+1
      return
    }
    const seconds = 60/bar.tempo
    upcoming = {...bar,start:nextBeat, number:++count, seconds}
    boundary = nextBeat + bar.beats*seconds
    audio.prepare(bar,nextBeat)
    for (const n of bar.notes) audio.sound(n,nextBeat + n.tick*seconds/96, n.duration*seconds/96)
  }
  const b = upcoming ?? shown
  for (const n of player.beat(beatIndex)) {
    audio.sound(n,b.start+n.tick*b.seconds/96,n.duration*b.seconds/96)
    b.notes.push(n)
    if (shown === b) draw()
  }
  beatIndex = (beatIndex+1) % b.beats
  nextBeat = beatIndex ? nextBeat+b.seconds : boundary
}

function clock() {
  try {
    if (upcoming && nowSeconds() >= upcoming.start) {
      shown = upcoming
      upcoming = null
      historyBars.push(shown)
      historyBars = historyBars.slice(-3)
      display(shown)
    }
    schedule()
  } catch (e) { failure(e) }
}
