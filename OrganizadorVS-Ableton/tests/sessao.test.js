const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const os = require("os");
const path = require("path");
const S = require("../sessao");
const A = require("../arquivos");
const R = require("../core/regras");
const P = require("../core/planejador");
const C = require("../core/config");

const cfg = C.padrao();
const grupos = S.gruposComOutros(cfg.grupos);

test("grupo da track pelo nome", () => {
  assert.equal(S.grupoDaTrack("Guitarra 1 L", cfg.regras), "guitarras");
  assert.equal(S.grupoDaTrack("órgão", cfg.regras), "teclados");
  assert.equal(S.grupoDaTrack("Vocal", cfg.regras), "outros");
});

test("segunda inclusão: reaproveita tracks, cria a nova no grupo certo, posições em beats", () => {
  // tempo 120: 1 beat = 0,5 s
  const snap = {
    tempo: 120,
    tracks: [
      { nome: "Click", audio: true, clips: [{ nome: "1 - A", inicio: 0, fim: 200 }] },
      { nome: "Bateria", audio: true, clips: [{ nome: "1 - A", inicio: 0, fim: 180 }] },
      { nome: "Piano", audio: true, clips: [{ nome: "minha gravação", inicio: 0, fim: 100 }] }, // do usuário
      { nome: "Teclado", audio: false, clips: [] },
    ],
    cues: [{ nome: "1 - A", tempo: 0 }],
  };
  const resumo = S.resumir(snap, cfg.regras);
  assert.equal(resumo.sessao.tracks.length, 2);
  assert.equal(resumo.sessao.fimVS, 100);
  assert.equal(resumo.sessao.fimSemEtiqueta, 50);
  assert.equal(resumo.sessao.ultimoNumero, 1);
  const m = { titulo: "B", stems: [
    { arquivo: "click.wav", nome: "Click", grupo: "click_guia", comprimento: 30 },
    { arquivo: "bass.wav", nome: "Baixo", grupo: "baixo", comprimento: 40 },
    { arquivo: "voz.wav", nome: "Vocal", grupo: "outros", comprimento: 40 },
  ] };
  const [plano] = P.planejar({ grupos, espaco: 10, sessao: resumo.sessao, musicas: [m], comecarAposAudio: true });
  const ex = S.execucao(plano, resumo, grupos, 120, { "0|0": "/vs/click.wav", "0|1": "/vs/bass.wav", "0|2": "/vs/voz.wav" });
  // Baixo entra logo depois da Bateria (índice 2); Vocal (Outros) depois do último VS
  assert.deepEqual(ex.novasTracks.map((t) => [t.nome, t.indice]), [["Baixo", 2], ["Vocal", 3]]);
  assert.equal(ex.novasTracks[0].cor, 0x9B51E0);
  // tracks finais: Click, Bateria, Baixo, Vocal, Piano, Teclado
  assert.deepEqual(ex.clips.map((c) => c.track), [0, 2, 3]);
  assert.equal(ex.clips[0].posicao, 220); // (100 s + 10 s) * 2
  assert.equal(ex.clips[1].arquivo, "/vs/bass.wav");
  assert.deepEqual(ex.cues, [{ tempo: 220, nome: "2 - B" }]);
});

test("arquivos: áudio, destino e caminho do Max", () => {
  assert.equal(A.ehAudio("Bass.AIFF"), true);
  assert.equal(A.ehAudio("._BASS.wav"), false);
  assert.equal(A.ehAudio("capa.jpg"), false);
  assert.deepEqual(A.nomesDestino(["BASS.wav", "bass.wav", "EG.wav"]), ["BASS.wav", "bass (2).wav", "EG.wav"]);
  if (!A.WIN) {
    assert.equal(A.caminhoDoMax("Macintosh HD:/tmp"), "/tmp");
    assert.equal(A.caminhoDoMax("/tmp/x"), "/tmp/x");
    assert.equal(A.dentroDe("/tmp/x/y", "/tmp/x"), true);
    assert.equal(A.dentroDe("/tmp/xy", "/tmp/x"), false);
  }
});

test("duração de WAV e AIFF pelo cabeçalho", () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "orgvs-"));
  // WAV 44,1 kHz, 16 bits, estéreo, 2 s, com um chunk extra antes do data
  const dados = 44100 * 4 * 2;
  const wav = Buffer.alloc(12 + 24 + 14 + 8 + dados);
  wav.write("RIFF", 0); wav.writeUInt32LE(wav.length - 8, 4); wav.write("WAVE", 8);
  wav.write("fmt ", 12); wav.writeUInt32LE(16, 16); wav.writeUInt16LE(1, 20); wav.writeUInt16LE(2, 22);
  wav.writeUInt32LE(44100, 24); wav.writeUInt32LE(44100 * 4, 28); wav.writeUInt16LE(4, 32); wav.writeUInt16LE(16, 34);
  wav.write("LIST", 36); wav.writeUInt32LE(5, 40); // tamanho ímpar: tem byte de enchimento
  wav.write("data", 50); wav.writeUInt32LE(dados, 54);
  fs.writeFileSync(path.join(dir, "a.wav"), wav);
  assert.ok(Math.abs(A.duracaoDoCabecalho(path.join(dir, "a.wav")) - 2) < 1e-9);
  // AIFF 48 kHz, 96000 quadros = 2 s
  const aif = Buffer.alloc(12 + 26);
  aif.write("FORM", 0); aif.writeUInt32BE(30, 4); aif.write("AIFF", 8);
  aif.write("COMM", 12); aif.writeUInt32BE(18, 16); aif.writeUInt16BE(2, 20); aif.writeUInt32BE(96000, 22);
  aif.writeUInt16BE(16, 26);
  Buffer.from([0x40, 0x0e, 0xbb, 0x80, 0, 0, 0, 0, 0, 0]).copy(aif, 28); // 48000 em 80 bits
  fs.writeFileSync(path.join(dir, "a.aif"), aif);
  assert.ok(Math.abs(A.duracaoDoCabecalho(path.join(dir, "a.aif")) - 2) < 1e-9);
  fs.rmSync(dir, { recursive: true });
});

test("acento separado da letra (comum em zip) é reconhecido", () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "orgvs-"));
  fs.writeFileSync(path.join(dir, "Violão.wav".normalize("NFD")), "");
  const [a] = A.listarAudios(dir);
  assert.equal(a.nome, "Violão.wav".normalize("NFC"));
  assert.ok(fs.existsSync(a.caminho));
  const regras = R.compilar(require("../core/config").padrao().regras);
  assert.equal(R.identificar(a.nome, regras).status, "ok");
  fs.rmSync(dir, { recursive: true });
});

test("nome sugerido para áudio em dúvida", () => {
  assert.equal(R.nomeSugerido("VOCAL_L 78 BPM.wav"), "Vocal L");
});
