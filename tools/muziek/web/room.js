const $ = id => document.getElementById(id)
const all = selector => [...document.querySelectorAll(selector)]
const sliders = [$("progress"),$("pressure"),$("rest")]
const bytes = s => Uint8Array.from(atob(s),x=>x.charCodeAt(0))
async function unpack(data) {
  const stream = new Blob([bytes(data)]).stream().pipeThrough(new DecompressionStream("gzip"))
  return new Response(stream).text()
}
let room, wasm, track, scoreData, player, replay
let mode="loading", revision=0, animation, muted = new Set(), octave = 4
const events = {vloed:"Vloed begint",eb:"Eb",golf_klaar:"Golf geslagen",lek:"Geest lekt",
  niveau:"Niveau erbij",foutloos:"Foutloos",bouw:"Toren erbij",sloop:"Sloop",oogst:"Barnsteen"}
const setText = (id,text) => { $(id).textContent = text }
function button(text,run,container) {
  const el=document.createElement("button")
  el.textContent = text
  el.className="box"
  el.onclick=run
  $(container).append(el)
  return el
}

function state(next) {
  mode = next
  const on = next==="playing"
  $("play").setAttribute("aria-label", on?"Pauzeer":"Speel")
  $("play").title = (on?"Pauzeer":"Speel")+" (spatie)"
  $("play").classList.toggle("paused-icon",on)
  $("play").disabled = next==="starting"
  $("stop").disabled = next==="idle"
  $("desk").disabled = ["loading","error"].includes(next)
  setText("status",next==="loading"?"Muziek laden…":"")
  setText("message",audio?.silent?silentMessage:
    next==="starting"?"Instrumenten stemmen…":
    on && !audio.samples?"Deze browser gebruikt syntheseklanken in plaats van de opnamen.":"")
  cancelAnimationFrame(animation)
  if (on) animation=requestAnimationFrame(frame)
}

function failure(e) {
  console.error(e)
  revision++
  resetClock()
  state("error")
  setText("status","De muziekkamer kon niet starten. "+e.message+" ")
  button("Probeer opnieuw",()=>location.reload(),"status")
}

function paintSlider(el) {
  const pct=el.value+"%"
  el.parentNode.style.setProperty("--pct",100*el.value/(el.max||100)+"%")
  const out=el.closest("label")?.querySelector("output")
  if (out) out.value=pct
}
function cue() {
  const [progress,pressure,rest] = sliders.map(el=>el.valueAsNumber/100)
  return {progress,pressure,rest, seconds:replay?.seconds??-1, target:replay?.target??-1}
}

function display(bar) {
  const act = track.acts[bar.act]
  setText("act",["I","II","III"][bar.act]+" · "+act.name)
  setText("bpm","♩ "+Math.round(bar.tempo)+" bpm")
  setText("phrase","Zin "+bar.phrase)
  setText("position","Maat "+bar.number+" · "+bar.beats+"/4")
  setText("key",act.key+" "+act.scale)
  $("meter").replaceChildren(...Array.from({length:bar.beats},()=>document.createElement("i")))
  updateLayers(bar)
  draw()
}

function rewind() {
  player.play(cue().progress)
  for(const i of muted) player.mute(i,true)
}
function preview() {
  rewind()
  previewBars = Array.from({length:3},(_,i)=>({...player.bar(cue()),number:i+1}))
  display(previewBars[0])
}
function updateLayers(bar) {
  if ($("parts").hidden) return
  const focus = document.activeElement?.dataset.layer
  $("layers").replaceChildren()
  track.parts.forEach((p,i)=>{
    const active = bar.parts.includes(i)
    if (!active && !muted.has(i) && ($("only").checked || (p.acts.length && !p.acts.includes(bar.act+1)))) return
    const el = button(p.label,()=>{
      if(muted.has(i)) muted.delete(i)
      else muted.add(i)
      if(mode==="idle") preview()
      else { player.mute(i,muted.has(i)); updateLayers(bar) }
    },"layers")
    el.dataset.layer=i
    el.title=muted.has(i)?"Laat weer meespelen":"Demp vanaf de volgende maat"
    el.setAttribute("aria-pressed",muted.has(i))
    el.classList.toggle("active",active)
    if(String(i)===focus) el.focus({preventScroll:true})
  })
  if (!$("layers").children.length) setText("layers","Geen actieve partijen.")
}

async function changeTrack() {
  const id=$("track").value
  const resume=mode==="playing"
  const ticket=++revision
  resetClock()
  player?.stop()
  manual()
  state("loading")
  const data = JSON.parse(await unpack(assets.scores[id]))
  const next = await createPlayer(wasm,data)
  if(ticket!==revision) return
  track=room.tracks[id]
  scoreData=data
  player=next
  player?.feel($("feel").valueAsNumber/100)
  muted.clear()
  $("voice").replaceChildren(...data.voices.map(id=>new Option(room.instruments[id].label,id)))
  selectVoice()
  $("stings").replaceChildren()
  for (const id of Object.keys(data.stings[0])) {
    const el = button(events[id]??id,async()=>{
      if(mode==="idle" || mode==="paused") await play()
      if(mode!=="playing" || !el.isConnected) return
      if(player.sting(id)) {
        el.classList.add("hit")
        setTimeout(()=>el.classList.remove("hit"),420)
      }
    },"stings")
  }
  $("endings").hidden=!data.phrases.some(row=>row[1]>=5)
  state("idle")
  preview()
  if(resume) await play()
}

async function play() {
  if(mode==="starting" || mode==="loading" || mode==="error") return
  try {
    if(mode==="playing") {
      clearInterval(timer)
      state("paused")
      if (audio.silent) silentOffset = nowSeconds()
      else await audio.ctx.suspend()
      return
    }
    const paused = mode==="paused", ticket=++revision
    state("starting")
    await audioOn()
    if(ticket!==revision) return
    if(audio.silent) {
      if(!paused) silentOffset=0
      silentStart=performance.now()
    }
    if(!paused) {
      try {
        await Promise.all(scoreData.voices.map(v=>audio.load(v)))
      } catch {
        audio.samples = false
      }
      if(ticket!==revision) return
      rewind()
      audio.begin()
      nextBeat=nowSeconds()+.06
      if (replay) replay.last=nextBeat
    }
    state("playing")
    timer = setInterval(clock,24)
    clock()
  } catch(e) { failure(e) }
}
function stop() {
  revision++
  resetClock()
  player.stop()
  manual()
  state("idle")
  preview()
}
function restart() { stop(); play() }
function setVolume() {
  const volume=$("volume")
  paintSlider(volume)
  if(audio) audio.master.gain.setTargetAtTime((volume.valueAsNumber/70)**2, audio.ctx.currentTime,.015)
  $("quiet").setAttribute("aria-pressed",volume.value==="0")
}
let lastVolume=65
$("quiet").onclick=()=>{
  const v=$("volume")
  if(v.valueAsNumber>0) {lastVolume=v.value;v.value=0}
  else v.value=lastVolume
  setVolume()
}
$("volume").oninput=setVolume
$("play").onclick=play
$("stop").onclick=stop
$("restart").onclick=restart
$("track").onchange=()=>changeTrack().catch(failure)
$("only").onchange=()=>updateLayers(shown??previewBars[0])
$("unmute").onclick=()=>{
  for(const i of muted) player.mute(i,false)
  muted.clear()
  if(mode==="idle") preview()
  else updateLayers(shown??previewBars[0])
}
for(const id of ["win","lose"]) $(id).onclick=async()=>{
  manual()
  if(mode==="idle" || mode==="paused") await play()
  if(mode==="playing") {
    player.finish(id==="win")
    setText("message","Het slot begint bij de volgende maat.")
  }
}

function manual() {
  replay=null
  $("manual").disabled=true
  for(const el of all("#matches button")) el.setAttribute("aria-pressed",false)
  setText("replay","Kies een wedstrijd om de drie schuiven automatisch te laten bewegen.")
}
$("manual").onclick=manual
paintSlider($("feel"))
$("feel").oninput=()=>{
  paintSlider($("feel"))
  player?.feel($("feel").valueAsNumber/100)
}
for(const el of sliders) {
  paintSlider(el)
  el.oninput=()=>{
    manual()
    paintSlider(el)
    if(mode==="idle") preview()
  }
}

function updateMatch(now) {
  const r=replay, m=r.match, speed=Number($("speed").value)
  const elapsed=Math.max(0,now-r.last)*speed
  r.last=now
  r.time+=elapsed
  const t=r.time/m.seconds
  if(t>=1) {
    player.finish(m.won)
    manual()
    setText("replay",m.won?"Gewonnen":"Verloren")
    return
  }
  const [spirits, lost]=m.points[Math.round(t*500)]
  const slot=(1-m.start)/m.waves
  const wave=Math.max(0,Math.floor((t-m.start)/slot))
  const left=m.start+(wave+m.ebb)*slot-t
  const lull=left>0
  r.seconds=lull?left*m.seconds/speed:-1
  r.target=lull?(wave+.5)/m.waves:-1
  const raw=Math.min(1,.75*Math.min(spirits/22,1)+.45*lost/m.cheeses+.22*Math.max(0,lost-r.lost))
  r.pressure+=(raw-r.pressure)*(1-Math.exp(-elapsed/(raw>r.pressure?3:11)))
  if(lost>r.lost) player.sting("lek")
  if(lull!==r.lull) player.sting(lull?"eb":"vloed")
  r.lost=lost
  r.lull=lull
  const values=[(wave+(lull?0:.5))/m.waves,r.pressure,lull?1:0]
  sliders.forEach((el,i)=>{el.value=Math.round(values[i]*100);paintSlider(el)})
  setText("replay","Golf "+(wave+1)+" van "+m.waves+" · "+(lull?"Eb":"Vloed")+" · "+spirits+" geesten · "+lost+" kazen weg")
}

const letters = "awsedftgyhujkolp"
const pitchName = n=>["C","C♯","D","D♯","E","F","F♯","G","G♯","A","A♯","B"][n%12]+(Math.floor(n/12)-1)
function selectVoice() {
  const spec = room.instruments[$("voice").value]
  octave = Math.max(0,Math.min(7,Math.floor((closest(spec.roots,60)??60)/12)-1))
  keys()
}
function keys() {
  $("down").disabled=octave<=0
  $("up").disabled=octave>=7
  setText("octave","Octaaf "+octave)
  $("keyboard").replaceChildren()
  let whites=0
  for(let i=0;i<25;i++){
    const black=[1,3,6,8,10].includes(i%12)
    const n=(octave+1)*12+i, key=button((letters[i]??"").toUpperCase(),null,"keyboard")
    key.className=black?"black":""
    key.title=pitchName(n)
    key.setAttribute("aria-label",key.title)
    if(black) key.style.left=whites/15*100+"%"
    else whites++
    key.onpointerdown=e=>{if(e.button===0) strike(key,n)}
    key.onclick=e=>{if(e.detail===0) strike(key,n)}
  }
}
async function strike(key,n) {
  if (mode==="paused") {setText("message","Hervat of stop de muziek om het klavier te spelen.");return}
  const id=$("voice").value, ticket=revision
  key.classList.add("held")
  setTimeout(()=>key.classList.remove("held"),240)
  try {
    await audioOn()
    await audio.load(id)
    if (ticket===revision && key.isConnected)
      audio.sound({voice:id,midi:n,velocity:.85},audio.ctx.currentTime+.01,.7,true)
  } catch(e) {if (ticket===revision) failure(e)}
}
$("voice").onchange=selectVoice
$("up").onclick=()=>{octave++;keys()}
$("down").onclick=()=>{octave--;keys()}
for (const tab of all("nav button")) tab.onclick=()=>{
  for(const el of all("nav button")) el.setAttribute("aria-pressed",el===tab)
  for(const panel of all(".panel")) panel.hidden=panel.id!==tab.getAttribute("aria-controls")
  updateLayers(shown??previewBars[0])
}
addEventListener("keydown",e=>{
  if(e.ctrlKey||e.altKey||e.metaKey||$("about").open||$("desk").disabled) return
  if(e.code==="Space" && !e.target.matches("input,select,button:not(#play)")) {
    e.preventDefault()
    if(!e.repeat) play()
  }
  if(e.target.matches("input,select") || $("keys").hidden || e.repeat) return
  const i=letters.indexOf(e.key.toLowerCase())
  if(i>=0) strike($("keyboard").children[i],12*(octave+1)+i)
})
$("info").onclick=async()=>{
  if (!track) return
  $("about").querySelector("h2").textContent=track.title
  $("about").querySelector("p").textContent=track.note
  $("about").showModal()
  $("about").querySelector("pre").textContent=await unpack(assets.licenses)
}

async function init(){
  room=JSON.parse(await unpack(assets.room))
  wasm=await WebAssembly.compile(bytes(assets.wasm))
  for (const id of Object.keys(assets.scores)) $("track").add(new Option(room.tracks[id].title,id))
  for(const m of room.matches) {
    const el=button(m.name,()=>{
      stop()
      replay={match:m,time:0,pressure:0,lost:0,lull:true}
      el.setAttribute("aria-pressed",true)
      $("manual").disabled=false
      sliders.forEach((el,i)=>{el.value=i===2?100:0;paintSlider(el)})
      play()
    },"matches")
  }
  setVolume()
  await changeTrack()
  new ResizeObserver(draw).observe($("paper"))
  await document.fonts?.load?.("40px Notes")
  draw()
}
init().catch(failure)
