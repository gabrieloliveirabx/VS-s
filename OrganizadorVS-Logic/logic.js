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

// arquivos["im|is"] = { url, quadros, canais }, todos na mesma taxa. Os inícios são segundos inteiros.
function fcpxml(plano, grupos, arquivos, taxa) {
  const papel = papeis(plano, grupos);
  const lanes = Object.keys(papel);
  const fim = plano.musicas[plano.musicas.length - 1].fim;
  const assets = [], clips = [];
  plano.musicas.forEach((m, im) => m.stems.forEach((s, is) => {
    const a = arquivos[`${im}|${is}`], id = `a${assets.length + 1}`, dur = `${a.quadros}/${taxa}s`;
    assets.push(`<asset id="${id}" name=${attr(s.nome)} src=${attr(a.url)} start="0s" duration="${dur}" hasAudio="1" audioSources="1" audioChannels="${a.canais}" audioRate="${taxa}"/>`);
    clips.push(`<asset-clip name=${attr(m.rotulo)} ref="${id}" lane="-${lanes.indexOf(s.chave) + 1}" offset="${s.posicao}s" start="0s" duration="${dur}" audioRole=${attr(papel[s.chave])}/>`);
  }));
  return `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE fcpxml>
<fcpxml version="1.8">
<resources>
<format id="r1" name="FFVideoFormat1080p25" frameDuration="100/2500s" width="1920" height="1080"/>
${assets.join("\n")}
</resources>
<library><event name="Organizador de VS"><project name="Show">
<sequence format="r1" duration="${fim}s" tcStart="0s" tcFormat="NDF" audioLayout="stereo" audioRate="${TAXAS[taxa]}"><spine>
<gap name="Base" offset="0s" start="0s" duration="${fim}s">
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

module.exports = { TAXAS, taxaDoShow, papeis, fcpxml, midi };
