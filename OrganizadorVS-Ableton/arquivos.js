// arquivos.js
// Zip, listagem de áudios, duração e cópia. Roda no Node do Max (node.script).

const fs = require("fs");
const path = require("path");
const { execFile } = require("child_process");

const WIN = process.platform === "win32";

// Formatos que o Live abre.
const EXT_LIVE = new Set(["wav", "wave", "bwf", "aif", "aiff", "aifc", "flac", "mp3", "ogg", "m4a"]);

const ignorado = (nome) =>
  nome === "__MACOSX" || nome.startsWith("._") || [".ds_store", "thumbs.db", "desktop.ini"].includes(nome.toLowerCase());

function ehAudio(nome) {
  if (ignorado(nome)) return false;
  const m = /\.([A-Za-z0-9]+)$/.exec(nome);
  return !!m && EXT_LIVE.has(m[1].toLowerCase());
}

function entradaZipSegura(entrada) {
  if (typeof entrada !== "string" || entrada === "") return true;
  const e = entrada.replace(/\\/g, "/");
  if (e.startsWith("/") || /^[A-Za-z]:/.test(e)) return false;
  return e.split("/").every((p) => p !== ".." && !p.includes(":"));
}

// O Max no Mac entrega caminhos como "Macintosh HD:/Users/..."; o Node precisa de "/Users/...".
function caminhoDoMax(p) {
  if (WIN) return path.normalize(p.replace(/^\/([A-Za-z]:)/, "$1"));
  const m = /^([^/:]+):(\/.*)$/.exec(p);
  if (!m) return p;
  return fs.existsSync(m[2]) ? m[2] : path.join("/Volumes", m[1], m[2]);
}

function dentroDe(caminho, raiz) {
  const canon = (p) => { const r = path.resolve(p); return WIN ? r.toLowerCase() : r; };
  const c = canon(caminho), r = canon(raiz);
  return r.length > 3 && c.startsWith(r + path.sep);
}

function executar(exe, args) {
  return new Promise((resolve) => {
    execFile(exe, args, { maxBuffer: 64 * 1024 * 1024 }, (err, stdout) => resolve({ ok: !err, saida: String(stdout) }));
  });
}

// Lista áudios (recursivo) ordenados pelo caminho relativo.
function listarAudios(raiz) {
  const res = [];
  const visitar = (pasta, rel, nivel) => {
    if (nivel > 20) return;
    for (const e of fs.readdirSync(pasta, { withFileTypes: true })) {
      if (ignorado(e.name)) continue;
      const r = rel ? rel + "/" + e.name : e.name;
      if (e.isDirectory()) visitar(path.join(pasta, e.name), r, nivel + 1);
      else if (ehAudio(e.name)) res.push({ caminho: path.join(pasta, e.name), relativo: r, nome: e.name });
    }
  };
  visitar(raiz, "", 0);
  return res.sort((a, b) => (a.relativo.toLowerCase() < b.relativo.toLowerCase() ? -1 : 1));
}

const TAR_WIN = path.join(process.env.SystemRoot || "C:\\Windows", "System32", "tar.exe");

// Extrai o zip em destino depois de conferir que nenhuma entrada sai da pasta.
async function extrairZip(zip, destino) {
  const lista = WIN ? await executar(TAR_WIN, ["-tf", zip]) : await executar("/usr/bin/unzip", ["-Z1", zip]);
  if (!lista.ok) {
    if (WIN && !fs.existsSync(TAR_WIN)) {
      throw new Error("Não encontrei o tar.exe do Windows. Extraia o zip manualmente e escolha a pasta.");
    }
    throw new Error("Não consegui ler o zip (arquivo corrompido ou incompleto?).");
  }
  const ruim = lista.saida.split(/\r?\n/).find((e) => e && !entradaZipSegura(e));
  if (ruim) throw new Error(`O zip contém caminhos que apontam para fora da pasta (${ruim}). Por segurança, foi recusado.`);
  fs.mkdirSync(destino, { recursive: true });
  let r;
  if (WIN) r = await executar(TAR_WIN, ["-xf", zip, "-C", destino]);
  else {
    r = await executar("/usr/bin/ditto", ["-x", "-k", zip, destino]);
    if (!r.ok) r = await executar("/usr/bin/unzip", ["-qq", "-o", zip, "-d", destino]);
  }
  if (!r.ok) throw new Error("Falha ao extrair o zip.");
}

// Duração em segundos de WAV/AIFF lendo o cabeçalho; no Mac, outros formatos via afinfo.
// shortcut: no Windows só WAV/AIFF têm duração; FLAC/MP3/OGG/M4A ficam de fora até ler esses cabeçalhos também.
async function duracao(caminho) {
  try {
    const d = duracaoDoCabecalho(caminho);
    if (d > 0) return d;
  } catch (e) { /* tenta o afinfo */ }
  if (WIN) return null;
  const r = await executar("/usr/bin/afinfo", [caminho]);
  const m = /estimated duration:\s*([\d.]+)/.exec(r.saida);
  return m ? parseFloat(m[1]) : null;
}

function duracaoDoCabecalho(caminho) {
  const fd = fs.openSync(caminho, "r");
  try {
    const ler = (pos, n) => { const b = Buffer.alloc(n); return b.subarray(0, fs.readSync(fd, b, 0, n, pos)); };
    const tamanho = fs.fstatSync(fd).size;
    const cab = ler(0, 12);
    const id = cab.toString("latin1", 0, 4), tipo = cab.toString("latin1", 8, 12);
    if (id === "RIFF" && tipo === "WAVE") {
      let pos = 12, bytesPorSeg = 0;
      while (pos + 8 <= tamanho) {
        const c = ler(pos, 8);
        const nome = c.toString("latin1", 0, 4), n = c.readUInt32LE(4);
        if (nome === "fmt ") bytesPorSeg = ler(pos + 8, 16).readUInt32LE(8);
        if (nome === "data") return bytesPorSeg > 0 ? Math.min(n, tamanho - pos - 8) / bytesPorSeg : null;
        pos += 8 + n + (n % 2);
      }
    } else if (id === "FORM" && (tipo === "AIFF" || tipo === "AIFC")) {
      let pos = 12;
      while (pos + 8 <= tamanho) {
        const c = ler(pos, 8);
        const nome = c.toString("latin1", 0, 4), n = c.readUInt32BE(4);
        if (nome === "COMM") {
          const b = ler(pos + 8, 18);
          const quadros = b.readUInt32BE(2);
          const exp = (b.readUInt16BE(8) & 0x7fff) - 16383;
          const taxa = b.readUInt32BE(10) * 2 ** (exp - 31) + b.readUInt32BE(14) * 2 ** (exp - 63);
          return taxa > 0 ? quadros / taxa : null;
        }
        pos += 8 + n + (n % 2);
      }
    }
    return null;
  } finally {
    fs.closeSync(fd);
  }
}

// Caminho que ainda não existe: base/nome, base/nome (2), ...
function caminhoLivre(base, nome) {
  let p = path.join(base, nome);
  for (let n = 2; fs.existsSync(p); n++) p = path.join(base, `${nome} (${n})`);
  return p;
}

// Nomes de destino sem colisão ao achatar subpastas.
function nomesDestino(nomes) {
  const usados = new Set();
  return nomes.map((nome) => {
    const m = /^(.*)(\.[^.]+)$/.exec(nome);
    const base = m ? m[1] : nome, ext = m ? m[2] : "";
    let cand = nome;
    for (let n = 2; usados.has(cand.toLowerCase()); n++) cand = `${base} (${n})${ext}`;
    usados.add(cand.toLowerCase());
    return cand;
  });
}

module.exports = {
  WIN, ignorado, ehAudio, entradaZipSegura, caminhoDoMax, dentroDe, listarAudios, extrairZip,
  duracao, duracaoDoCabecalho, caminhoLivre, nomesDestino,
};
