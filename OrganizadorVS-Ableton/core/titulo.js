// core/titulo.js
// Título da música a partir do nome do zip/pasta.
// Mesma lógica de OrganizadorVS/core/titulo.lua: manter as duas iguais.

const R = require("./regras");

const RUIDO = new Set(["vs", "multitrack", "multitracks", "stems", "stem", "playback",
  "multipista", "multipistas", "tracks"]);

const GENERICOS = new Set(["audio", "audios", "nova pasta", "new folder", "download", "downloads",
  "arquivo", "arquivos", "musica", "song", "untitled", "sem titulo"]);

const MINUSCULAS = new Set(["de", "da", "do", "das", "dos", "e", "a", "o", "as", "os", "em", "no",
  "na", "nos", "nas", "um", "uma", "com", "por", "pra", "para", "ao", "of", "the", "and", "in",
  "to", "el", "la", "y"]);

const NORM = { manterExtensao: true, manterBpm: true };

function ehTom(seg) {
  let s = R.aparar(R.semAcento(seg));
  s = s.replace(/^tom\s*:?\s*/i, "").replace(/^key\s*:?\s*/i, "");
  s = s.replace(/♯/g, "#").replace(/♭/g, "b");
  const m = /^([A-Ga-g][#b]?)\s*([A-Za-z]*)$/.exec(s);
  if (!m) return false;
  return ["", "m", "min", "maj", "major", "minor", "menor", "maior"].includes(m[2].toLowerCase());
}

function capitalizar(s) {
  return R.tokens(s).map((p, i) => {
    const min = R.minusculas(p);
    if (p === R.maiusculas(p) || p === min) {
      if (i > 0 && MINUSCULAS.has(R.semAcento(min))) return min;
      return R.capitalizarPalavra(min);
    }
    return p;
  }).join(" ");
}

const removerPalavras = (seg, conjunto) =>
  R.tokens(seg).filter((p) => !conjunto.has(R.normalizar(p, NORM))).join(" ");

function removerSequencia(seg, artista) {
  const palavras = R.tokens(seg);
  const norm = palavras.map((p) => R.normalizar(p, NORM));
  const n = artista.length;
  const out = [];
  let i = 0;
  while (i < palavras.length) {
    let casa = n > 0 && i + n <= palavras.length;
    for (let k = 0; casa && k < n; k++) if (norm[i + k] !== artista[k]) casa = false;
    if (casa) i += n; else out.push(palavras[i++]);
  }
  return out.join(" ");
}

const BPM_SEG = /[([]?\s*\d+[.,]?\d*\s*bpms?\s*[)\]]?/;

// { titulo, incerto, motivo }
function extrair(nomeOrigem, artistas) {
  let nome = R.nomeDoArquivo(nomeOrigem || "");
  nome = nome.replace(/\.zip$/i, "").replace(/_/g, " ");
  nome = nome.replace(/\s+[-–—]+\s+/g, "\x01").replace(/\s*\|\s*/g, "\x01");
  nome = nome.replace(/^\s*[-–—]+\s*/, "").replace(/\s*[-–—]+\s*$/, "");
  const artistasTok = (artistas || []).map((a) => R.tokens(R.normalizar(a, NORM))).filter((t) => t.length);
  const restantes = [];
  for (const seg of nome.split("\x01")) {
    let s = seg;
    let m = BPM_SEG.exec(R.minusculas(s));
    while (m) {
      s = s.slice(0, m.index) + " " + s.slice(m.index + m[0].length);
      m = BPM_SEG.exec(R.minusculas(s));
    }
    m = /(?<![A-Za-z])bpms?\s*:?\s*\d+[.,]?\d*/.exec(R.minusculas(s));
    if (m) s = s.slice(0, m.index) + " " + s.slice(m.index + m[0].length);
    s = R.aparar(s.replace(/\s+/g, " "));
    if (ehTom(s)) s = "";
    s = s.replace(/[([]\s*([^)\]]*?)\s*[)\]]/g, (todo, dentro) => (ehTom(dentro) ? " " : todo));
    for (const toks of artistasTok) s = removerSequencia(s, toks);
    s = removerPalavras(s, RUIDO);
    s = s.replace(/[([]\s*[)\]]/g, " ");
    s = R.aparar(s.replace(/\s+/g, " "));
    if (s !== "") restantes.push(s);
  }
  // "1 - Canção": o número na frente é a ordem da música
  if (restantes.length > 1 && /^\d{1,2}$/.test(restantes[0])) restantes.shift();
  const titulo = capitalizar(restantes[0] || "");
  const norm = R.normalizar(titulo, NORM);
  if (titulo === "") return { titulo: "", incerto: true, motivo: "vazio" };
  if (!/[A-Za-z]/.test(norm)) return { titulo, incerto: true, motivo: "sem_letras" };
  if (GENERICOS.has(norm) || norm.length < 2) return { titulo, incerto: true, motivo: "generico" };
  return { titulo, incerto: false };
}

const valido = (titulo) => typeof titulo === "string" && R.aparar(titulo) !== "";

function nomeDePasta(s) {
  s = s.replace(/[\\/:*?"<>|\x00-\x1f\x7f]/g, " ").replace(/\s+/g, " ");
  s = R.aparar(s).replace(/[. ]+$/, "");
  if (["con", "prn", "aux", "nul", "com1", "lpt1"].includes(s.toLowerCase())) s += "_";
  return s === "" ? "Sem titulo" : s;
}

const rotulo = (numero, titulo) => `${numero} - ${R.aparar(titulo)}`;

function numeroDoRotulo(nome) {
  const m = /^\s*(\d+)\s*-/.exec(nome || "");
  return m ? parseInt(m[1], 10) : null;
}

module.exports = { capitalizar, extrair, valido, nomeDePasta, rotulo, numeroDoRotulo, ehTom };
