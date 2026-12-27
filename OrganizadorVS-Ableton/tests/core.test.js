// Mesmos casos dos testes Lua da versão Reaper (test_regras, test_titulo,
// test_planejador, test_config), para as duas versões se comportarem igual.
// Rodar: node --test tests/
const test = require("node:test");
const assert = require("node:assert/strict");
const R = require("../core/regras");
const T = require("../core/titulo");
const P = require("../core/planejador");
const C = require("../core/config");

const cfg = C.padrao();
const comp = R.compilar(cfg.regras);
const id = (nome) => R.identificar(nome, comp);
const perto = (a, b) => assert.ok(Math.abs(a - b) < 1e-6, `esperado ~${b}, obtido ${a}`);

test("normalização", () => {
  assert.equal(R.normalizar("Órgão_Principal-01.WAV"), "orgao principal 01");
  assert.equal(R.normalizar("CLICK 156 BPM.wav"), "click");
  assert.equal(R.normalizar("Click_156bpm.wav"), "click");
  assert.equal(R.normalizar("BPM 78 - Guia.wav"), "guia");
  assert.equal(R.normalizar("EG1.wav"), "eg 1");
  assert.equal(R.normalizar("Hi-Hat.aif"), "hi hat");
});

test("17 stems do teste de aceitação sem dúvida", () => {
  const esperado = {
    "BASS SYNTH.wav": ["Baixo Synth", "baixo"], "BASS.wav": ["Baixo", "baixo"],
    "CLICK 156 BPM.wav": ["Click", "click_guia"], "DRUMS.wav": ["Bateria", "bateria"],
    "EG 1.wav": ["Guitarra 1", "guitarras"], "EG 2.wav": ["Guitarra 2", "guitarras"],
    "GUIDE.wav": ["Guia", "click_guia"], "KEY STRANGER.wav": ["Key Stranger", "teclados"],
    "LEAD ATAQUE.wav": ["Lead Ataque", "leads"], "LEAD RIFF.wav": ["Lead Riff", "leads"],
    "ORGAN.wav": ["Órgão", "teclados"], "PAD INTRO.wav": ["Pad Intro", "pads"],
    "PIANO PAD.wav": ["Piano Pad", "pads"], "PIANO.wav": ["Piano", "teclados"],
    "SEQUENCE FX.wav": ["Sequence FX", "efeitos"], "TRAP.wav": ["Trap", "bateria"],
    "TROMPETES.wav": ["Trompetes", "metais"],
  };
  const grupos = new Set();
  for (const [arq, [nome, grupo]] of Object.entries(esperado)) {
    const r = id(arq);
    assert.equal(r.status, "ok", arq);
    assert.equal(r.nome, nome, arq);
    assert.equal(r.grupo, grupo, arq);
    grupos.add(r.grupo);
  }
  assert.equal(grupos.size, 9);
});

test("termo mais longo vence e palavras inteiras", () => {
  assert.equal(id("Bass Synth").nome, "Baixo Synth");
  assert.equal(id("piano pad").nome, "Piano Pad");
  assert.equal(id("Lead").nome, "Lead");
  assert.equal(id("bassoon").status, "duvida");
  assert.equal(id("eggs").status, "duvida");
});

test("preserva número e L/R", () => {
  assert.equal(id("EG 1").nome, "Guitarra 1");
  assert.equal(id("GTR L").nome, "Guitarra L");
  assert.equal(id("gtr_r").nome, "Guitarra R");
  assert.equal(id("Guitar Left 2").nome, "Guitarra L 2");
  assert.equal(id("EG 01").nome, "Guitarra 1");
  assert.equal(id("01 Click").nome, "Click");
  assert.equal(id("03 - Kick 78bpm").nome, "Bumbo");
});

test("sinônimos PT/EN", () => {
  assert.equal(id("SNARE").nome, "Caixa");
  assert.equal(id("Metrônomo").nome, "Click");
  assert.equal(id("Violão").nome, "Violão");
  assert.equal(id("Acoustic Guitar").nome, "Violão");
  assert.equal(id("Keys").grupo, "teclados");
  assert.equal(id("Overhead L").nome, "Overhead L");
});

test("dúvidas: sem grupo, empate e grupo inexistente", () => {
  assert.equal(id("Vocal").status, "duvida");
  assert.equal(id("BV 1").status, "duvida");
  const r = id("Piano Bass");
  assert.equal(r.motivo, "empate");
  assert.equal(r.candidatos.length, 2);
  const c = R.compilar([{ termo: "vox", nome: "Voz", grupo: "vozes" }]);
  assert.equal(R.identificar("vox", c, { bateria: true }).status, "duvida");
  assert.equal(R.identificar("vox", c, { vozes: true }).status, "ok");
});

test("termo e nome sugeridos", () => {
  assert.equal(R.termoSugerido("VIOLINO 2 - 78 BPM.wav"), "violino");
  assert.equal(R.termoSugerido("01 Voz Guia L.wav"), "voz guia");
  assert.equal(R.nomeSugerido("VIOLINO 2 - 78 BPM.wav"), "Violino 2");
  assert.equal(R.nomeSugerido("ÓRGÃO_l.wav"), "Órgão L");
});

test("nomes repetidos recebem numeração", () => {
  const l = R.nomesUnicos([
    { nome: "Guitarra", grupo: "g" }, { nome: "Guitarra", grupo: "g" },
    { nome: "Guitarra 2", grupo: "g" }, { nome: "Guitarra", grupo: "g" },
    { nome: "Guitarra", grupo: "outro" },
  ]);
  assert.deepEqual(l.map((x) => x.nome), ["Guitarra", "Guitarra 3", "Guitarra 2", "Guitarra 4", "Guitarra"]);
});

test("salvar regra cria ou atualiza; acentos", () => {
  const lista = [{ termo: "vox", nome: "Voz", grupo: "a" }];
  assert.deepEqual(R.salvarRegra(lista, "VOX", "Vocal", "b"), [true, "atualizada"]);
  assert.deepEqual(R.salvarRegra(lista, "Violino", "Violino", "b"), [true, "criada"]);
  assert.equal(lista[1].termo, "violino");
  assert.equal(R.minusculas("ÓRGÃO ÇÉU"), "órgão çéu");
  assert.equal(R.maiusculas("órgão"), "ÓRGÃO");
  assert.equal(R.semAcento("Violão Órgão"), "Violao Orgao");
});

test("títulos", () => {
  const art = ["FHOP"];
  const r = T.extrair("INDESCULPAVEL FHOP - 78 Bpm - Bm - FABIO LAPA.zip", art);
  assert.equal(r.titulo, "Indesculpavel");
  assert.equal(r.incerto, false);
  assert.equal(T.extrair("/Users/x/Downloads/DEUS_DE_PROMESSAS_-_72_BPM_-_G.zip", art).titulo, "Deus de Promessas");
  assert.equal(T.extrair("ORACAO - 70bpm.zip", art).titulo, "Oracao");
  assert.equal(T.extrair("Aleluia McGregor - C#m.zip", art).titulo, "Aleluia McGregor");
  assert.equal(T.extrair("ÓRGÃOS.zip", art).titulo, "Órgãos");
  assert.equal(T.extrair("Grande e Forte (78 BPM) (Bm)", art).titulo, "Grande e Forte");
  assert.equal(T.extrair("Bm - 120bpm - Santo", art).titulo, "Santo");
  assert.equal(T.extrair("Tom: F#m - Santo Espirito", art).titulo, "Santo Espirito");
  assert.equal(T.extrair("Bondade de Deus Isaias Saad - 70 bpm", ["Isaías Saad"]).titulo, "Bondade de Deus");
  assert.equal(T.extrair("VS - Indesculpavel - Multitracks.zip", art).titulo, "Indesculpavel");
  const v = T.extrair("FHOP - 78 BPM - Bm.zip", art);
  assert.equal(v.incerto, true);
  assert.equal(v.titulo, "");
  assert.equal(T.extrair("120 - 78bpm", art).incerto, true);
  assert.equal(T.extrair("Nova Pasta", art).incerto, true);
  assert.equal(T.extrair("1 - Canção & Fé", art).titulo, "Canção & Fé");
  assert.equal(T.extrair("02 - 78 BPM - Coração", art).titulo, "Coração");
  assert.equal(T.extrair("7", art).titulo, "7");
});

test("rótulo e pasta", () => {
  assert.equal(T.rotulo(3, "Indesculpavel"), "3 - Indesculpavel");
  assert.equal(T.numeroDoRotulo("12 - Algo"), 12);
  assert.equal(T.numeroDoRotulo("Refrão"), null);
  assert.equal(T.nomeDePasta('1 - A/B: "C"?.'), "1 - A B C");
  assert.equal(T.nomeDePasta("CON"), "CON_");
});

const NOMES = ["BASS SYNTH", "BASS", "CLICK 156 BPM", "DRUMS", "EG 1", "EG 2", "GUIDE", "KEY STRANGER",
  "LEAD ATAQUE", "LEAD RIFF", "ORGAN", "PAD INTRO", "PIANO PAD", "PIANO", "SEQUENCE FX", "TRAP", "TROMPETES"];
const musica = (titulo) => ({
  titulo,
  stems: NOMES.map((n) => { const r = id(n + ".wav"); return { arquivo: n + ".wav", nome: r.nome, grupo: r.grupo, comprimento: 344.615 }; }),
});
const planejar = (p) => { const [plano, erro] = P.planejar(p); assert.ok(plano, erro); return plano; };

test("planejador: sessão vazia e segunda música", () => {
  let p = planejar({ grupos: cfg.grupos, espaco: 10, sessao: { tracks: [], ultimoNumero: 0 }, musicas: [musica("Indesculpavel")] });
  assert.equal(p.novasTracks.length, 17);
  assert.equal(p.gruposUsados.length, 9);
  assert.equal(p.musicas[0].inicio, 0);
  assert.equal(p.musicas[0].rotulo, "1 - Indesculpavel");
  perto(p.musicas[0].fim, 344.615);
  assert.equal(p.novasTracks[0].grupo, "click_guia");
  assert.equal(p.novasTracks[16].grupo, "efeitos");
  const existentes = musica("x").stems.map((s) => ({ nome: s.nome, grupo: s.grupo }));
  p = planejar({ grupos: cfg.grupos, espaco: 10, sessao: { tracks: existentes, fimVS: 344.615, ultimoNumero: 1 }, musicas: [musica("Indesculpavel")] });
  assert.equal(p.novasTracks.length, 0);
  perto(p.musicas[0].inicio, 354.615);
  assert.equal(p.musicas[0].rotulo, "2 - Indesculpavel");
});

test("planejador: várias músicas, áudio sem etiqueta e duplicados", () => {
  let p = planejar({ grupos: cfg.grupos, espaco: 10, sessao: { tracks: [], ultimoNumero: 4 }, musicas: [musica("A"), musica("B")] });
  assert.equal(p.musicas[1].numero, 6);
  for (const s of p.musicas[1].stems) perto(s.posicao, 354.615);
  const base = { grupos: cfg.grupos, espaco: 10, musicas: [musica("A")], sessao: { tracks: [], fimSemEtiqueta: 50 } };
  assert.equal(P.planejar(base)[0], null);
  perto(planejar({ ...base, comecarAposAudio: true }).musicas[0].inicio, 60);
  perto(planejar({ ...base, comecarAposAudio: false }).musicas[0].inicio, 0);
  assert.equal(P.precisaPerguntarAudio({ fimVS: 100, fimSemEtiqueta: 50 }), false);
  assert.equal(P.precisaPerguntarAudio({}), false);
  const m = { titulo: "X", stems: [
    { arquivo: "a/EG.wav", nome: "Guitarra", grupo: "guitarras", comprimento: 10 },
    { arquivo: "b/EG.wav", nome: "Guitarra", grupo: "guitarras", comprimento: 12 },
  ] };
  p = planejar({ grupos: cfg.grupos, espaco: 10, sessao: { tracks: [] }, musicas: [m] });
  assert.deepEqual(p.musicas[0].stems.map((s) => s.nome), ["Guitarra", "Guitarra 2"]);
  perto(p.musicas[0].fim, 12);
});

test("planejador valida e posiciona", () => {
  const ruim = { titulo: "X", stems: [{ arquivo: "a", nome: "A", grupo: "nao_existe", comprimento: 1 }] };
  assert.equal(P.planejar({ grupos: cfg.grupos, espaco: 10, sessao: {}, musicas: [ruim] })[0], null);
  assert.equal(P.planejar({ grupos: cfg.grupos, espaco: 10, sessao: {}, musicas: [{ titulo: "  ", stems: musica("a").stems }] })[0], null);
  const ordem = P.ordemDosGrupos(cfg.grupos);
  const pastas = [{ grupo: "bateria", inicio: 2, fim: 5 }, { grupo: "teclados", inicio: 10, fim: 14 }];
  assert.equal(P.posicaoNovaPasta("click_guia", pastas, ordem, 20), 2);
  assert.equal(P.posicaoNovaPasta("baixo", pastas, ordem, 20), 10);
  assert.equal(P.posicaoNovaPasta("efeitos", pastas, ordem, 20), 15);
  assert.equal(P.posicaoNovaPasta("efeitos", [], ordem, 20), 20);
});

test("configuração", () => {
  assert.equal(cfg.grupos.length, 9);
  assert.equal(cfg.grupos[8].cor, "#828282");
  assert.equal(cfg.regras[15].termo, "sequence fx");
  assert.deepEqual(C.deTexto(C.paraTexto(cfg))[0], cfg);
  const [v, avisos] = C.validar({
    espaco_segundos: -5,
    grupos: [{ id: "a", nome: "A", cor: "vermelho" }],
    regras: [{ termo: "x", nome: "X", grupo: "a" }, { termo: "y", nome: "Y", grupo: "b" }, 42],
  });
  assert.equal(v.espaco_segundos, 10);
  assert.equal(v.grupos[0].cor, "#828282");
  assert.equal(v.regras.length, 1);
  assert.equal(avisos.length, 4);
  assert.equal(C.validar({ grupos: [] })[0], null);
  assert.equal(C.validar({ grupos: [{ id: "a" }, { id: "a" }] })[0], null);
  assert.equal(C.deTexto("{ruim")[0], null);
});
