local B = require("base")
local P = require("core.planejador")
local C = require("reaper.config")
local R = require("core.regras")

local cfg = C.padrao()
local comp = R.compilar(cfg.regras)
local NOMES = { "BASS SYNTH", "BASS", "CLICK 156 BPM", "DRUMS", "EG 1", "EG 2", "GUIDE",
  "KEY STRANGER", "LEAD ATAQUE", "LEAD RIFF", "ORGAN", "PAD INTRO", "PIANO PAD", "PIANO",
  "SEQUENCE FX", "TRAP", "TROMPETES" }

local function musica(titulo)
  local stems = {}
  for _, n in ipairs(NOMES) do
    local r = R.identificar(n .. ".wav", comp)
    stems[#stems + 1] = { arquivo = n .. ".wav", nome = r.nome, grupo = r.grupo, comprimento = 344.615 }
  end
  return { titulo = titulo, stems = stems }
end

B.teste("sessão vazia: 17 tracks novas em 9 grupos, começa em 0", function()
  local p = assert(P.planejar({ grupos = cfg.grupos, espaco = 10, sessao = { tracks = {}, ultimoNumero = 0 },
    musicas = { musica("Indesculpavel") } }))
  B.igual(#p.novasTracks, 17)
  B.igual(#p.gruposUsados, 9)
  B.igual(p.musicas[1].inicio, 0)
  B.igual(p.musicas[1].rotulo, "1 - Indesculpavel")
  B.perto(p.musicas[1].fim, 344.615)
  -- ordem dos grupos respeitada
  B.igual(p.novasTracks[1].grupo, "click_guia")
  B.igual(p.novasTracks[17].grupo, "efeitos")
end)

B.teste("segunda música igual: nenhuma track nova, início 354,615", function()
  local existentes = {}
  for _, s in ipairs(musica("x").stems) do existentes[#existentes + 1] = { nome = s.nome, grupo = s.grupo } end
  local p = assert(P.planejar({ grupos = cfg.grupos, espaco = 10,
    sessao = { tracks = existentes, fimVS = 344.615, ultimoNumero = 1 },
    musicas = { musica("Indesculpavel") } }))
  B.igual(#p.novasTracks, 0)
  B.perto(p.musicas[1].inicio, 354.615)
  B.igual(p.musicas[1].numero, 2)
  B.igual(p.musicas[1].rotulo, "2 - Indesculpavel")
end)

B.teste("várias músicas em sequência", function()
  local p = assert(P.planejar({ grupos = cfg.grupos, espaco = 10, sessao = { tracks = {}, ultimoNumero = 4 },
    musicas = { musica("A"), musica("B") } }))
  B.igual(p.musicas[1].numero, 5)
  B.igual(p.musicas[2].numero, 6)
  B.perto(p.musicas[2].inicio, 354.615)
  B.igual(#p.novasTracks, 17)
  for _, s in ipairs(p.musicas[2].stems) do B.perto(s.posicao, 354.615) end
end)

B.teste("áudio sem etiqueta exige decisão", function()
  local base = { grupos = cfg.grupos, espaco = 10, musicas = { musica("A") } }
  base.sessao = { tracks = {}, fimSemEtiqueta = 50, ultimoNumero = 0 }
  local p, err = P.planejar(base)
  B.igual(p, nil) B.verdade(err)
  base.comecarAposAudio = true
  B.perto(assert(P.planejar(base)).musicas[1].inicio, 60)
  base.comecarAposAudio = false
  B.perto(assert(P.planejar(base)).musicas[1].inicio, 0)
  -- áudio que termina antes do VS não pergunta
  B.igual(P.precisaPerguntarAudio({ fimVS = 100, fimSemEtiqueta = 50 }), false)
  B.igual(P.precisaPerguntarAudio({ fimVS = 100, fimSemEtiqueta = 150 }), true)
  B.igual(P.precisaPerguntarAudio({}), false)
end)

B.teste("duplicados na mesma música não se sobrepõem", function()
  local m = { titulo = "X", stems = {
    { arquivo = "a/EG.wav", nome = "Guitarra", grupo = "guitarras", comprimento = 10 },
    { arquivo = "b/EG.wav", nome = "Guitarra", grupo = "guitarras", comprimento = 12 },
  } }
  local p = assert(P.planejar({ grupos = cfg.grupos, espaco = 10, sessao = { tracks = {} }, musicas = { m } }))
  B.igual(p.musicas[1].stems[1].nome, "Guitarra")
  B.igual(p.musicas[1].stems[2].nome, "Guitarra 2")
  B.igual(#p.novasTracks, 2)
  B.perto(p.musicas[1].fim, 12)
end)

B.teste("valida antes de planejar", function()
  local ruim = { titulo = "X", stems = { { arquivo = "a", nome = "A", grupo = "nao_existe", comprimento = 1 } } }
  B.igual((P.planejar({ grupos = cfg.grupos, espaco = 10, sessao = {}, musicas = { ruim } })), nil)
  local sem_titulo = { titulo = "  ", stems = musica("a").stems }
  B.igual((P.planejar({ grupos = cfg.grupos, espaco = 10, sessao = {}, musicas = { sem_titulo } })), nil)
  local sem_dur = { titulo = "X", stems = { { arquivo = "a", nome = "A", grupo = "bateria", comprimento = 0 } } }
  B.igual((P.planejar({ grupos = cfg.grupos, espaco = 10, sessao = {}, musicas = { sem_dur } })), nil)
end)

B.teste("posição de pasta nova segue a ordem dos grupos", function()
  local ordem = P.ordemDosGrupos(cfg.grupos)
  local pastas = { { grupo = "bateria", inicio = 2, fim = 5 }, { grupo = "teclados", inicio = 10, fim = 14 } }
  B.igual(P.posicaoNovaPasta("click_guia", pastas, ordem, 20), 2)
  B.igual(P.posicaoNovaPasta("baixo", pastas, ordem, 20), 10)
  B.igual(P.posicaoNovaPasta("efeitos", pastas, ordem, 20), 15)
  B.igual(P.posicaoNovaPasta("efeitos", {}, ordem, 20), 20)
end)
