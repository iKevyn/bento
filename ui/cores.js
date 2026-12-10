import { sushi, hex } from './sushi.js'
const mix = (a, b, t) => [16, 8, 0].reduce((r, s) => r | Math.round((a >> s & 255) * t + (b >> s & 255) * (1 - t)) << s, 0)
/** arroz e laca, com um pinguinho da cor do ingrediente */
export function paleta(escuro, sushiId) {
  const ac = sushi(sushiId).tinta[escuro ? 1 : 0]
  const c = (l, d) => hex(escuro ? d : l), w = (l, d, t) => hex(mix(ac, escuro ? d : l, t))
  return {
    '--win': w(0xfffaf2, 0x1d1512, escuro ? .05 : .035), '--side': w(0xf8f0e4, 0x181110, escuro ? .07 : .06), '--panel': w(0xffffff, 0x2a201b, escuro ? .04 : 0),
    '--panel2': w(0xf3ebdf, 0x33271f, .06), '--line': w(0xeadfce, 0x3a2d27, .08), '--ink': c(0x2a1d17, 0xf4eadf), '--mute': c(0x8a7768, 0xa8968a),
    '--lacca': hex(ac), '--eu': hex(escuro ? mix(ac, 0, .82) : ac), '--laccaSoft': hex(mix(ac, escuro ? 0x1d1512 : 0xffffff, escuro ? .28 : .16)),
    '--ok': c(0x3f8f5a, 0x6cc28a), '--okSoft': c(0xe1f0e5, 0x22362a), '--amber': c(0xc98a1b, 0xe0a83c), '--add': c(0xe4f3e8, 0x1f3326), '--del': c(0xfbe4df, 0x44231d),
    '--tile': escuro ? 'rgba(255,255,255,.08)' : 'rgba(255,255,255,.6)',
  }
}
const basic = '000000 c23621 25bc24 adad27 492ee1 d338d3 33bbc8 cbcccd 818383 fc391f 31e722 eaec23 5833ff f935f8 14f0f0 e9ebeb'
const p = (bg, fg, cursor, sel, ansi) => ({ bg, fg, cursor, sel, ansi: ansi.split(' ') })
const creeperC = p('#f5f8f1', '#1f2a1c', '#3e9b35', '#5ebe5040', '1f2a1c c13b2e 2f7d27 9a6a00 2f63a8 8d3fa3 1f8476 6e7a69 8a9785 e0503f 43a838 b88300 3d7cc9 a855c2 28a08f b4bfae')
const creeperE = p('#0f140e', '#dfeed8', '#7bd96b', '#5ec24f47', '171f15 ff5a4a 7bd96b e8c860 6fa8ff c57cff 5fd6c0 cfdcc9 3f4f3a ff7d70 a2ec93 f5dc8a 9cc4ff d9a3ff 8fe8d6 ffffff')
const pro = p('#000000', '#f2f2f2', '#4d4d4d', '#414141', basic)
/** temas do terminal. fixo: true = sempre escuro, false = sempre claro */
export const TEMAS = {
  bento: { nome: 'Bento', claro: p('#fffaf2', '#2b1d17', '#c2412d', '#c2412d2e', '2b1d17 c2412d 4f7a3f a8670a 3d6aa8 b84a78 2b8585 7a6a62 9c8a80 d9553f 5f9a4c c98516 5287cc d0628f 36a3a3 b8a89c'),
    escuro: p('#1d1512', '#f3e6d8', '#e0614a', '#c2412d52', '3a2a24 f07a62 9cc48a e8b45c 7aa6e8 e89ab8 6fc4c4 d8c8b8 6a5248 ff9580 b4dba2 f5cf8c 9cc2f5 f5b5cf 8fd8d8 fffaf2') },
  basic: { nome: 'Terminal', claro: p('#ffffff', '#000000', '#929292', '#b3d7ff', basic), escuro: p('#1e1e1e', '#e6e6e6', '#999999', '#3f5c8c', basic) },
  pro: { nome: 'Pro', claro: pro, escuro: pro },
  ender: { nome: 'Ender', fixo: true, claro: p('#fffafa', '#2a1f22', '#ef6f8f', '#ef6f8f38', '2a1f22 c9302c 3f7d4f a8670a 3d6fb0 c93f7a 2b8a8a 7a6a6e 9c8a8f e2557a 4f9a62 c98516 5287cc e2659a 36a3a3 b8a8ac'),
    escuro: p('#0a090d', '#e9e2f5', '#e079fa', '#c45cff47', '16131c ff4f7a 7ee0b4 f2c97d 9b6bff d65cff 8fb8ff d9d0e8 4a3f5c ff7a9b a3f0cd ffdca0 b894ff e98bff b3d0ff ffffff') },
  creeper: { nome: 'Creeper', fixo: true, claro: creeperC, escuro: creeperE },
  sushi: { nome: 'Sushi', fixo: false, claro: p('#fff8f4', '#2b1d20', '#e2557a', '#e2557a33', '2b1d20 c8324a 3e7a4c a8670a 3d6aa8 c93f7a 2b8585 7a6a6e 9c8a8f e2557a 4f9a62 c98516 5287cc e2659a 36a3a3 b8a8ac'),
    escuro: p('#1c1517', '#f6e9e6', '#ff8fa8', '#e2557a4d', 'f6e9e6 ff6b7d 86c98e e8b45c 7aa6e8 f08ab8 6fc4c4 cbb9b6 8a7578 ff8b9a a4dda9 f5cf8c 9cc2f5 f7a9d0 8fd8d8 ffffff') },
  'creeper-claro': { nome: 'Creeper Claro', fixo: false, claro: creeperC, escuro: creeperE },
  noite: { nome: 'Noite', claro: p('#eef1f6', '#2e3440', '#5e81ac', '#88c0d059', '3b4252 bf616a 5f8a4f b08a3e 5e81ac 9a6a96 4c8f9c 7b8394 4c566a d0707a 6f9a5f c09a4e 6e91bc aa7aa6 5c9fac 9ba3b4'),
    escuro: p('#15171c', '#d8dee9', '#88c0d0', '#4c566a99', '3b4252 bf616a a3be8c ebcb8b 81a1c1 b48ead 88c0d0 e5e9f0 4c566a d08770 b4d39c f0d399 8fbcbb c895bf 93ccdc eceff4') },
}
export const sistema = matchMedia('(prefers-color-scheme: dark)')
/** igual ao Mac: botão sol/lua manda, depois o tema fixo, depois o modo */
export const escuro = v => v.darkMode ?? TEMAS[v.themeId]?.fixo ?? (v.mode === 'system' ? sistema.matches : v.mode === 'dark')
