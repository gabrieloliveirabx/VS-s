// app.js — o aplicativo do Mac (JavaScript for Automation). Telas e arquivos; as contas ficam em logic.js e core/.
// Montado por ferramentas/montar-app.js, que junta os módulos e fornece o require().

const R = require("./regras");
const T = require("./titulo");
const P = require("./planejador");
const C = require("./config");
const S = require("./sessao");
const L = require("./logic");

ObjC.import("AppKit");
const app = Application.currentApplication();
app.includeStandardAdditions = true;

const NOME = "Organizador de VS";
const LOGIC = "com.apple.logic10";
const fm = $.NSFileManager.defaultManager;
const PASTA = ObjC.unwrap($("~/Music/Organizador de VS").stringByExpandingTildeInPath);
const CONFIG = PASTA + "/config.json"; // o mesmo da versão Ableton

const COPIAR = new Set(["wav", "wave", "bwf", "aif", "aiff", "caf"]);
const CONVERTER = new Set(["aifc", "mp3", "m4a", "flac"]);
const extensao = (p) => (/\.([A-Za-z0-9]+)$/.exec(p) || ["", ""])[1].toLowerCase();

const aspas = (s) => "'" + s.replace(/'/g, "'\\''") + "'";
const shell = (...args) => app.doShellScript(args.map(aspas).join(" "));
const existe = (p) => fm.fileExistsAtPath(p);

function criarPasta(p) {
  if (!fm.createDirectoryAtPathWithIntermediateDirectoriesAttributesError(p, true, $(), null)) throw new Error("Não consegui criar a pasta " + p);
}
function gravar(p, texto, codificacao) {
  if (!$(texto).dataUsingEncoding(codificacao).writeToFileAtomically(p, true)) throw new Error("Não consegui gravar " + p);
}

function carregarConfig() {
  if (!existe(CONFIG)) {
    criarPasta(PASTA);
    gravar(CONFIG, C.paraTexto(C.padrao()), $.NSUTF8StringEncoding);
  }
  const texto = ObjC.unwrap($.NSString.stringWithContentsOfFileEncodingError(CONFIG, $.NSUTF8StringEncoding, null));
  const [cfg, erro] = C.deTexto(texto || "");
  if (!cfg) throw new Error(`A configuração está com erro: ${erro}\n\nCorrija ou apague o arquivo ${CONFIG}`);
  return cfg;
}

function lerAudio(caminho) {
  let saida;
  try { saida = shell("/usr/bin/afinfo", caminho); } catch (e) { return null; }
  const f = /Data format:\s*(\d+) ch,\s*(\d+) Hz/.exec(saida), d = /estimated duration:\s*([\d.]+)/.exec(saida);
  if (!f || !d || !(parseFloat(d[1]) > 0)) return null;
  return { canais: Number(f[1]), taxa: Number(f[2]), duracao: parseFloat(d[1]) };
}

// Áudios da pasta e das subpastas, pelo caminho.
function listarAudios(pasta) {
  return ObjC.deepUnwrap(fm.subpathsAtPath(pasta) || $([]))
    .filter((p) => !p.split("/").some((x) => x === "__MACOSX" || x.startsWith(".")))
    .filter((p) => COPIAR.has(extensao(p)) || CONVERTER.has(extensao(p)))
    .sort((a, b) => (a.toLowerCase() < b.toLowerCase() ? -1 : 1));
}

function lerMusica(pasta, cfg, regras) {
  // NFC: nomes vindos de zip costumam ter o acento separado da letra
  const nomePasta = R.nomeDoArquivo(pasta).normalize("NFC");
  const ehPasta = Ref();
  if (!fm.fileExistsAtPathIsDirectory(pasta, ehPasta) || !ehPasta[0]) {
    throw new Error(`"${nomePasta}" não é uma pasta. Se for um zip, extraia antes (dois cliques) e use a pasta.`);
  }
  const t = T.extrair(nomePasta, cfg.artistas_conhecidos);
  const m = { titulo: t.titulo || nomePasta, stems: [], outros: 0, ilegiveis: [] };
  for (const rel of listarAudios(pasta)) {
    const arquivo = pasta + "/" + rel, nome = R.nomeDoArquivo(rel).normalize("NFC");
    const info = lerAudio(arquivo);
    if (!info) { m.ilegiveis.push(nome); continue; }
    const r = R.identificar(nome, regras);
    const ok = r.status === "ok";
    if (!ok) m.outros++;
    // Segundos inteiros: as músicas começam sempre em cima de um quadro do .fcpxml.
    m.stems.push({ arquivo, info, nome: ok ? r.nome : R.nomeSugerido(nome) || nome, grupo: ok ? r.grupo : S.OUTROS.id, comprimento: Math.ceil(info.duracao) });
  }
  if (m.stems.length === 0) throw new Error(`"${nomePasta}" não tem áudios que eu consiga ler.`);
  return m;
}

// Uma linha por música: ordem, título e resumo.
function telaDaLista(musicas) {
  const LINHA = 30, LARG = 560, alt = musicas.length * LINHA;
  const dentro = $.NSView.alloc.initWithFrame($.NSMakeRect(0, 0, LARG, alt));
  const campos = musicas.map((m, i) => {
    const y = alt - (i + 1) * LINHA + 3;
    const campo = (x, larg, valor, rotulo) => {
      const c = $.NSTextField.alloc.initWithFrame($.NSMakeRect(x, y, larg, 24));
      c.stringValue = valor;
      c.setAccessibilityLabel(rotulo);
      dentro.addSubview(c);
      return c;
    };
    const ordem = campo(0, 36, String(i + 1), `Ordem da música ${i + 1}`);
    const titulo = campo(44, 310, m.titulo, `Título da música ${i + 1}`);
    const info = campo(362, LARG - 362, `${m.stems.length} áudios` + (m.outros ? `, ${m.outros} em Outros` : ""), "Resumo");
    info.editable = false; info.bezeled = false; info.drawsBackground = false;
    return { ordem, titulo };
  });
  const rolagem = $.NSScrollView.alloc.initWithFrame($.NSMakeRect(0, 0, LARG + 20, Math.min(alt, 420)));
  rolagem.hasVerticalScroller = true;
  rolagem.drawsBackground = false;
  rolagem.documentView = dentro;
  dentro.scrollPoint($.NSMakePoint(0, alt));
  return { visao: rolagem, campos };
}

// Devolve as músicas na ordem e com os títulos escolhidos, ou null se cancelar.
function confirmarLista(musicas) {
  const { visao, campos } = telaDaLista(musicas);
  const a = $.NSAlert.alloc.init;
  a.messageText = "Confira a ordem e os títulos";
  a.informativeText = "Mude os números para trocar a ordem das músicas no show.";
  a.accessoryView = visao;
  a.addButtonWithTitle("Montar show");
  a.addButtonWithTitle("Cancelar");
  $.NSApplication.sharedApplication.activateIgnoringOtherApps(true);
  for (;;) {
    if (Number(a.runModal) !== 1000) return null; // 1000 = primeiro botão
    const lista = musicas.map((m, i) => {
      const n = parseFloat(ObjC.unwrap(campos[i].ordem.stringValue).replace(",", "."));
      return { ...m, titulo: ObjC.unwrap(campos[i].titulo.stringValue).normalize("NFC"), ordem: isNaN(n) ? Infinity : n };
    });
    if (lista.every((m) => T.valido(m.titulo))) return lista.sort((x, y) => (x.ordem === y.ordem ? 0 : x.ordem - y.ordem));
    a.informativeText = "Há uma música sem título. Preencha para continuar.";
  }
}

function pastaDoShow(raiz) {
  const f = $.NSDateFormatter.alloc.init;
  f.dateFormat = "yyyy-MM-dd";
  const base = `${raiz}/Logic/Show ${ObjC.unwrap(f.stringFromDate($.NSDate.date))}`;
  let p = base;
  for (let n = 2; existe(p); n++) p = `${base} (${n})`;
  return p;
}

// Copia os áudios e grava os dois arquivos. Devolve os caminhos.
function montarShow(musicas, cfg) {
  const grupos = S.gruposComOutros(cfg.grupos);
  const [plano, erro] = P.planejar({ grupos, espaco: Math.ceil(cfg.espaco_segundos), sessao: {}, musicas });
  if (!plano) throw new Error(erro);
  const infos = {};
  for (const m of musicas) for (const s of m.stems) infos[s.arquivo] = s.info;
  const taxa = L.taxaDoShow(Object.values(infos).map((i) => i.taxa));
  const show = pastaDoShow(cfg.pasta_vs || PASTA);
  criarPasta(show);
  try {
    const arquivos = {};
    Progress.totalUnitCount = Object.keys(infos).length;
    Progress.completedUnitCount = 0;
    Progress.description = "Copiando os áudios…";
    plano.musicas.forEach((m, im) => {
      const destino = `${show}/Audios/${m.pasta}`;
      criarPasta(destino);
      m.stems.forEach((s, is) => {
        Progress.additionalDescription = `${m.rotulo}: ${s.nome}`;
        const copiar = COPIAR.has(extensao(s.arquivo)) && infos[s.arquivo].taxa === taxa;
        const alvo = `${destino}/${is + 1} - ${T.nomeDePasta(s.nome)}.${copiar ? extensao(s.arquivo) : "wav"}`;
        if (copiar) {
          if (!fm.copyItemAtPathToPathError(s.arquivo, alvo, null)) throw new Error(`Não consegui copiar "${s.arquivo}". Há espaço no disco?`);
        } else {
          // o show inteiro numa taxa só, em formato que o Logic importa
          shell("/usr/bin/afconvert", "-f", "WAVE", "-d", `LEI24@${taxa}`, "-r", "127", s.arquivo, alvo);
        }
        const info = lerAudio(alvo);
        if (!info) throw new Error(`O áudio copiado não pôde ser lido: ${alvo}`);
        arquivos[`${im}|${is}`] = {
          url: ObjC.unwrap($.NSURL.fileURLWithPath(alvo).absoluteString), quadros: Math.round(info.duracao * taxa), canais: info.canais,
        };
        Progress.completedUnitCount++;
      });
    });
    const mudo = show + "/Audios/Fim do show.wav";
    gravar(mudo, L.silencio(taxa), $.NSISOLatin1StringEncoding);
    arquivos.fim = { url: ObjC.unwrap($.NSURL.fileURLWithPath(mudo).absoluteString), quadros: taxa, canais: 1 };
    const mid = show + "/1 - Abrir no Logic.mid", xml = show + "/2 - Importar no Logic.fcpxml";
    gravar(mid, L.midi(plano), $.NSISOLatin1StringEncoding);
    gravar(xml, L.fcpxml(plano, grupos, arquivos, taxa), $.NSUTF8StringEncoding);
    return { show, mid, xml };
  } catch (e) {
    fm.removeItemAtPathError(show, null); // pasta criada agora, só com cópias
    throw e;
  }
}

function processar(pastas) {
  const cfg = carregarConfig();
  const regras = R.compilar(cfg.regras);
  Progress.totalUnitCount = pastas.length;
  Progress.description = "Lendo as pastas…";
  const lidas = pastas.map((p) => p.replace(/\/+$/, "")).sort((a, b) => a.localeCompare(b, "pt", { numeric: true }))
    .map((p, i) => { Progress.completedUnitCount = i; return lerMusica(p, cfg, regras); });
  const musicas = confirmarLista(lidas);
  if (!musicas) return;
  const r = montarShow(musicas, cfg);
  const fora = musicas.flatMap((m) => m.ilegiveis.map((n) => `• ${m.titulo}: ${n}`));
  app.activate(); // com outro programa na frente, o macOS seguraria o aviso
  const b = app.displayDialog(
    "Show pronto! Faltam dois passos no Logic:\n\n"
    + "1. Clique em \"Abrir no Logic\". O projeto abre só com os marcadores. Se o Logic pedir para criar uma track, clique em \"Create\" (Criar).\n\n"
    + "2. Nesse mesmo projeto, vá em File › Import › Final Cut Pro XML (Arquivo › Importar) e escolha \"2 - Importar no Logic.fcpxml\", na pasta que vai aparecer no Finder."
    + (fora.length ? `\n\nFicaram de fora, porque não consegui ler:\n${fora.slice(0, 10).join("\n")}${fora.length > 10 ? `\n… e mais ${fora.length - 10}` : ""}` : ""),
    { withTitle: NOME, buttons: ["Só mostrar a pasta", "Abrir no Logic"], defaultButton: "Abrir no Logic" }).buttonReturned;
  shell("/usr/bin/open", "-R", r.xml);
  if (b === "Abrir no Logic") shell("/usr/bin/open", "-b", LOGIC, r.mid);
}

function comAviso(fn) {
  try { fn(); } catch (e) {
    if (e.errorNumber === -128) return; // cancelou
    app.activate();
    app.displayAlert(NOME, { message: e.message, as: "critical" });
  }
}

// Pastas arrastadas para o ícone.
function openDocuments(docs) {
  comAviso(() => processar(docs.map(String)));
}

// Dois cliques no ícone.
function run() {
  comAviso(() => {
    app.activate();
    const b = app.displayDialog("Escolha as pastas de todas as músicas do show, de uma vez.\n\nVocê também pode arrastar as pastas para o ícone deste aplicativo.",
      { withTitle: NOME, buttons: ["Cancelar", "Configuração…", "Escolher pastas…"], defaultButton: "Escolher pastas…", cancelButton: "Cancelar" }).buttonReturned;
    if (b === "Configuração…") {
      if (!existe(CONFIG)) carregarConfig();
      shell("/usr/bin/open", "-t", CONFIG);
      return;
    }
    processar(app.chooseFolder({ withPrompt: "Selecione as pastas das músicas (Cmd+clique para várias)", multipleSelectionsAllowed: true }).map(String));
  });
}
