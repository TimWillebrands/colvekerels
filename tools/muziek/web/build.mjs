// Run from the repository root after tools/muziek/build.sh.
import {readFileSync as read, writeFileSync, mkdirSync, existsSync, statSync} from "node:fs"
import {execFileSync as run} from "node:child_process"
import {gzipSync} from "node:zlib"
import {resolve} from "node:path"

const src = "tools/muziek/web/", bundle = "build/muziek/", out = "build/muziekkamer/"
const samples = "modules/muziek/klanken/monsters/", fonts = "sfeer/papier/letters/"
const cache = resolve("build/muziek-checks")
const tracks = ["zomeravond", "windeken", "dwaallicht", "springtij", "gildehof"]
const text = path => read(path, "utf8")
const pack = bytes => gzipSync(bytes, {level: 9}).toString("base64")
mkdirSync(out, {recursive: true})
mkdirSync(cache + "/bank", {recursive: true})
run(process.env.GODOT || "godot", ["--headless", "--path", ".", "--log-file", cache + "/room.log",
  "--script", src + "kamer.gd", "--", cache + "/room.json", ...tracks], {stdio:"inherit"})
const room = JSON.parse(text(cache + "/room.json"))
// The samples as ordinary sound files, unpacked from their banks by the game itself.
writeFileSync(cache + "/.gdignore", "")
run(process.env.GODOT || "godot", ["--headless", "--path", ".", "--log-file", cache + "/unpack.log",
  "--script", "tools/pak_klanken_uit.gd", "--", cache + "/unpacked"], {stdio:"inherit"})
const bank = {}
for (const [voice, spec] of Object.entries(room.instruments)) {
  const roots = spec.roots
  if (!roots.length) continue
  // Space recordings at roughly one octave. Preserve both ends of a wide range.
  spec.roots = roots.filter((root,i) => roots.length <= 3 || i % 2 === 0 || i === roots.length - 1)
  for (const root of spec.roots) {
    const name = spec.bank + "_" + String(root).padStart(3, "0") + ".wav"
    const path = cache + "/bank/" + name + ".mp3"
    if (!existsSync(path) || statSync(path).mtimeMs < statSync(samples + spec.bank + ".klk").mtimeMs)
      run("ffmpeg", ["-y", "-loglevel", "error", "-i", cache + "/unpacked/" + name, "-map_metadata", "-1",
        "-ar", "24000", "-ac", "1", "-codec:a", "libmp3lame", "-b:a", "48k", path])
    bank[voice + root] = read(path).toString("base64")
  }
}
const licenses = ["LICENSE.md", bundle + "Slarp-LICENSE", samples + "FluidR3-COPYING.txt",
  ...["IMFell", "UnifrakturMaguntia", "Veennoten"].map(n => fonts + "OFL-" + n + ".txt")]
const data = {room:pack(JSON.stringify(room)), bank, wasm:read(bundle+"music.wasm").toString("base64"),
  licenses:pack(licenses.map(text).join("\n\n")), scores:{}}
for (const id of tracks) data.scores[id] = pack(read(bundle + id + ".json"))
let css = text(src + "room.css")
for (const [name, file] of Object.entries({Fell:"IMFellEnglish-Regular.ttf", Fraktur:"UnifrakturMaguntia-Book.ttf", Notes:"Veennoten.otf"})) {
  css += "\n@font-face{font-family:"+name+";src:url(data:font/"+file.split(".")[1]+";base64,"+read(fonts+file).toString("base64")+")}"
}
const js = [bundle+"player.mjs", ...["sound.js","score.js","room.js"].map(f=>src+f)].map(text).join("\n")
const html = text(src+"room.html").replace("/*style*/", () => css)
  .replace("/*bundle*/", () => "const assets="+JSON.stringify(data)+"\n"+js)
writeFileSync(out+"index.html",html)
console.log(Object.keys(bank).length, "samples,", Buffer.byteLength(html), "bytes in",out+"index.html")
