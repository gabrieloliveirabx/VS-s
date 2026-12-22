local B = require("base")
local Mock = require("mock_reaper")
local C = require("reaper.config")
local R = require("core.regras")
local P = require("core.planejador")

local NOMES = { "BASS SYNTH", "BASS", "CLICK 156 BPM", "DRUMS", "EG 1", "EG 2", "GUIDE",
  "KEY STRANGER", "LEAD ATAQUE", "LEAD RIFF", "ORGAN", "PAD INTRO", "PIANO PAD", "PIANO",
  "SEQUENCE FX", "TRAP", "TROMPETES" }
local DUR = 344.615

local function ambiente(opcoes)
  local api, ctl = Mock.novo(opcoes or { duracoes = { ["*"] = DUR } })
  _G.reaper = api
  package.loaded["reaper.sessao"] = nil
  return require("reaper.sessao"), ctl
end

local cfg = C.padrao()
local comp = R.compilar(cfg.regras)

local function musica(titulo, pasta)
  local stems = {}
  for _, n in ipairs(NOMES) do
    local r = R.identificar(n .. ".wav", comp)
    assert(r.status == "ok", n)
    stems[#stems + 1] = { arquivo = n .. ".wav", nome = r.nome, grupo = r.grupo, comprimento = DUR }
  end
  return { titulo = titulo, stems = stems, pasta = pasta or "/proj/VS/x" }
end

-- Planeja e aplica como o script principal faz.
local function incluir(S, musicas, comecarAposAudio)
  local proj = "PROJ"
  local estado = S.lerEstado(proj)
  local plano = assert(P.planejar({ grupos = cfg.grupos, espaco = cfg.espaco_segundos, sessao = estado,
    musicas = musicas, comecarAposAudio = comecarAposAudio }))
  for _, m in ipairs(plano.musicas) do
    for _, s in ipairs(m.stems) do s.destino = "/proj/VS/" .. m.pasta .. "/" .. s.arquivo end
  end
  local ok, err = S.aplicar(proj, plano, cfg.grupos)
  return ok, err, plano
end

-- Confere a estrutura de pastas e devolve, para cada track, o pai.
local function estrutura(ctl)
  local pais, pilha, nivel = {}, {}, 0
  for i, t in ipairs(ctl.st.tracks) do
    pais[t] = pilha[#pilha]
    local d = t.info.I_FOLDERDEPTH
    if d == 1 then
      pilha[#pilha + 1] = t
    elseif d < 0 then
      for _ = 1, -d do
        assert(#pilha > 0, "I_FOLDERDEPTH fecha pasta inexistente na track " .. i)
        pilha[#pilha] = nil
      end
    end
    nivel = nivel + d
  end
  return pais, nivel
end

local function contar(ctl)
  local grupos, tracks = 0, 0
  for _, t in ipairs(ctl.st.tracks) do
    if t.str["P_EXT:orgvs_tipo"] == "grupo" then grupos = grupos + 1 end
    if t.str["P_EXT:orgvs_tipo"] == "track" then tracks = tracks + 1 end
  end
  return grupos, tracks
end

B.teste("aceitação: sessão vazia", function()
  local S, ctl = ambiente()
  local ok, err = incluir(S, { musica("Indesculpavel") })
  B.verdade(ok, err)
  local g, t = contar(ctl)
  B.igual(g, 9, "grupos")
  B.igual(t, 17, "tracks")
  B.igual(#ctl.st.tracks, 26)
  local m = ctl.marcadores()
  B.igual(#m, 1)
  B.igual(m[1].nome, "1 - Indesculpavel")
  B.igual(m[1].pos, 0)
  -- todas as tracks dentro da pasta do seu grupo, pastas na ordem da config
  local pais, nivel = estrutura(ctl)
  B.igual(nivel, 0)
  local ordem = {}
  for _, tr in ipairs(ctl.st.tracks) do
    if tr.str["P_EXT:orgvs_tipo"] == "grupo" then ordem[#ordem + 1] = tr.str["P_EXT:orgvs_grupo"] end
    if tr.str["P_EXT:orgvs_tipo"] == "track" then
      B.igual(pais[tr].str["P_EXT:orgvs_grupo"], tr.str["P_EXT:orgvs_grupo"])
      B.igual(tr.info.I_CUSTOMCOLOR, pais[tr].info.I_CUSTOMCOLOR)
      B.verdade(tr.info.I_CUSTOMCOLOR & 0x1000000 ~= 0)
      -- item alinhado em 0, base de tempo "time", etiquetado
      B.igual(#tr.itens, 1)
      B.igual(tr.itens[1].info.D_POSITION, 0)
      B.perto(tr.itens[1].info.D_LENGTH, DUR)
      B.igual(tr.itens[1].info.C_BEATATTACHMODE, 0)
      B.igual(tr.itens[1].str["P_EXT:orgvs_musica"], "1")
    end
  end
  for i, g in ipairs(cfg.grupos) do B.igual(ordem[i], g.id) end
  B.igual(ctl.st.tracks[1].str.P_NAME, "Click e guia")
  B.igual(ctl.foraDoBloco, 0, "alterações fora do bloco de undo")
  B.igual(ctl.blocos, 1)
end)

B.teste("aceitação: segunda música igual", function()
  local S, ctl = ambiente()
  assert(incluir(S, { musica("Indesculpavel") }))
  local antes = #ctl.st.tracks
  local ok, err = incluir(S, { musica("Indesculpavel") })
  B.verdade(ok, err)
  B.igual(#ctl.st.tracks, antes, "nenhuma track nova")
  local m = ctl.marcadores()
  B.igual(#m, 2)
  B.igual(m[2].nome, "2 - Indesculpavel")
  B.perto(m[2].pos, 354.615)
  for _, tr in ipairs(ctl.st.tracks) do
    if tr.str["P_EXT:orgvs_tipo"] == "track" then
      B.igual(#tr.itens, 2)
      B.perto(tr.itens[2].info.D_POSITION, 354.615)
    end
  end
end)

B.teste("aceitação: track com plugins continua idêntica", function()
  local S, ctl = ambiente()
  local t = ctl.adicionarTrack("Teclado ao vivo", 0, 3)
  t.str.P_NAME = "Teclado ao vivo"
  t.info.I_CUSTOMCOLOR = 12345
  t.info.D_VOL = 0.5
  local foto = Mock.copia(t)
  assert(incluir(S, { musica("Indesculpavel") }))
  assert(incluir(S, { musica("Indesculpavel") }))
  local depois
  for _, x in ipairs(ctl.st.tracks) do if x.str.P_NAME == "Teclado ao vivo" then depois = x end end
  B.verdade(depois)
  for k, v in pairs(foto.info) do B.igual(depois.info[k], v, k) end
  for k, v in pairs(depois.info) do B.igual(foto.info[k], v, k) end
  for k, v in pairs(foto.str) do B.igual(depois.str[k], v, k) end
  for k in pairs(depois.str) do B.verdade(foto.str[k] ~= nil, "etiqueta nova em track que não é VS: " .. k) end
  B.igual(depois.fx, 3)
  -- a track do usuário continua fora das pastas de VS
  B.igual(ctl.st.tracks[1], depois)
end)

B.teste("aceitação: um único Ctrl+Z desfaz a inclusão (várias músicas)", function()
  local S, ctl = ambiente()
  ctl.adicionarTrack("Minha track", 0, 2)
  local antes = Mock.copia(ctl.st)
  assert(incluir(S, { musica("A"), musica("B"), musica("C") }))
  B.igual(#ctl.marcadores(), 3)
  B.igual(ctl.blocos, 1)
  B.igual(ctl.foraDoBloco, 0)
  ctl.ctrlZ()
  B.igual(#ctl.st.tracks, #antes.tracks)
  B.igual(#ctl.marcadores(), 0)
  B.igual(ctl.st.tracks[1].str.P_NAME, "Minha track")
end)

B.teste("áudio sem etiqueta: começa depois quando o usuário pede", function()
  local S, ctl = ambiente()
  local t = ctl.adicionarTrack("Gravação", 0)
  ctl.adicionarItem(t, 5, 100)
  local estado = S.lerEstado("PROJ")
  B.igual(P.precisaPerguntarAudio(estado), true)
  assert(incluir(S, { musica("A") }, true))
  B.perto(ctl.marcadores()[1].pos, 115)
end)

B.teste("numeração continua a dos marcadores existentes", function()
  local S, ctl = ambiente()
  reaper.AddProjectMarker2("PROJ", false, 0, 0, "7 - Antiga", 1, 0)
  reaper.AddProjectMarker2("PROJ", false, 0, 0, "Refrão", 2, 0)
  ctl.foraDoBloco = 0
  local _, _, plano = incluir(S, { musica("Nova") })
  B.igual(plano.musicas[1].rotulo, "8 - Nova")
end)

B.teste("grupo novo entra na ordem certa e sem quebrar pastas", function()
  local S, ctl = ambiente()
  ctl.adicionarTrack("Pasta do usuário", 1)
  ctl.adicionarTrack("Filha do usuário", -1)
  -- primeira música só com bateria e efeitos
  local m1 = { titulo = "A", stems = {
    { arquivo = "DRUMS.wav", nome = "Bateria", grupo = "bateria", comprimento = 10 },
    { arquivo = "FX.wav", nome = "FX", grupo = "efeitos", comprimento = 10 } } }
  assert(incluir(S, { m1 }))
  -- segunda traz click (antes de bateria), baixo (entre) e mais uma bateria
  local m2 = { titulo = "B", stems = {
    { arquivo = "CLICK.wav", nome = "Click", grupo = "click_guia", comprimento = 10 },
    { arquivo = "BASS.wav", nome = "Baixo", grupo = "baixo", comprimento = 10 },
    { arquivo = "KICK.wav", nome = "Bumbo", grupo = "bateria", comprimento = 10 },
    { arquivo = "DRUMS.wav", nome = "Bateria", grupo = "bateria", comprimento = 10 } } }
  assert(incluir(S, { m2 }))
  local pais, nivel = estrutura(ctl)
  B.igual(nivel, 0)
  local seq = {}
  for _, tr in ipairs(ctl.st.tracks) do seq[#seq + 1] = tr.str.P_NAME end
  B.igual(table.concat(seq, ","),
    "Pasta do usuário,Filha do usuário,Click e guia,Click,Bateria,Bateria,Bumbo,Baixo,Baixo,Efeitos,FX")
  for _, tr in ipairs(ctl.st.tracks) do
    if tr.str["P_EXT:orgvs_tipo"] == "track" then
      B.igual(pais[tr].str["P_EXT:orgvs_grupo"], tr.str["P_EXT:orgvs_grupo"], tr.str.P_NAME)
    end
  end
  -- a track do usuário não mudou
  B.igual(ctl.st.tracks[2].info.I_FOLDERDEPTH, -1)
end)

B.teste("filha que não é de VS no fim da pasta não é alterada", function()
  local S, ctl = ambiente()
  assert(incluir(S, { { titulo = "A", stems = {
    { arquivo = "DRUMS.wav", nome = "Bateria", grupo = "bateria", comprimento = 10 } } } }))
  -- usuário coloca uma track sua como última filha da pasta Bateria
  local vs = ctl.st.tracks[2]
  vs.info.I_FOLDERDEPTH = 0
  local minha = ctl.adicionarTrack("Minha perc", -1, 1)
  local foto = Mock.copia(minha.info)
  assert(incluir(S, { { titulo = "B", stems = {
    { arquivo = "KICK.wav", nome = "Bumbo", grupo = "bateria", comprimento = 10 } } } }))
  local _, nivel = estrutura(ctl)
  B.igual(nivel, 0)
  for k, v in pairs(foto) do B.igual(minha.info[k], v, k) end
  B.igual(ctl.st.tracks[#ctl.st.tracks], minha)
end)

B.teste("tracks reaproveitadas pela etiqueta, não pelo nome", function()
  local S, ctl = ambiente()
  assert(incluir(S, { { titulo = "A", stems = {
    { arquivo = "DRUMS.wav", nome = "Bateria", grupo = "bateria", comprimento = 10 } } } }))
  -- usuário renomeia a track: continua sendo reaproveitada
  ctl.st.tracks[2].str.P_NAME = "Bat (minha)"
  -- e cria uma track sua chamada "Bateria" sem etiqueta: não é usada
  ctl.adicionarTrack("Bateria", 0)
  assert(incluir(S, { { titulo = "B", stems = {
    { arquivo = "DRUMS.wav", nome = "Bateria", grupo = "bateria", comprimento = 10 } } } }))
  B.igual(#ctl.st.tracks[2].itens, 2)
  B.igual(#ctl.st.tracks[3].itens, 0)
end)

B.teste("erro no meio não deixa inclusão pela metade", function()
  local S, ctl = ambiente()
  ctl.adicionarTrack("Minha", 0, 1)
  assert(incluir(S, { musica("A") }))
  local antes = Mock.copia(ctl.st)
  ctl.falharEm = "TRAP.wav"
  local m2 = musica("B")
  m2.stems[#m2.stems + 1] = { arquivo = "VIOLINO.wav", nome = "Violino", grupo = "pads", comprimento = DUR }
  local ok, err = incluir(S, { m2 })
  B.igual(ok, false)
  B.verdade(err:find("TRAP"))
  B.igual(#ctl.st.tracks, #antes.tracks)
  B.igual(#ctl.marcadores(), 1)
  for i, t in ipairs(ctl.st.tracks) do
    B.igual(t.info.I_FOLDERDEPTH, antes.tracks[i].info.I_FOLDERDEPTH)
    B.igual(#t.itens, #antes.tracks[i].itens)
    B.igual(t.str.P_NAME, antes.tracks[i].str.P_NAME)
  end
end)
