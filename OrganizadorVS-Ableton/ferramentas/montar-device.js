// Gera "Organizador de VS.amxd" (dispositivo Max Audio Effect).
// Rodar depois de mudar a tela: node ferramentas/montar-device.js
// O .amxd é o patcher JSON com um cabeçalho binário do Max for Live.

const fs = require("fs");
const path = require("path");

const boxes = [];
const lines = [];
let n = 0;

// p: [x, y, w, h] no modo de edição; tela: [x, y, w, h] no dispositivo (presentation)
function caixa(maxclass, texto, p, extra = {}, tela) {
  const id = `obj-${++n}`;
  const box = { id, maxclass, patching_rect: p, ...extra };
  if (texto != null) box.text = texto;
  if (tela) { box.presentation = 1; box.presentation_rect = tela; }
  boxes.push({ box });
  return id;
}
const ligar = (de, saida, para, entrada = 0) =>
  lines.push({ patchline: { source: [de, saida], destination: [para, entrada] } });
const obj = (texto, p, ins, outs) =>
  caixa("newobj", texto, p, { numinlets: ins, numoutlets: outs, outlettype: Array(outs).fill("") });

// áudio passa direto: o dispositivo não altera o som da track
const entrada = obj("plugin~", [20, 20, 60, 22], 2, 2);
const saida = obj("plugout~", [20, 60, 60, 22], 2, 0);
ligar(entrada, 0, saida, 0);
ligar(entrada, 1, saida, 1);

const node = obj("node.script organizador.js @autostart 1 @watch 0", [300, 400, 300, 22], 1, 2);
const live = obj("js organizador_live.js", [450, 520, 150, 22], 1, 1);
const adiar = obj("deferlow", [450, 480, 60, 22], 1, 1);
const rota = obj("route lista status", [300, 440, 130, 22], 1, 3);
const adicionar = obj("prepend adicionar", [100, 340, 110, 22], 1, 1);
ligar(adicionar, 0, node);
ligar(node, 0, rota);
ligar(rota, 2, adiar);
ligar(adiar, 0, live);
ligar(live, 0, node);

const drop = caixa("live.drop", null, [100, 100, 150, 100],
  { numinlets: 1, numoutlets: 2, outlettype: ["", ""], parameter_enable: 0 }, [6, 6, 150, 112]);
ligar(drop, 0, adicionar);

// botão: live.text no modo botão -> [route bang 1] -> mensagem
let y = 6;
function botao(rotulo, p) {
  const b = caixa("live.text", rotulo, p,
    { numinlets: 1, numoutlets: 2, outlettype: ["", ""], mode: 0, parameter_enable: 0, texton: rotulo },
    [162, y, 130, 22]);
  y += 28;
  const r = obj("route bang 1", [p[0], p[1] + 30, 80, 22], 1, 3);
  ligar(b, 0, r);
  return { r, ligarA: (alvo) => { ligar(r, 0, alvo); ligar(r, 1, alvo); } };
}
const msg = (texto, p) => caixa("message", texto, p, { numinlets: 2, numoutlets: 1, outlettype: [""] });

const zip = botao("Escolher zip…", [300, 100, 110, 22]);
const dlgZip = obj("opendialog", [300, 170, 80, 22], 1, 2);
zip.ligarA(dlgZip);
ligar(dlgZip, 0, adicionar);

const pasta = botao("Escolher pasta…", [430, 100, 110, 22]);
const dlgPasta = obj("opendialog fold", [430, 170, 100, 22], 1, 2);
pasta.ligarA(dlgPasta);
ligar(dlgPasta, 0, adicionar);

for (const [rotulo, mensagem, x] of [["Limpar lista", "limpar", 560], ["Configuração…", "abrirConfig", 680]]) {
  const b = botao(rotulo, [x, 100, 110, 22]);
  const m = msg(mensagem, [x, 170, 90, 22]);
  b.ligarA(m);
  ligar(m, 0, node);
}
y += 6;
const incluir = botao("Incluir na sessão", [800, 100, 120, 22]);
boxes[boxes.length - 2].box.presentation_rect = [162, y - 28, 130, 34];
const mIncluir = msg("incluir", [800, 170, 60, 22]);
incluir.ligarA(mIncluir);
ligar(mIncluir, 0, node);

const lista = caixa("chooser", null, [300, 600, 260, 120],
  { numinlets: 1, numoutlets: 6, outlettype: ["", "", "", "", "", ""] }, [298, 6, 330, 136]);
ligar(rota, 0, lista);
const status = caixa("comment", "Carregando…", [600, 600, 300, 22], { numinlets: 1, numoutlets: 0 }, [6, 146, 622, 20]);
ligar(rota, 1, status);

const patcher = {
  patcher: {
    fileversion: 1,
    appversion: { major: 8, minor: 6, revision: 0, architecture: "x64", modernui: 1 },
    classnamespace: "box",
    rect: [100, 100, 1000, 760],
    openinpresentation: 1,
    devicewidth: 634,
    default_fontsize: 10,
    gridsize: [15, 15],
    boxes,
    lines,
    dependency_cache: [],
    latency: 0,
    is_mpe: 0,
    autosave: 0,
  },
};

// Cabeçalho: "ampf" + tipo "aaaa" (audio effect) + bloco "meta" + bloco "ptch" com o JSON.
const json = Buffer.from(JSON.stringify(patcher, null, 1) + "\n\0", "utf8");
const u32 = (v) => { const b = Buffer.alloc(4); b.writeUInt32LE(v); return b; };
const amxd = Buffer.concat([
  Buffer.from("ampf"), u32(4), Buffer.from("aaaa"),
  Buffer.from("meta"), u32(4), u32(0),
  Buffer.from("ptch"), u32(json.length), json,
]);
const destino = path.join(__dirname, "..", "Organizador de VS.amxd");
fs.writeFileSync(destino, amxd);
console.log("gerado:", destino, amxd.length, "bytes");
