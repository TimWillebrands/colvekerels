// A two-staff reduction. Quantize only the drawing, leaving performed times alone.
let historyBars = [], previewBars = [], cursorX, cursorSpan
const ink = "#322217"
function draw() {
  const canvas = $("score"), w = canvas.clientWidth, h = canvas.clientHeight
  if (!w || !track) return
  const pixels = Math.min(3, devicePixelRatio || 1)
  canvas.width = Math.round(w*pixels)
  canvas.height = Math.round(h*pixels)
  const c = canvas.getContext("2d")
  c.scale(pixels,pixels)
  c.fillStyle = c.strokeStyle = ink
  function line(a,b,x,y,width=1) {
    c.lineWidth = width
    c.beginPath()
    c.moveTo(a,b)
    c.lineTo(x,y)
    c.stroke()
  }
  const gap = Math.min(h/19, w/35, 11)
  const bars = w < 520 ? 1 : w < 750 ? 2 : 3
  const list = shown ? historyBars.slice(-bars) : previewBars.slice(0,bars)
  if (!list.length) return
  const size = 4*gap
  const top = h/2 - gap*6.2, bottom = h/2 + gap*2.2
  const left = gap*1.6, intro = gap*7.1, width = (w-intro-5)/bars
  function glyph(n,x,y) {
    c.font = size+"px Notes"
    c.fillText(String.fromCodePoint(n),x,y)
  }
  const beats = list[0].beats
  for (const y of [top,bottom]) {
    for(let i=0;i<5;i++) line(left,y+i*gap,w-4,y+i*gap,.86)
    glyph(y===top?0xe050:0xe062,left+4,y+(y===top?3:1)*gap)
    glyph(0xe080+beats,left+gap*3.4,y+gap)
    glyph(0xe084,left+gap*3.4,y+gap*3)
  }
  line(left,top,left,bottom+4*gap,2)
  // The game's subset font has no grand staff brace.
  for (const sign of [-1,1]) {
    const mid=h/2, edge=mid+sign*gap*6.2
    c.beginPath()
    c.moveTo(left-3,edge)
    c.bezierCurveTo(-gap,edge-sign*gap,2*gap,mid+sign*gap*.7,0,mid)
    c.bezierCurveTo(2.6*gap,mid+sign*gap*.65,0,edge-sign*gap,left-3,edge)
    c.fill()
  }
  for(let i=1;i<=bars;i++) line(intro+i*width,top,intro+i*width,bottom+gap*4,1.3)
  line(w-2,top,w-2,bottom+gap*4,2.4)
  const pos = [0,0,1,1,2,3,3,4,4,5,5,6]
  list.forEach((bar,i) => {
    const x0 = intro + i*width + gap*.7, span = width-gap*1.8
    if (bar===shown) { cursorX = x0; cursorSpan = span }
    c.font = "italic 14px Fell, Georgia"
    c.fillStyle = "#795734"
    c.fillText(String(bar.number),x0-gap*.9,top-1.85*gap)
    c.fillStyle = ink
    for (const upper of [true,false]) {
      const chords = new Map(), y0 = upper ? top : bottom
      for(const n of bar.notes) {
        if ((n.midi>=60) !== upper) continue
        const tick = Math.min(96*bar.beats-12,Math.max(0, Math.round((n.written ?? n.tick)/12)*12))
        if(!chords.has(tick)) chords.set(tick,[])
        chords.get(tick).push(n)
      }
      if (!chords.size) { glyph(0xe4e3,x0+span/2,y0+2*gap); continue }
      const groups = [...chords].sort((a,b)=>a[0]-b[0])
      const dense = groups.length>width/(gap*1.55)
      for (const [j,[tick,notes]] of groups.entries()) {
        const x = x0+tick/(96*bar.beats)*span
        const raw = notes.map(n=>n.midi)
        const heads = [...new Set(raw)].sort((a,b)=>a-b)
        const selected = dense ? [upper ? heads.at(-1) : heads[0]] : heads
        const duration = Math.min(Math.max(...notes.map(n=>n.duration)),
          (groups[j+1]?.[0] ?? bar.beats*96)-tick)
        const ys = new Map()
        for (const midi of selected) {
          let step = (Math.floor(midi/12)-1)*7+pos[midi%12]-(upper?30:18)
          while (step>12) step-=7
          while (step< -4) step+=7
          ys.set(step,midi)
        }
        const low = Math.min(...ys.keys()), high = Math.max(...ys.keys())
        const up = (low+high)<8
        const Y = s => y0+(8-s)*gap/2
        for(let s=-2;s>=low;s-=2) line(x-.4*gap,Y(s),x+1.55*gap,Y(s))
        for(let s=10;s<=high;s+=2) line(x-.4*gap,Y(s),x+1.55*gap,Y(s))
        let prev = -99
        for (const [step,midi] of [...ys].sort((a,b)=>a[0]-b[0])) {
          const y = Y(step)
          if(!dense && [1,3,6,8,10].includes(midi%12)) glyph(0xe262,x-1.08*gap,y)
          const shift = step === prev+1 ? gap*.96 : 0
          glyph(duration>=355?0xe0a2:duration>=168?0xe0a3:0xe0a4,x+shift,y)
          if(!shift) prev=step
        }
        if(duration<355) {
          const sx=x+(up?1.12:.06)*gap, end=Y(up?high:low)+(up?-1:1)*gap*3.05
          line(sx,Y(up?low:high),sx,end,1.35)
          if(duration<72 && !dense) glyph((up?0xe240:0xe241)+(duration<34?2:0),sx,end)
        }
      }
    }
  })
}

function frame() {
  if (mode!=="playing") return
  if (shown) {
    const at = Math.max(0,Math.min(shown.beats,(nowSeconds()-shown.start)/shown.seconds))
    $("cursor").hidden = false
    $("cursor").style.transform = "translateX("+(cursorX + at/shown.beats*cursorSpan)+"px)"
    const active = Math.min(shown.beats-1,Math.floor(at))
    for (const [i,dot] of [...$("meter").children].entries()) dot.classList.toggle("on",i===active)
  }
  animation=requestAnimationFrame(frame)
}
