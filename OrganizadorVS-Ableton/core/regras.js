// core/regras.js
// Identificação de stems por regras (termo -> nome final | grupo).
// Mesma lógica de OrganizadorVS/core/regras.lua (versão Reaper): manter as duas iguais.

const ACENTOS = {
  à: "a", á: "a", â: "a", ã: "a", ä: "a", å: "a",
  À: "A", Á: "A", Â: "A", Ã: "A", Ä: "A", Å: "A",
  ç: "c", Ç: "C",
  è: "e", é: "e", ê: "e", ë: "e",
  È: "E", É: "E", Ê: "E", Ë: "E",
  ì: "i", í: "i", î: "i", ï: "i",
  Ì: "I", Í: "I", Î: "I", Ï: "I",
  ñ: "n", Ñ: "N",
  ò: "o", ó: "o", ô: "o", õ: "o", ö: "o",
  Ò: "O", Ó: "O", Ô: "O", Õ: "O", Ö: "O",
  ù: "u", ú: "u", û: "u", ü: "u",
  Ù: "U", Ú: "U", Û: "U", Ü: "U",
  ý: "y", ÿ: "y", Ý: "Y",
  º: "o", ª: "a",
};

const semAcento = (s) => s.replace(/[^\x00-\x7f]/g, (c) => ACENTOS[c] || c);

// Só ASCII e Latin-1, como na versão Lua.
const minusculas = (s) =>
  s.replace(/[A-Z\u00C0-\u00D6\u00D8-\u00DE]/g, (c) => String.fromCharCode(c.charCodeAt(0) + 32));
const maiusculas = (s) =>
  s.replace(/[a-z\u00E0-\u00F6\u00F8-\u00FE]/g, (c) => String.fromCharCode(c.charCodeAt(0) - 32));

const capitalizarPalavra = (p) => {
  const c = Array.from(p);
  if (c.length === 0) return p;
  c[0] = maiusculas(c[0]);
  return c.join("");
};

const aparar = (s) => s.replace(/^\s+/, "").replace(/\s+$/, "");

const EXT_AUDIO = new Set(["wav", "wave", "aif", "aiff", "aifc", "flac", "mp3", "ogg", "opus",
  "m4a", "wv", "caf", "bwf", "w64"]);

function semExtensao(nome) {
  const m = /^(.+)\.([A-Za-z0-9]+)$/s.exec(nome);
  if (m && m[2].length <= 5 && !/^\d+$/.test(m[2])) return m[1];
  return nome;
}

function nomeDoArquivo(caminho) {
  const m = /([^/\\]+)[/\\]*$/.exec(caminho);
  return m ? m[1] : caminho;
}

// Remove "NNN BPM", "NNNbpm", "BPM NNN" (texto já em minúsculas, sem acento).
function removerBpm(s) {
  return s
    .replace(/\d+[.,]?\d*\s*-?\s*bpms?(?![A-Za-z])/g, " ")
    .replace(/(?<![A-Za-z])bpms?\s*[:-]?\s*\d+[.,]?\d*/g, " ")
    .replace(/(?<![A-Za-z])bpms?(?![A-Za-z])/g, " ");
}

function normalizar(nome, opcoes = {}) {
  let s = nome;
  if (!opcoes.manterExtensao) s = semExtensao(nomeDoArquivo(s));
  s = semAcento(minusculas(s));
  if (!opcoes.manterBpm) s = removerBpm(s);
  s = s.replace(/[^A-Za-z0-9]/g, " ");
  s = s.replace(/([A-Za-z])(\d)/g, "$1 $2").replace(/(\d)([A-Za-z])/g, "$1 $2");
  s = s.replace(/\s+/g, " ");
  return aparar(s);
}

const tokens = (s) => s.split(/\s+/).filter(Boolean);

const LADOS = {
  l: "L", r: "R", left: "L", right: "R", lft: "L", rgt: "R",
  esq: "L", dir: "R", esquerda: "L", direita: "R", esquerdo: "L", direito: "R",
};

function modificador(tok) {
  if (/^\d+$/.test(tok)) return String(parseInt(tok, 10));
  return Object.prototype.hasOwnProperty.call(LADOS, tok) ? LADOS[tok] : undefined;
}

const NORM_TERMO = { manterExtensao: true, manterBpm: true };

function compilar(lista) {
  const c = [];
  (lista || []).forEach((r, i) => {
    if (r && typeof r.termo === "string") {
      const toks = tokens(normalizar(r.termo, NORM_TERMO));
      if (toks.length > 0) {
        c.push({ tokens: toks, n: toks.length, nome: r.nome, grupo: r.grupo, termo: r.termo, indice: i });
      }
    }
  });
  return c;
}

function identificar(nomeArquivo, compiladas, gruposValidos) {
  const norm = normalizar(nomeArquivo);
  const toks = tokens(norm);
  const achados = [];
  let maior = 0;
  for (const termo of compiladas) {
    if (gruposValidos && !gruposValidos[termo.grupo]) continue;
    for (let pos = 0; pos <= toks.length - termo.n; pos++) {
      let casa = true;
      for (let k = 0; k < termo.n; k++) {
        if (toks[pos + k] !== termo.tokens[k]) { casa = false; break; }
      }
      if (casa) {
        achados.push({ termo, pos });
        if (termo.n > maior) maior = termo.n;
      }
    }
  }
  if (achados.length === 0) {
    return { status: "duvida", motivo: "sem_regra", candidatos: [], normalizado: norm };
  }
  const melhores = achados.filter((a) => a.termo.n === maior);
  const grupos = new Set(melhores.map((a) => a.termo.grupo));
  if (grupos.size > 1) {
    return {
      status: "duvida", motivo: "empate", normalizado: norm,
      candidatos: melhores.map((a) => ({ termo: a.termo.termo, nome: a.termo.nome, grupo: a.termo.grupo })),
    };
  }
  melhores.sort((a, b) => (a.pos !== b.pos ? a.pos - b.pos : a.termo.indice - b.termo.indice));
  const escolhido = melhores[0];
  const mods = [];
  for (let i = escolhido.pos + escolhido.termo.n; i < toks.length; i++) {
    const m = modificador(toks[i]);
    if (m) mods.push(m);
  }
  let nome = escolhido.termo.nome;
  if (mods.length > 0) nome += " " + mods.join(" ");
  return {
    status: "ok", nome, base: escolhido.termo.nome,
    grupo: escolhido.termo.grupo, termo: escolhido.termo.termo, normalizado: norm,
  };
}

function termoSugerido(nomeArquivo) {
  const toks = tokens(normalizar(nomeArquivo));
  while (toks.length > 0 && modificador(toks[toks.length - 1])) toks.pop();
  while (toks.length > 0 && /^\d+$/.test(toks[0])) toks.shift();
  return toks.join(" ");
}

function nomeSugerido(nomeArquivo) {
  let s = semExtensao(nomeDoArquivo(nomeArquivo));
  s = s.replace(/[_.]/g, " ");
  const m = /\d+[.,]?\d*\s*-?\s*bpms?/.exec(minusculas(s));
  if (m) s = s.slice(0, m.index) + " " + s.slice(m.index + m[0].length);
  s = s.replace(/\s[-–—]+\s/g, " ").replace(/^[-–—\s]+/, "").replace(/[-–—\s]+$/, "");
  s = aparar(s.replace(/\s+/g, " "));
  return tokens(s).map((p) => {
    const min = minusculas(p);
    if (p === maiusculas(p) || p === min) {
      if (LADOS[min] && min.length === 1) return maiusculas(p);
      return capitalizarPalavra(min);
    }
    return p;
  }).join(" ");
}

// Nomes repetidos na mesma música recebem " 2", " 3"... Altera e devolve a lista.
function nomesUnicos(itens) {
  const chave = (nome, grupo) => (grupo || "") + "\0" + minusculas(nome);
  const contagem = {};
  for (const it of itens) { const k = chave(it.nome, it.grupo); contagem[k] = (contagem[k] || 0) + 1; }
  const usados = new Set();
  for (const it of itens) { const k = chave(it.nome, it.grupo); if (contagem[k] === 1) usados.add(k); }
  const vistos = new Set();
  for (const it of itens) {
    const k = chave(it.nome, it.grupo);
    if (contagem[k] <= 1) continue;
    if (!vistos.has(k) && !usados.has(k)) {
      vistos.add(k);
      usados.add(k);
    } else {
      let n = 2;
      const base = it.nome;
      while (usados.has(chave(base + " " + n, it.grupo))) n++;
      it.nome = base + " " + n;
      usados.add(chave(it.nome, it.grupo));
    }
  }
  return itens;
}

function salvarRegra(lista, termo, nome, grupo) {
  const nt = normalizar(termo, NORM_TERMO);
  if (nt === "") return [false, "Termo vazio"];
  for (const r of lista) {
    if (normalizar(r.termo, NORM_TERMO) === nt) {
      r.nome = nome; r.grupo = grupo;
      return [true, "atualizada"];
    }
  }
  lista.push({ termo: nt, nome, grupo });
  return [true, "criada"];
}

module.exports = {
  semAcento, minusculas, maiusculas, capitalizarPalavra, aparar, EXT_AUDIO, semExtensao,
  nomeDoArquivo, removerBpm, normalizar, tokens, LADOS, modificador, compilar, identificar,
  termoSugerido, nomeSugerido, nomesUnicos, salvarRegra,
};
