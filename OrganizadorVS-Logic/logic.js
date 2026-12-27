// logic.js — transforma o plano do planejador nos arquivos que o Logic lê (puro, testado).
// O Logic só importa: tracks e áudios vêm do .fcpxml, marcadores do .mid.
// Cada audioRole "Grupo.Track" vira a track dentro da pasta do grupo, em ordem alfabética.

const R = require("./regras");
const P = require("./planejador");

const TAXAS = { 32000: "32k", 44100: "44.1k", 48000: "48k", 88200: "88.2k", 96000: "96k", 176400: "176.4k", 192000: "192k" };

const attr = (s) => '"' + String(s).replace(/[\x00-\x1f]/g, " ").replace(/&/g, "&amp;").replace(/</g, "&lt;")
  .replace(/>/g, "&gt;").replace(/"/g, "&quot;") + '"';

// O ponto separa grupo e track no audioRole.
const semPonto = (s) => R.aparar(s.replace(/\./g, " ").replace(/\s+/g, " "));

// Taxa mais comum entre os áudios; só as que o formato aceita.
function taxaDoShow(taxas) {
  const n = {};
  for (const t of taxas) if (TAXAS[t]) n[t] = (n[t] || 0) + 1;
  const ordem = Object.keys(n).sort((a, b) => n[b] - n[a] || b - a);
  return ordem.length ? Number(ordem[0]) : 44100;
}

// Papel de cada track: { chave: "2 Bateria.Bumbo" }. O número mantém a ordem dos grupos.
function papeis(plano, grupos) {
  const nomes = Object.fromEntries(grupos.map((g) => [g.id, g.nome]));
  const casas = String(plano.gruposUsados.length).length;
  const res = {};
  for (const t of plano.novasTracks) {
    const num = String(plano.gruposUsados.indexOf(t.grupo) + 1).padStart(casas, "0");
    res[P.chave(t.nome, t.grupo)] = `${num} ${semPonto(nomes[t.grupo])}.${semPonto(t.nome)}`;
  }
  return res;
}

// WAV mudo de 1 segundo, 16 bits mono, como string de bytes.
function silencio(taxa) {
  const le = (n, bytes) => Array.from({ length: bytes }, (_, i) => String.fromCharCode((n >>> (8 * i)) & 255)).join("");
  const dados = taxa * 2;
  return "RIFF" + le(36 + dados, 4) + "WAVEfmt " + le(16, 4) + le(1, 2) + le(1, 2) + le(taxa, 4) + le(dados, 4)
    + le(2, 2) + le(16, 2) + "data" + le(dados, 4) + "\x00".repeat(dados);
}

// arquivos["im|is"] = { url, quadros, canais }, todos na mesma taxa. Os inícios são segundos inteiros.
// arquivos.fim = o silêncio: o Logic põe o fim do projeto no término da última track (em ordem alfabética),
// e a reprodução pararia ali se essa track não tocasse até o fim do show.
function fcpxml(plano, grupos, arquivos, taxa) {
  const papel = papeis(plano, grupos);
  const lanes = Object.keys(papel).sort((a, b) => papel[a].localeCompare(papel[b], "pt"));
  const fim = plano.musicas[plano.musicas.length - 1].fim;
  const assets = [], clips = [];
  const incluir = (a, nome, regiao, chave, posicao) => {
    const id = `a${assets.length + 1}`, dur = `${a.quadros}/${taxa}s`;
    assets.push(`<asset id="${id}" name=${attr(nome)} src=${attr(a.url)} start="0s" duration="${dur}" hasAudio="1" audioSources="1" audioChannels="${a.canais}" audioRate="${taxa}"/>`);
    clips.push(`<asset-clip name=${attr(regiao)} ref="${id}" lane="-${lanes.indexOf(chave) + 1}" offset="${posicao}s" start="0s" duration="${dur}" audioRole=${attr(papel[chave])}/>`);
  };
  plano.musicas.forEach((m, im) => m.stems.forEach((s, is) => incluir(arquivos[`${im}|${is}`], s.nome, m.rotulo, s.chave, s.posicao)));
  incluir(arquivos.fim, "Fim do show", "Fim do show", lanes[lanes.length - 1], fim);
  return `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE fcpxml>
<fcpxml version="1.8">
<resources>
<format id="r1" name="FFVideoFormat1080p25" frameDuration="100/2500s" width="1920" height="1080"/>
${assets.join("\n")}
</resources>
<library><event name="Organizador de VS"><project name="Show">
<sequence format="r1" duration="${fim + 1}s" tcStart="0s" tcFormat="NDF" audioLayout="stereo" audioRate="${TAXAS[taxa]}"><spine>
<gap name="Base" offset="0s" start="0s" duration="${fim + 1}s">
${clips.join("\n")}
</gap></spine></sequence></project></event></library>
</fcpxml>
`;
}

// MIDI a 120 BPM (960 ticks por segundo) só com os marcadores. Devolve uma string de bytes.
function midi(plano) {
  const be = (n, bytes) => Array.from({ length: bytes }, (_, i) => String.fromCharCode((n >>> (8 * (bytes - 1 - i))) & 255)).join("");
  const vlq = (n) => {
    let s = String.fromCharCode(n & 127);
    while ((n = Math.floor(n / 128)) > 0) s = String.fromCharCode((n & 127) | 128) + s;
    return s;
  };
  let ev = "\x00\xff\x51\x03" + be(500000, 3), antes = 0;
  for (const m of plano.musicas) {
    const nome = unescape(encodeURIComponent(m.rotulo)); // bytes UTF-8
    ev += vlq((m.inicio - antes) * 960) + "\xff\x06" + vlq(nome.length) + nome;
    antes = m.inicio;
  }
  ev += vlq((plano.musicas[plano.musicas.length - 1].fim - antes) * 960) + "\xff\x2f\x00";
  return "MThd" + be(6, 4) + be(0, 2) + be(1, 2) + be(480, 2) + "MTrk" + be(ev.length, 4) + ev;
}

module.exports = { TAXAS, taxaDoShow, papeis, silencio, fcpxml, midi };
