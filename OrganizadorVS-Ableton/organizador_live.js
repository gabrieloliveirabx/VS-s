// organizador_live.js — roda no objeto [js] do dispositivo e é o único que
// mexe na sessão do Live (Live Object Model). Escrito em JavaScript antigo
// (ES5) porque o objeto [js] do Max não aceita o moderno.
// Posições no Live são em beats.

inlets = 1;
outlets = 1;

function num(v) { return Number(v instanceof Array ? v[0] : v); }
function texto(v) { return v instanceof Array ? v.join(" ") : String(v); }

// get("tracks") devolve ["id", 1, "id", 2, ...]
function ids(v) {
  var out = [];
  for (var i = 0; i + 1 < v.length; i += 2) if (v[i] === "id" && Number(v[i + 1]) > 0) out.push(Number(v[i + 1]));
  return out;
}

function lerSessao() {
  try {
    var song = new LiveAPI("live_set");
    var snap = { tempo: num(song.get("tempo")), tracks: [], cues: [] };
    var tracks = ids(song.get("tracks"));
    for (var i = 0; i < tracks.length; i++) {
      var t = new LiveAPI("id " + tracks[i]);
      var audio = num(t.get("has_audio_input")) === 1 && num(t.get("is_foldable")) === 0;
      var info = { nome: texto(t.get("name")), audio: audio, clips: [] };
      if (audio) {
        var clips = ids(t.get("arrangement_clips"));
        for (var k = 0; k < clips.length; k++) {
          var c = new LiveAPI("id " + clips[k]);
          info.clips.push({ nome: texto(c.get("name")), inicio: num(c.get("start_time")), fim: num(c.get("end_time")) });
        }
      }
      snap.tracks.push(info);
    }
    var cues = ids(song.get("cue_points"));
    for (var j = 0; j < cues.length; j++) {
      var q = new LiveAPI("id " + cues[j]);
      snap.cues.push({ nome: texto(q.get("name")), tempo: num(q.get("time")) });
    }
    outlet(0, "sessao", JSON.stringify(snap));
  } catch (e) {
    outlet(0, "sessao", JSON.stringify({ tempo: 0, erro: String(e) }));
  }
}

function acharClip(track, posicao) {
  var clips = ids(track.get("arrangement_clips"));
  for (var k = clips.length - 1; k >= 0; k--) {
    var c = new LiveAPI("id " + clips[k]);
    if (Math.abs(num(c.get("start_time")) - posicao) < 0.01) return c;
  }
  return null;
}

function acharCue(song, tempo) {
  var cues = ids(song.get("cue_points"));
  for (var j = 0; j < cues.length; j++) {
    var q = new LiveAPI("id " + cues[j]);
    if (Math.abs(num(q.get("time")) - tempo) < 0.01) return q;
  }
  return null;
}

// plano: { novasTracks: [{nome, indice, cor}], clips: [{track, arquivo, posicao, nome}], cues: [{tempo, nome}] }
// Os índices de "clips" já contam com as tracks novas.
function executar(json) {
  var erros = [];
  try {
    var plano = JSON.parse(json);
    var song = new LiveAPI("live_set");
    var i, t;
    for (i = 0; i < plano.novasTracks.length; i++) {
      var n = plano.novasTracks[i];
      song.call("create_audio_track", n.indice);
      t = new LiveAPI("live_set tracks " + n.indice);
      t.set("name", n.nome);
      t.set("color", n.cor);
    }
    for (i = 0; i < plano.clips.length; i++) {
      var c = plano.clips[i];
      t = new LiveAPI("live_set tracks " + c.track);
      t.call("create_audio_clip", c.arquivo, c.posicao);
      var clip = acharClip(t, c.posicao);
      if (!clip) { erros.push("Não consegui colocar " + c.arquivo); continue; }
      clip.set("warping", 0); // toca no andamento original, preso ao tempo em segundos
      clip.set("name", c.nome);
    }
    var agora = num(song.get("current_song_time"));
    for (i = 0; i < plano.cues.length; i++) {
      var q = plano.cues[i];
      var cue = acharCue(song, q.tempo);
      if (!cue) {
        song.set("current_song_time", q.tempo);
        song.call("set_or_delete_cue"); // só quando não há marcador ali, senão apagaria
        cue = acharCue(song, q.tempo);
      }
      if (cue) cue.set("name", q.nome);
      else erros.push("Não consegui criar o marcador " + q.nome);
    }
    song.set("current_song_time", agora);
  } catch (e) {
    erros.push(String(e));
  }
  outlet(0, "feito", JSON.stringify({ erros: erros }));
}

function anything() {} // ignora outras mensagens do node.script
