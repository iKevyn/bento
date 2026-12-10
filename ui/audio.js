// sons do app e gravação do microfone (wav 16 kHz mono)
let fim, msg, ultimo = 0
export function tocar(nome, v) {
  if (nome === 'enviar' || nome === 'receber') {
    if (!v.messageSounds) return
    if (nome === 'receber') { if (Date.now() - ultimo < 1500) return; ultimo = Date.now() }
    msg?.pause(); msg = new Audio(`sons/${nome}.wav`); msg.volume = v.soundVolume * .8; msg.play().catch(() => {})
  } else { fim?.pause(); fim = new Audio(`sons/${nome === 'fim' ? v.finishSoundName : nome}.wav`); fim.volume = v.soundVolume; fim.play().catch(() => {}) }
}
export async function gravar(nivel) {
  const som = await navigator.mediaDevices.getUserMedia({ audio: { channelCount: 1 } })
  const ctx = new AudioContext({ sampleRate: 16000 }), partes = []
  try {
    await ctx.audioWorklet.addModule('gravador.js')
    const no = new AudioWorkletNode(ctx, 'gravador')
    no.port.onmessage = ({ data }) => {
      partes.push(data)
      if (partes.length % 8 === 0) { let s = 0; for (const x of data) s += x * x; nivel(Math.max(0, Math.min(1, (10 * Math.log10(s / data.length + 1e-9) + 50) / 50))) }
    }
    ctx.createMediaStreamSource(som).connect(no)
  } catch (e) { som.getTracks().forEach(t => t.stop()); ctx.close(); throw e }
  return () => {
    som.getTracks().forEach(t => t.stop()); ctx.close()
    const n = partes.reduce((a, p) => a + p.length, 0), b = new DataView(new ArrayBuffer(44 + n * 2))
    const t = (o, s) => [...s].forEach((c, i) => b.setUint8(o + i, c.charCodeAt(0)))
    t(0, 'RIFF'); b.setUint32(4, 36 + n * 2, true); t(8, 'WAVEfmt '); b.setUint32(16, 16, true); b.setUint16(20, 1, true); b.setUint16(22, 1, true)
    b.setUint32(24, 16000, true); b.setUint32(28, 32000, true); b.setUint16(32, 2, true); b.setUint16(34, 16, true); t(36, 'data'); b.setUint32(40, n * 2, true)
    let o = 44
    for (const p of partes) for (const x of p) { b.setInt16(o, Math.max(-1, Math.min(1, x)) * 32767, true); o += 2 }
    return { wav: b.buffer, segundos: n / 16000 }
  }
}
