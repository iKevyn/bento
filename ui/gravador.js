registerProcessor('gravador', class extends AudioWorkletProcessor {
  process([e]) { if (e[0]) this.port.postMessage(e[0].slice()); return true }
})
