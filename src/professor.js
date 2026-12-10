// "Por quê?" de cada passo, resumo ao concluir e a Trilha (porte de Professor/Aprendizado.swift).
const fs = require('node:fs')
const path = require('node:path')
const prefs = require('./prefs')
const amb = require('./ambiente')
const { umaLinha } = require('./descrever')

const CATEGORIAS = ['Arquivos e pastas', 'Terminal', 'Git', 'Planilhas e dados', 'Sites (HTML/CSS)', 'Programação', 'Apps e automações', 'Internet e APIs', 'Claude Code', 'Outros']
const QUEM = `Quem usa o Bento aprende vendo o que o Claude Code faz nos pedidos do dia a dia, sem tempo pra estudar. Não presuma a profissão nem o nível da pessoa: explique de um jeito que um iniciante entenda. Escreva em português do Brasil, tom de conversa, tratando por "tu", frases curtas e concretas. Nunca use travessão, markdown nem emoji.`
const arquivo = path.join(prefs.pasta, 'aprendizado.jsonl')

exports.explicar = async (c, itemId) => {
  const it = c.items.find(i => i.id === itemId)
  if (!it) return false
  if (it.explicacao) return true
  const pedido = c.items.findLast(i => i.kind === 'user' && i.date <= it.date)?.text ?? c.title
  const t = (await amb.perguntar(`${QUEM}

Explique este passo que o Claude Code executou. Responda com exatamente 3 linhas, neste formato:
O que faz: ...
Por que aqui: ...
Quando usar: ...

Se tiver um comando ou flag pouco óbvio, explique o pedaço principal dele.

Pedido da pessoa nessa conversa: ${pedido.slice(0, 600)}
Pasta: ${c.cwd}
Ferramenta: ${it.toolName}
Título: ${it.title || ''}
Detalhe: ${it.detail || ''}
Conteúdo: ${(it.body || '').slice(0, 1500)}
Resultado (início): ${(it.result || '').slice(0, 600)}`, 'haiku') || '').trim()
  if (t.length <= 20 || /not logged/i.test(t)) return false
  it.explicacao = t
  c.toca(it)
  return true
}

exports.resumir = async (c, pronto) => {
  const tools = c.items.filter(i => i.kind === 'tool')
  if (tools.length < 2) return
  const out = await amb.perguntar(`${QUEM}

Abaixo está uma conversa de trabalho concluída. Tire dela o que vale aprender.
Responda SÓ com um JSON válido, sem nada antes ou depois:
{"resumo": "1 frase do que foi feito", "conceitos": [{"nome": "nome curto do conceito ou ferramenta", "categoria": "uma de: ${CATEGORIAS.join(', ')}", "explicacao": "1 ou 2 frases: o que é e como apareceu aqui"}], "comando": "o comando ou trecho mais útil pra guardar, ou vazio"}
Escolha 2 ou 3 conceitos reais e reaproveitáveis (ex: git tag, metafield, fetch). Nada genérico como "ler arquivo".

Título: ${c.title}
Pasta: ${c.cwd}
Pedido inicial: ${(c.items.find(i => i.kind === 'user')?.text || '').slice(0, 800)}
Passos:
${tools.slice(-70).map(t => `- [${t.toolName}] ${t.title || ''} | ${umaLinha(t.detail)}${t.isError ? ' (deu erro)' : ''}`).join('\n')}
Resposta final do Claude (início): ${(c.items.findLast(i => i.kind === 'text' && i.text)?.text || '').slice(0, 800)}`, 'sonnet')
  let o
  try { o = JSON.parse(out.match(/\{[\s\S]*\}/)[0]) } catch { return }
  const conceitos = (o.conceitos || []).filter(x => x?.nome).map(x => ({ nome: String(x.nome), categoria: CATEGORIAS.includes(x.categoria) ? x.categoria : 'Outros', explicacao: String(x.explicacao || '') }))
  if (!conceitos.length) return
  const l = { id: c.id, date: new Date().toISOString(), titulo: c.title, pasta: c.pasta, resumo: String(o.resumo || ''), conceitos, comando: String(o.comando || '').trim() || undefined }
  fs.appendFileSync(arquivo, JSON.stringify(l) + '\n')
  pronto(l)
}

/** uma lição por conversa (concluir de novo substitui), a mais nova primeiro */
exports.licoes = () => {
  const m = new Map()
  try { for (const l of fs.readFileSync(arquivo, 'utf8').split('\n')) if (l) { try { const o = JSON.parse(l); m.set(o.id, o) } catch {} } } catch {}
  return [...m.values()].sort((a, b) => b.date.localeCompare(a.date))
}
