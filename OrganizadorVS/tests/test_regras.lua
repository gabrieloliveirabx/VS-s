local B = require("base")
local R = require("core.regras")
local C = require("reaper.config")

local cfg = C.padrao()
local comp = R.compilar(cfg.regras)
local function id(nome) return R.identificar(nome, comp) end

B.teste("normalização", function()
  B.igual(R.normalizar("Órgão_Principal-01.WAV"), "orgao principal 01")
  B.igual(R.normalizar("CLICK 156 BPM.wav"), "click")
  B.igual(R.normalizar("Click_156bpm.wav"), "click")
  B.igual(R.normalizar("BPM 78 - Guia.wav"), "guia")
  B.igual(R.normalizar("EG1.wav"), "eg 1")
  B.igual(R.normalizar("Hi-Hat.aif"), "hi hat")
end)

B.teste("17 stems do teste de aceitação sem dúvida", function()
  local esperado = {
    ["BASS SYNTH.wav"] = { "Baixo Synth", "baixo" },
    ["BASS.wav"] = { "Baixo", "baixo" },
    ["CLICK 156 BPM.wav"] = { "Click", "click_guia" },
    ["DRUMS.wav"] = { "Bateria", "bateria" },
    ["EG 1.wav"] = { "Guitarra 1", "guitarras" },
    ["EG 2.wav"] = { "Guitarra 2", "guitarras" },
    ["GUIDE.wav"] = { "Guia", "click_guia" },
    ["KEY STRANGER.wav"] = { "Key Stranger", "teclados" },
    ["LEAD ATAQUE.wav"] = { "Lead Ataque", "leads" },
    ["LEAD RIFF.wav"] = { "Lead Riff", "leads" },
    ["ORGAN.wav"] = { "Órgão", "teclados" },
    ["PAD INTRO.wav"] = { "Pad Intro", "pads" },
    ["PIANO PAD.wav"] = { "Piano Pad", "pads" },
    ["PIANO.wav"] = { "Piano", "teclados" },
    ["SEQUENCE FX.wav"] = { "Sequence FX", "efeitos" },
    ["TRAP.wav"] = { "Trap", "bateria" },
    ["TROMPETES.wav"] = { "Trompetes", "metais" },
  }
  local grupos = {}
  local n = 0
  for arq, e in pairs(esperado) do
    local r = id(arq)
    B.igual(r.status, "ok", arq)
    B.igual(r.nome, e[1], arq)
    B.igual(r.grupo, e[2], arq)
    grupos[r.grupo] = true
    n = n + 1
  end
  local ng = 0
  for _ in pairs(grupos) do ng = ng + 1 end
  B.igual(n, 17)
  B.igual(ng, 9)
end)

B.teste("termo mais longo vence", function()
  B.igual(id("Bass Synth").nome, "Baixo Synth")
  B.igual(id("piano pad").nome, "Piano Pad")
  B.igual(id("Lead Riff").nome, "Lead Riff")
  B.igual(id("Lead").nome, "Lead")
end)

B.teste("palavras inteiras", function()
  -- "bassoon" não é "bass"; "eggs" não é "eg"
  B.igual(id("bassoon").status, "duvida")
  B.igual(id("eggs").status, "duvida")
end)

B.teste("preserva número e L/R", function()
  B.igual(id("EG 1").nome, "Guitarra 1")
  B.igual(id("GTR L").nome, "Guitarra L")
  B.igual(id("gtr_r").nome, "Guitarra R")
  B.igual(id("Guitar Left 2").nome, "Guitarra L 2")
  B.igual(id("EG 01").nome, "Guitarra 1")
  -- número antes do termo (índice da faixa) é ignorado
  B.igual(id("01 Click").nome, "Click")
  B.igual(id("03 - Kick 78bpm").nome, "Bumbo")
end)

B.teste("sinônimos PT/EN", function()
  B.igual(id("Bumbo").nome, "Bumbo")
  B.igual(id("SNARE").nome, "Caixa")
  B.igual(id("Metrônomo").nome, "Click")
  B.igual(id("Violão").nome, "Violão")
  B.igual(id("Acoustic Guitar").nome, "Violão")
  B.igual(id("Keys").grupo, "teclados")
  B.igual(id("Strings").grupo, "pads")
  B.igual(id("Brass").grupo, "metais")
  B.igual(id("Overhead L").nome, "Overhead L")
end)

B.teste("vocal e BV sem grupo viram dúvida", function()
  B.igual(id("Vocal").status, "duvida")
  B.igual(id("BV 1").status, "duvida")
  B.igual(id("Choir").status, "duvida")
end)

B.teste("empate entre grupos é dúvida", function()
  local r = id("Piano Bass")
  B.igual(r.status, "duvida")
  B.igual(r.motivo, "empate")
  B.igual(#r.candidatos, 2)
end)

B.teste("regras de grupos inexistentes são ignoradas", function()
  local c = R.compilar({ { termo = "vox", nome = "Voz", grupo = "vozes" } })
  B.igual(R.identificar("vox", c, { bateria = true }).status, "duvida")
  B.igual(R.identificar("vox", c, { vozes = true }).status, "ok")
end)

B.teste("termo e nome sugeridos", function()
  B.igual(R.termoSugerido("VIOLINO 2 - 78 BPM.wav"), "violino")
  B.igual(R.termoSugerido("01 Voz Guia L.wav"), "voz guia")
  B.igual(R.nomeSugerido("VIOLINO 2 - 78 BPM.wav"), "Violino 2")
  B.igual(R.nomeSugerido("ÓRGÃO_l.wav"), "Órgão L")
end)

B.teste("nomes repetidos recebem numeração", function()
  local l = R.nomesUnicos({
    { nome = "Guitarra", grupo = "g" }, { nome = "Guitarra", grupo = "g" },
    { nome = "Guitarra 2", grupo = "g" }, { nome = "Guitarra", grupo = "g" },
    { nome = "Guitarra", grupo = "outro" },
  })
  B.igual(l[1].nome, "Guitarra")
  B.igual(l[2].nome, "Guitarra 3")
  B.igual(l[3].nome, "Guitarra 2")
  B.igual(l[4].nome, "Guitarra 4")
  B.igual(l[5].nome, "Guitarra")
end)

B.teste("salvar regra cria ou atualiza", function()
  local lista = { { termo = "vox", nome = "Voz", grupo = "a" } }
  local ok, como = R.salvarRegra(lista, "VOX", "Vocal", "b")
  B.verdade(ok) B.igual(como, "atualizada") B.igual(lista[1].nome, "Vocal")
  ok, como = R.salvarRegra(lista, "Violino", "Violino", "b")
  B.igual(como, "criada") B.igual(lista[2].termo, "violino")
end)

B.teste("maiúsculas e minúsculas com acento", function()
  B.igual(R.minusculas("ÓRGÃO ÇÉU"), "órgão çéu")
  B.igual(R.maiusculas("órgão"), "ÓRGÃO")
  B.igual(R.semAcento("Violão Órgão"), "Violao Orgao")
end)
