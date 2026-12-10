// Como cada ferramenta do Claude aparece na conversa.
const base = p => String(p || '').split(/[\\/]/).pop()
const umaLinha = s => { const t = String(s ?? '').replace(/\r?\n/g, ' ').trim(); return t.length > 140 ? t.slice(0, 140) + '…' : t }
const json = i => Object.keys(i).length ? JSON.stringify(i, null, 2).slice(0, 1500) : undefined
const mcp = n => n.split('_').filter(Boolean)

function descrever(nome, i = {}) {
  const r = (title, detail, body) => ({ title, detail, body })
  switch (nome) {
    case 'Bash': case 'PowerShell': return r(i.description || 'Rodou um comando', i.command)
    case 'Read': return r('Leu ' + base(i.file_path), i.file_path)
    case 'Edit': case 'MultiEdit': {
      let b = ''
      for (const e of (i.edits || [i]).slice(0, 6)) {
        for (const l of String(e.old_string || '').split('\n').slice(0, 40)) b += '-' + l + '\n'
        for (const l of String(e.new_string || '').split('\n').slice(0, 40)) b += '+' + l + '\n'
      }
      return r('Editou ' + base(i.file_path), i.file_path, b)
    }
    case 'Write': return r('Criou ' + base(i.file_path), i.file_path, String(i.content || '').split('\n').slice(0, 60).map(l => '+' + l).join('\n'))
    case 'Grep': return r(`Procurou "${i.pattern || ''}"`, i.path)
    case 'Glob': return r('Listou arquivos', i.pattern)
    case 'WebFetch': return r('Abriu uma página', i.url)
    case 'WebSearch': return r('Pesquisou na web', i.query)
    case 'Task': case 'Agent': return r('Chamou um ajudante', i.description, i.prompt)
    case 'TodoWrite': {
      const t = (i.todos || []).map(t => (t.status === 'completed' ? '✓ ' : t.status === 'in_progress' ? '▸ ' : '○ ') + (t.content || ''))
      return r('Atualizou o plano', t.length + ' itens', t.join('\n'))
    }
    case 'Skill': return r('Usou a skill ' + (i.skill || ''))
  }
  if (nome.startsWith('mcp__')) return r('Usou ' + mcp(nome).at(-1), mcp(nome)[1], json(i))
  return r('Usou ' + nome, undefined, json(i))
}

function tituloPergunta(nome) {
  return { Bash: 'Posso rodar esse comando?', PowerShell: 'Posso rodar esse comando?', Edit: 'Posso editar esse arquivo?', MultiEdit: 'Posso editar esse arquivo?',
    Write: 'Posso criar esse arquivo?', WebFetch: 'Posso abrir essa página?' }[nome] || `Posso usar ${nome.startsWith('mcp__') ? mcp(nome).at(-1) : nome}?`
}

module.exports = { descrever, tituloPergunta, umaLinha, base }
