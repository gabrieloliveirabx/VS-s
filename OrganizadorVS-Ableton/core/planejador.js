// core/planejador.js
// Calcula, sem tocar na sessão, onde cada música entra, quais tracks
// reaproveitar/criar e quais marcadores criar.
// Mesma lógica de OrganizadorVS/core/planejador.lua: manter as duas iguais.

const R = require("./regras");
const T = require("./titulo");

const EPS = 1e-9;

const chave = (nome, grupo) => (grupo || "") + "\0" + R.minusculas(R.aparar(nome || ""));

function precisaPerguntarAudio(sessao) {
  const fs = sessao.fimSemEtiqueta;
  if (fs == null) return false;
  return sessao.fimVS == null || fs > sessao.fimVS + EPS;
}

function inicio(sessao, espaco, comecarAposAudio) {
  let fim = sessao.fimVS;
  if (comecarAposAudio && sessao.fimSemEtiqueta != null) {
    if (fim == null || sessao.fimSemEtiqueta > fim) fim = sessao.fimSemEtiqueta;
  }
  return fim == null ? 0 : fim + espaco;
}

const ordemDosGrupos = (grupos) => Object.fromEntries(grupos.map((g, i) => [g.id, i + 1]));

// Mesmo contrato do planejar() em Lua. Retorna [plano] ou [null, mensagem].
function planejar(params) {
  const grupos = params.grupos || [];
  const ordem = ordemDosGrupos(grupos);
  const espaco = Number(params.espaco) || 0;
  if (espaco < 0) return [null, "O espaço entre músicas não pode ser negativo."];
  const sessao = params.sessao || {};
  const musicas = params.musicas || [];
  if (musicas.length === 0) return [null, "Nenhuma música para incluir."];
  if (precisaPerguntarAudio(sessao) && params.comecarAposAudio == null) {
    return [null, "Falta decidir se a inclusão começa após o áudio existente."];
  }

  const existentes = new Set((sessao.tracks || []).map((t) => chave(t.nome, t.grupo)));
  const plano = { musicas: [], novasTracks: [], gruposUsados: [] };
  const novas = new Set();
  const usados = new Set();
  let pos = inicio(sessao, espaco, params.comecarAposAudio);
  let numero = Number(sessao.ultimoNumero) || 0;

  for (let im = 0; im < musicas.length; im++) {
    const m = musicas[im];
    if (!T.valido(m.titulo)) return [null, `A música ${im + 1} está sem título.`];
    if (!m.stems || m.stems.length === 0) return [null, `"${m.titulo}" não tem áudios.`];
    numero++;
    const titulo = R.aparar(m.titulo);
    const saida = {
      numero, titulo, rotulo: T.rotulo(numero, titulo), pasta: T.nomeDePasta(T.rotulo(numero, titulo)),
      inicio: pos, stems: [], indiceOrigem: im,
    };
    const copia = [];
    for (const s of m.stems) {
      if (!s.grupo || !ordem[s.grupo]) {
        return [null, `"${titulo}": a track "${s.nome || s.arquivo || "?"}" está sem grupo válido.`];
      }
      if (!s.nome || R.aparar(s.nome) === "") return [null, `"${titulo}": há uma track sem nome.`];
      const c = Number(s.comprimento);
      if (!(c > 0)) return [null, `"${titulo}": não foi possível ler a duração de "${s.arquivo || s.nome}".`];
      copia.push({ arquivo: s.arquivo, nome: R.aparar(s.nome), grupo: s.grupo, comprimento: c });
    }
    R.nomesUnicos(copia);
    let maior = 0;
    for (const s of copia) {
      if (s.comprimento > maior) maior = s.comprimento;
      const k = chave(s.nome, s.grupo);
      if (!existentes.has(k) && !novas.has(k)) {
        novas.add(k);
        plano.novasTracks.push({ nome: s.nome, grupo: s.grupo, ordemEntrada: plano.novasTracks.length + 1 });
      }
      usados.add(s.grupo);
      saida.stems.push({ ...s, posicao: pos, chave: k });
    }
    saida.fim = pos + maior;
    saida.comprimento = maior;
    plano.musicas.push(saida);
    pos = saida.fim + espaco;
  }

  plano.novasTracks.sort((a, b) =>
    ordem[a.grupo] !== ordem[b.grupo] ? ordem[a.grupo] - ordem[b.grupo] : a.ordemEntrada - b.ordemEntrada);
  plano.gruposUsados = grupos.filter((g) => usados.has(g.id)).map((g) => g.id);
  plano.ultimoNumero = numero;
  return [plano];
}

// Onde inserir um bloco do grupo, dados os blocos existentes {grupo, inicio, fim} (índices 0-based).
function posicaoNovaPasta(grupoId, pastasExistentes, ordem, totalTracks) {
  const alvo = ordem[grupoId] ?? Infinity;
  let depois = null, antes = null;
  for (const p of pastasExistentes) {
    const o = ordem[p.grupo] ?? Infinity;
    if (o > alvo) { if (!depois || p.inicio < depois.inicio) depois = p; }
    else if (!antes || p.fim > antes.fim) antes = p;
  }
  if (depois && (!antes || depois.inicio > antes.fim)) return depois.inicio;
  if (antes) return antes.fim + 1;
  if (depois) return depois.inicio;
  return totalTracks;
}

module.exports = { chave, precisaPerguntarAudio, inicio, planejar, ordemDosGrupos, posicaoNovaPasta };
