// sessao.js
// Tradução entre a sessão do Ableton (lida pelo organizador_live.js) e o
// planejador. Sem Max e sem arquivos: testável fora do Live.
//
// O Live não guarda etiquetas em tracks/clips como o Reaper (P_EXT), então:
// - clip de VS = clip cujo nome começa com "N - " (o Organizador nomeia assim);
// - track de VS = track de áudio com pelo menos um clip de VS.
// shortcut: renomear o clip à mão faz o Organizador não o reconhecer mais; usar dados por track se o LOM oferecer.

const R = require("./core/regras");
const T = require("./core/titulo");
const P = require("./core/planejador");

const OUTROS = { id: "outros", nome: "Outros", cor: "#BDBDBD" };

const ehClipVS = (nome) => T.numeroDoRotulo(nome) != null;

// Grupo de uma track pelo nome: "Guitarra 1 L" -> base "Guitarra" -> regra -> "guitarras".
function grupoDaTrack(nome, regras) {
  const toks = R.tokens(R.minusculas(R.aparar(nome)));
  while (toks.length > 1 && R.modificador(toks[toks.length - 1].toLowerCase())) toks.pop();
  const base = toks.join(" ");
  const r = regras.find((x) => R.minusculas(x.nome) === base);
  return r ? r.grupo : OUTROS.id;
}

// Grupos da configuração, com "Outros" no fim (para áudios não reconhecidos).
const gruposComOutros = (grupos) => (grupos.some((g) => g.id === OUTROS.id) ? grupos : [...grupos, OUTROS]);

// snapshot: { tempo, tracks: [{nome, audio, clips: [{nome, inicio, fim}]}], cues: [{nome, tempo}] } (em beats)
function resumir(snapshot, regras) {
  const seg = (beats) => (beats * 60) / snapshot.tempo;
  let fimVS = null, fimSem = null, ultimo = 0;
  const tracks = snapshot.tracks.map((t) => {
    let vs = false;
    for (const c of t.clips || []) {
      if (ehClipVS(c.nome)) {
        vs = true;
        fimVS = Math.max(fimVS ?? -Infinity, seg(c.fim));
        ultimo = Math.max(ultimo, T.numeroDoRotulo(c.nome));
      } else {
        fimSem = Math.max(fimSem ?? -Infinity, seg(c.fim));
      }
    }
    vs = vs && t.audio;
    return { nome: t.nome, vs, grupo: vs ? grupoDaTrack(t.nome, regras) : null };
  });
  for (const c of snapshot.cues || []) ultimo = Math.max(ultimo, T.numeroDoRotulo(c.nome) || 0);
  return {
    tracks,
    sessao: {
      tracks: tracks.filter((t) => t.vs).map((t) => ({ nome: t.nome, grupo: t.grupo })),
      fimVS, fimSemEtiqueta: fimSem, ultimoNumero: ultimo,
    },
  };
}

// O que o organizador_live.js deve fazer, com índices finais das tracks.
// arquivos: chave "música|índice do stem" -> caminho do áudio copiado.
function execucao(plano, resumo, grupos, tempo, arquivos) {
  const ordem = P.ordemDosGrupos(grupos);
  const cor = Object.fromEntries(grupos.map((g) => [g.id, parseInt(g.cor.slice(1), 16)]));
  const lista = resumo.tracks.map((t) => (t.vs ? { grupo: t.grupo, chave: P.chave(t.nome, t.grupo) } : {}));
  const novasTracks = [];
  for (const n of plano.novasTracks) {
    const blocos = [];
    lista.forEach((t, i) => { if (t.grupo) blocos.push({ grupo: t.grupo, inicio: i, fim: i }); });
    const indice = P.posicaoNovaPasta(n.grupo, blocos, ordem, lista.length);
    lista.splice(indice, 0, { grupo: n.grupo, chave: P.chave(n.nome, n.grupo) });
    novasTracks.push({ nome: n.nome, indice, cor: cor[n.grupo] });
  }
  const indiceFinal = {};
  lista.forEach((t, i) => { if (t.chave && !(t.chave in indiceFinal)) indiceFinal[t.chave] = i; });
  const beats = (s) => (s * tempo) / 60;
  const clips = [], cues = [];
  plano.musicas.forEach((m, im) => {
    cues.push({ tempo: beats(m.inicio), nome: m.rotulo });
    m.stems.forEach((s, is) => {
      clips.push({ track: indiceFinal[s.chave], arquivo: arquivos[`${im}|${is}`], posicao: beats(s.posicao), nome: m.rotulo });
    });
  });
  return { novasTracks, clips, cues };
}

module.exports = { OUTROS, ehClipVS, grupoDaTrack, gruposComOutros, resumir, execucao };
