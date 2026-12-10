// gera ui/icones.js com os ícones usados (Lucide, licença ISC)
import fs from 'node:fs'
const usa = ['search','plus','ellipsis','folder','panel-right','paperclip','mic','square','arrow-up','x','check','chevron-right','chevron-down','terminal','file-text','pencil','file-plus','globe','users','list-checks','wrench','reply','eye','clock','graduation-cap','circle-help','layout-grid','rotate-cw','settings','sun','moon','circle-alert','hand','log-in','circle-check','circle-stop','triangle-alert','maximize-2','columns-2','code-xml']
const out = {}
for (const n of usa) { const f = `node_modules/lucide-static/icons/${n}.svg`; if (!fs.existsSync(f)) { console.log('FALTA', n); continue }
  out[n] = [...fs.readFileSync(f, 'utf8').matchAll(/<(path|circle|rect|line|polyline|polygon|ellipse)\s([^>]*?)\/>/g)].map(m => [m[1], Object.fromEntries([...m[2].matchAll(/([\w-]+)="([^"]*)"/g)].map(a => [a[1], a[2]]))]) }
fs.writeFileSync('ui/icones.js', '// Lucide (ISC). Gerado por tools/icones.mjs\nexport default ' + JSON.stringify(out) + '\n')
