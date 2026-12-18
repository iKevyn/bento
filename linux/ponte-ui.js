// window.bento (o mesmo do preload.js do Windows) em cima do Tauri
(() => {
  const { invoke } = window.__TAURI__.core, { listen } = window.__TAURI__.event
  const espera = new Map(), ouvintes = new Map()
  let n = 0
  const pronto = listen('bento', ({ payload }) => {
    const m = JSON.parse(payload)
    if (m.ev) return (ouvintes.get(m.ev) || []).forEach(f => f(m.d))
    const p = espera.get(m.id); espera.delete(m.id)
    if (p) m.erro ? p[1](new Error(m.erro)) : p[0](m.r)
  })
  const envia = o => pronto.then(() => invoke('envia', { linha: JSON.stringify(o) }))
  window.bento = {
    chamar: (c, ...a) => new Promise((ok, erro) => { const id = ++n; espera.set(id, [ok, erro]); envia({ id, c, a }) }),
    mandar: (c, d) => envia({ c, a: [d] }),
    ouvir: (c, f) => ouvintes.set(c, [...(ouvintes.get(c) || []), f]),
    caminho: () => '',
    win: false,
  }
  addEventListener('focus', () => envia({ foco: true }))
  addEventListener('blur', () => envia({ foco: false }))
  document.documentElement.classList.add('linux')
})()
