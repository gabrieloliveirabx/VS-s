const test = require("node:test");
const assert = require("node:assert");
const Module = require("module");
const path = require("path");

// logic.js pede os módulos do core pelo nome, como no aplicativo montado.
const CORE = path.join(__dirname, "../../OrganizadorVS-Ableton/core");
const original = Module._resolveFilename;
Module._resolveFilename = function (nome, pai, ...resto) {
  return pai && pai.filename.endsWith("OrganizadorVS-Logic/logic.js") ? path.join(CORE, nome + ".js") : original.call(this, nome, pai, ...resto);
};
const L = require("../logic");
const P = require(path.join(CORE, "planejador"));

const grupos = [{ id: "c", nome: "Click e guia" }, { id: "x", nome: "Não usado" }, { id: "b", nome: "Bateria" }];
const stem = (nome, grupo, comprimento) => ({ arquivo: nome + ".wav", nome, grupo, comprimento });
const [plano] = P.planejar({
  grupos, espaco: 10, sessao: {}, musicas: [
    { titulo: "Canção & Um", stems: [stem("Bumbo 1.5", "b", 8), stem("Click", "c", 8)] },
    { titulo: "Dois", stems: [stem("click", "c", 6)] },
  ],
});

test("papéis: grupos numerados na ordem, sem ponto no nome", () => {
  assert.deepEqual(Object.values(L.papeis(plano, grupos)), ["1 Click e guia.Click", "2 Bateria.Bumbo 1 5"]);
});

test("com 10 grupos ou mais, o número ganha zero na frente", () => {
  const gs = Array.from({ length: 10 }, (_, i) => ({ id: "g" + i, nome: "G" }));
  const [p] = P.planejar({ grupos: gs, espaco: 0, sessao: {}, musicas: [{ titulo: "A", stems: gs.map((g) => stem("T", g.id, 1)) }] });
  const v = Object.values(L.papeis(p, gs));
  assert.equal(v[0], "01 G.T");
  assert.equal(v[9], "10 G.T");
});

test("fcpxml: posição, mesma track nas duas músicas, texto escapado", () => {
  const a = { url: "file:///a%20b.wav", quadros: 100, canais: 2 };
  const x = L.fcpxml(plano, grupos, { "0|0": a, "0|1": a, "1|0": a, fim: a }, 48000);
  const clips = x.match(/<asset-clip .*\/>/g);
  assert.equal(clips.length, 4);
  // silêncio na última track, depois da última música: segura o fim do projeto
  assert.match(clips[3], /name="Fim do show".*lane="-2" offset="24s".*audioRole="2 Bateria.Bumbo 1 5"/);
  assert.match(x, /<gap .*duration="25s"/);
  assert.match(clips[0], /name="1 - Canção &amp; Um".*offset="0s".*duration="100\/48000s"/);
  assert.match(clips[2], /lane="-1" offset="18s".*audioRole="1 Click e guia.Click"/);
  assert.match(x, /audioRate="48k"/);
});

test("midi: marcadores em UTF-8, no tempo certo", () => {
  const b = Buffer.from(L.midi(plano), "latin1");
  assert.equal(b.readUInt32BE(18), b.length - 22);
  const nome = Buffer.from("1 - Canção & Um", "utf8");
  assert.ok(b.includes(Buffer.concat([Buffer.from([0, 0xff, 6, nome.length]), nome])));
  // 18 s x 960 = 17280 = 0x81 0x87 0x00
  assert.ok(b.includes(Buffer.concat([Buffer.from([0x81, 0x87, 0, 0xff, 6, 8]), Buffer.from("2 - Dois")])));
});

test("silêncio: WAV de 1 segundo", () => {
  const b = Buffer.from(L.silencio(44100), "latin1");
  assert.equal(b.length, 44 + 88200);
  assert.equal(b.readUInt32LE(4), b.length - 8);
  assert.equal(b.readUInt32LE(24), 44100);
  assert.equal(b.readUInt32LE(40), 88200);
});

test("taxa do show: a mais comum que o formato aceita", () => {
  assert.equal(L.taxaDoShow([48000, 44100, 44100]), 44100);
  assert.equal(L.taxaDoShow([22050, 22050, 48000]), 48000);
  assert.equal(L.taxaDoShow([22050]), 44100);
});
