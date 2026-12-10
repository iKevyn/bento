// Quanto do plano já foi usado. `/usage` é comando local do Claude Code: não gasta tokens.
const MESES = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']

/** "Current session: 59% used · resets Dec 7 at 7:39pm (America/Sao_Paulo)" */
exports.ler = (out, nome, agora = new Date()) => {
  const l = (out || '').split(/\r?\n/).find(l => l.startsWith(nome + ':'))
  const m = l?.match(/: (\d+)% used(?: · resets ([A-Z][a-z]{2}) (\d+) at (\d+)(?::(\d+))?(am|pm))?/)
  if (!m) return null
  if (!m[2]) return { pct: +m[1], volta: null }
  const d = new Date(agora.getFullYear(), MESES.indexOf(m[2]), +m[3], (+m[4] % 12) + (m[6] === 'pm' ? 12 : 0), +(m[5] || 0))
  if (d < agora - 30 * 864e5) d.setFullYear(d.getFullYear() + 1) // "Jan 2" lido em dezembro
  return { pct: +m[1], volta: d.getTime() }
}
