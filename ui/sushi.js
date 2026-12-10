import { html, useEffect, useRef } from './vendor/preact.js'
// ingredientes em pixel (iguais aos do Mac). tinta = [claro, escuro]
const C = { o: 0x2b1d17, w: 0xfffaf2, n: 0x2f4a35, e: 0x2b1d17, k: 0xf1a5a0, s: 0xf0855a, S: 0xf9b892, t: 0xc8323a, T: 0xe46a70, y: 0xf5c842, p: 0xf07a4a, P: 0xfff0e4, r: 0xff7a2e, R: 0xffb46b, g: 0x7fbf5a, d: 0x2b1d17 }
export const hex = v => '#' + v.toString(16).padStart(6, '0')
const s = (nome, tinta, r) => ({ nome, tinta, rows: r.split(' ') })
export const SUSHI = {
  onigiri: s('Onigiri', [0xc2412d, 0xe0604a], '.....oo..... ....owwo.... ...owwwwo... ..owwwwwwo.. ..owewwewo.. .owkwwwwkwo. .owwwwwwwwo. owwnnnnnnwwo ownnnnnnnnwo onnnnnnnnnno .oooooooooo.'),
  salmao: s('Nigiri de salmão', [0xdc6a3e, 0xf28c5e], '............ ..oooooooo.. .osSssSssSo. osssSssSssso oSssSssSssSo .owwwwwwwwo. owwewwwwewwo owkwwwwwwkwo owwwwwwwwwwo .oooooooooo.'),
  maguro: s('Maguro', [0xb8303c, 0xe85a64], '............ ..oooooooo.. .otTttTttTo. otttTttTttto oTttTttTttTo .owwwwwwwwo. owwewwwwewwo owkwwwwwwkwo owwwwwwwwwwo .oooooooooo.'),
  tamago: s('Tamago', [0xb98512, 0xe8b440], '............ ..oooooooo.. .oyyyyyyyyo. oyyyyyyyyyyo onnnnnnnnnno oyyyyyyyyyyo .owwwwwwwwo. owwewwwwewwo owkwwwwwwkwo .oooooooooo.'),
  ebi: s('Ebi', [0xd4506a, 0xf27e92], 'oo.......... opoooooooo.. .opPpPpPpPo. .oppPpPpPppo ..oPpPpPpPo. .owwwwwwwwo. owwewwwwewwo owkwwwwwwkwo owwwwwwwwwwo .oooooooooo.'),
  maki: s('Maki', [0x3d6a4c, 0x7fb08e], '..oooooooo.. .onwwwwwwno. onwwwsswwwno onwwssssswno onwwwsswwwno onnwwwwwwnno onnnnnnnnnno onnwnnnnwnno onknnnnnnkno onnnnnnnnnno .oooooooooo.'),
  kappa: s('Kappamaki', [0x4f8f34, 0x8cc86a], '..oooooooo.. .onwwwwwwno. onwwwggwwwno onwwggggwwno onwwwggwwwno onnwwwwwwnno onnnnnnnnnno onnwnnnnwnno onknnnnnnkno onnnnnnnnnno .oooooooooo.'),
  uramaki: s('Uramaki', [0x8a5a3a, 0xc8966a], '..oooooooo.. .owwdwwwdwo. owwnnnnnnwwo ownsssggsnwo owwnnnnnnwwo owdwwwdwwwdo owwewwwwewwo owkwwdwwwkwo owdwwwwwdwwo .oooooooooo.'),
  temaki: s('Temaki', [0x2b7a74, 0x5ec2ba], 'oooooooooo.. ogsSgwsSgo.. owwwwwwwwno. .onnnnnnnno. .onwnnnnwno. .onknnnnkno. ..onnnnnno.. ..onnnnno... ...onnnno... ....onno.... .....oo.....'),
  sashimi: s('Sashimi', [0xe2557a, 0xff8fa8], '............ ...oooooooo. ..osSsSsSsSo .osSsSsSsSso osSsSsSsSsso ossesssessso oskssssskso. osssssssso.. .oooooooo...'),
  gunkan: s('Gunkan de ikura', [0xe0621c, 0xff8a40], '............ .o.oo.oo.o.. orRrrRrrRrro oRrrRrrRrrRo onnnnnnnnnno onnwnnnnwnno onknnnnnnkno onnnnnnnnnno onnnnnnnnnno .oooooooooo.'),
  wasabi: s('Wasabi', [0x6a9a26, 0xa4d45c], '............ .....oo..... ....oggo.... ...oggggo... ..oggggggo.. .oggeggeggo. .ogkggggkgo. oggggggggggo .oooooooooo.'),
}
export const sushi = id => SUSHI[id] || SUSHI.onigiri

function pintar(g, rows, px, cor) {
  rows.forEach((l, y) => [...l].forEach((ch, x) => { const c = cor(ch); if (c) { g.fillStyle = c; g.fillRect(x * px, y * px, px, px) } }))
}

/** pixel art nítida em canvas 12x11; o pulinho é CSS */
export function Sushi({ id, w = 28, anima = '' }) {
  const ref = useRef()
  useEffect(() => {
    const g = ref.current.getContext('2d'), rows = sushi(id).rows
    g.clearRect(0, 0, 144, 132)
    g.save(); g.translate(0, Math.round((11 - rows.length) * 6)); pintar(g, rows, 12, ch => ch in C && hex(C[ch])); g.restore()
  }, [id])
  return html`<canvas ref=${ref} width="144" height="132" class=${'sushi ' + anima} style=${{ width: w + 'px', height: w * 11 / 12 + 'px' }} />`
}

/** papel de parede: o mascote em 4 tons de cinza */
const cache = {}
export function papel(id, escuro) {
  return cache[id + escuro] ??= (() => {
    const c = document.createElement('canvas'); c.width = 148; c.height = 256
    const g = c.getContext('2d'), rampa = escuro ? [.95, .7, .45, .25] : [.12, .38, .62, .86]
    const cor = ch => {
      if (!(ch in C)) return
      const v = C[ch], lum = (.299 * (v >> 16) + .587 * (v >> 8 & 255) + .114 * (v & 255)) / 255, t = Math.round(rampa[Math.min(3, Math.floor(lum * 4))] * 255)
      return `rgb(${t},${t},${t})`
    }
    g.globalAlpha = escuro ? .07 : .09
    for (const [x, y] of [[24, 28], [98, 156], [-50, 156]]) { g.save(); g.translate(x, y); pintar(g, sushi(id).rows, 4, cor); g.restore() }
    return `url(${c.toDataURL()})`
  })()
}
