// organizador.js — roda no [node.script] do dispositivo.
// Prepara as músicas (zip, títulos, regras, duração), planeja e copia os áudios.
// Quem mexe na sessão do Live é o organizador_live.js, a pedido daqui:
//   daqui  -> "lerSessao"         -> live: devolve "sessao <json>"
//   daqui  -> "executar <json>"   -> live: devolve "feito <json>"

const Max = require("max-api");
const fs = require("fs");
const os = require("os");
const path = require("path");
const R = require("./core/regras");
const T = require("./core/titulo");
const P = require("./core/planejador");
const C = require("./core/config");
const S = require("./sessao");
const A = require("./arquivos");

const PASTA = path.join(os.homedir(), "Music", "Organizador de VS");
const CONFIG = path.join(PASTA, "config.json");
const TEMP = path.join(os.tmpdir(), "OrganizadorVS-Ableton");

let musicas = []; // { origem, titulo, incerto, stems: [{arquivo, nomeArquivo, nome, grupo, comprimento, duvida}], avisos }
let ocupado = false;
let aguardandoLive = false; // o organizador_live.js está trabalhando
let pendente = null; // { cfg, grupos } enquanto espera a sessão

const status = (txt) => Max.outlet("status", "set", txt);

function carregarConfig() {
  fs.mkdirSync(PASTA, { recursive: true });
  if (!fs.existsSync(CONFIG)) {
    const cfg = C.padrao();
    fs.writeFileSync(CONFIG, C.paraTexto(cfg));
    return cfg;
  }
  const texto = fs.readFileSync(CONFIG, "utf8");
  const [cfg, avisos] = C.deTexto(texto);
  if (!cfg) {
    // guarda o arquivo com problema e recomeça dos padrões
    const copia = CONFIG + ".invalido-" + Date.now();
    fs.writeFileSync(copia, texto);
    const novo = C.padrao();
    fs.writeFileSync(CONFIG, C.paraTexto(novo));
    status("A configuração estava com erro e foi restaurada. Cópia: " + copia);
    return novo;
  }
  for (const a of avisos) Max.post("Configuração: " + a);
  return cfg;
}

function mostrarLista() {
  Max.outlet("lista", "clear");
  musicas.forEach((m, i) => {
    const duv = m.stems.filter((s) => s.duvida).length;
    let linha = `${i + 1}. ${m.titulo} — ${m.stems.length} áudios`;
    if (m.incerto) linha += " (confira o título)";
    Max.outlet("lista", "append", linha);
    if (duv) Max.outlet("lista", "append", `     ${duv} não reconhecido(s) vão para "Outros"`);
    for (const a of m.avisos) Max.outlet("lista", "append", "     " + a);
  });
}

async function adicionar(caminhoMax) {
  const origem = A.caminhoDoMax(String(caminhoMax));
  const cfg = carregarConfig();
  const regras = R.compilar(cfg.regras);
  let pasta = origem;
  if (/\.zip$/i.test(origem)) {
    pasta = fs.mkdtempSync(path.join(TEMP, "zip-"));
    status("Extraindo " + path.basename(origem) + "…");
    await A.extrairZip(origem, pasta);
  } else if (!fs.statSync(origem).isDirectory()) {
    throw new Error("Escolha um zip ou uma pasta com os áudios.");
  }
  const audios = A.listarAudios(pasta);
  if (audios.length === 0) throw new Error(`"${path.basename(origem)}" não tem áudios que o Live abre.`);
  const t = T.extrair(path.basename(origem), cfg.artistas_conhecidos);
  const m = {
    origem, titulo: t.titulo || R.semExtensao(path.basename(origem)), incerto: t.incerto, stems: [], avisos: [],
  };
  for (const a of audios) {
    const comprimento = await A.duracao(a.caminho);
    if (!(comprimento > 0)) { m.avisos.push(`"${a.nome}" ilegível, fica de fora`); continue; }
    const r = R.identificar(a.nome, regras);
    m.stems.push(r.status === "ok"
      ? { arquivo: a.caminho, nomeArquivo: a.nome, nome: r.nome, grupo: r.grupo, comprimento }
      : { arquivo: a.caminho, nomeArquivo: a.nome, nome: R.nomeSugerido(a.nome), grupo: S.OUTROS.id, comprimento, duvida: true });
  }
  if (m.stems.length === 0) throw new Error(`Nenhum áudio de "${path.basename(origem)}" pôde ser lido.`);
  musicas.push(m);
}

// Uma tarefa por vez; erros viram mensagem na tela.
async function tarefa(fn) {
  if (ocupado || aguardandoLive) return status("Aguarde, ainda estou trabalhando…");
  ocupado = true;
  try { await fn(); } catch (e) { status(e.message); Max.post(e.stack || String(e)); }
  ocupado = false;
}

Max.addHandler("adicionar", (...partes) => tarefa(async () => {
  fs.mkdirSync(TEMP, { recursive: true });
  await adicionar(partes.join(" "));
  mostrarLista();
  status(`${musicas.length} música(s) na lista. Clique em "Incluir na sessão".`);
}));

// Sem tarefa(): também destrava se o Live nunca responder.
Max.addHandler("limpar", () => {
  if (ocupado) return status("Aguarde, ainda estou trabalhando…");
  musicas = [];
  pendente = null;
  aguardandoLive = false;
  fs.rmSync(TEMP, { recursive: true, force: true });
  mostrarLista();
  status("Lista vazia.");
});

Max.addHandler("abrirConfig", () => {
  carregarConfig();
  require("child_process").execFile(A.WIN ? "notepad.exe" : "/usr/bin/open", A.WIN ? [CONFIG] : ["-t", CONFIG]);
});

Max.addHandler("incluir", () => {
  if (ocupado || aguardandoLive) return status("Aguarde, ainda estou trabalhando…");
  if (musicas.length === 0) return status("Arraste um zip ou escolha uma pasta primeiro.");
  aguardandoLive = true;
  const cfg = carregarConfig();
  pendente = { cfg, grupos: S.gruposComOutros(cfg.grupos) };
  status("Lendo a sessão…");
  Max.outlet("lerSessao");
});

Max.addHandler("sessao", (json) => {
  if (!pendente) return;
  const { cfg, grupos } = pendente;
  pendente = null;
  aguardandoLive = false;
  tarefa(async () => {
    const snap = JSON.parse(json);
    if (!(snap.tempo > 0)) throw new Error("Não consegui ler a sessão. " + (snap.erro || ""));
    const resumo = S.resumir(snap, cfg.regras);
    // Sempre começa depois de todo áudio que já existe: nunca sobrepõe nada.
    const [plano, erro] = P.planejar({
      grupos, espaco: cfg.espaco_segundos, sessao: resumo.sessao, musicas, comecarAposAudio: true,
    });
    if (!plano) throw new Error(erro);
    const raiz = path.join(cfg.pasta_vs || PASTA, "VS");
    const arquivos = {};
    for (const [im, m] of plano.musicas.entries()) {
      status(`Copiando "${m.titulo}"…`);
      const destino = A.caminhoLivre(raiz, m.pasta);
      fs.mkdirSync(destino, { recursive: true });
      const nomes = A.nomesDestino(m.stems.map((s) => path.basename(s.arquivo)));
      for (const [is, s] of m.stems.entries()) {
        const alvo = path.join(destino, nomes[is]);
        await fs.promises.copyFile(s.arquivo, alvo, fs.constants.COPYFILE_EXCL);
        arquivos[`${im}|${is}`] = alvo;
      }
    }
    status("Colocando na sessão…");
    aguardandoLive = true; // até o "feito"
    Max.outlet("executar", JSON.stringify(S.execucao(plano, resumo, grupos, snap.tempo, arquivos)));
  });
});

Max.addHandler("feito", (json) => {
  aguardandoLive = false;
  const r = JSON.parse(json);
  const n = musicas.length;
  // limpa mesmo com problema, para um novo clique não incluir tudo de novo
  musicas = [];
  fs.rmSync(TEMP, { recursive: true, force: true });
  mostrarLista();
  if (r.erros && r.erros.length) {
    for (const e of r.erros) Max.post(e);
    status(`Incluído com ${r.erros.length} problema(s): ${r.erros[0]}`);
  } else {
    status(`Pronto! ${n} música(s) incluída(s).`);
  }
});

fs.rmSync(TEMP, { recursive: true, force: true });
status("Arraste o zip (ou escolha a pasta) de cada música.");
