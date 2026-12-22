-- reaper/sessao.lua
-- Leitura e alteração da sessão aberta do Reaper.
-- Tudo que é VS é reconhecido pelas etiquetas P_EXT:orgvs_*, nunca pelo nome.

local T = require("core.titulo")
local P = require("core.planejador")

local S = {}

S.ETQ_TIPO = "P_EXT:orgvs_tipo"     -- track: "grupo" | "track"
S.ETQ_GRUPO = "P_EXT:orgvs_grupo"   -- track: id do grupo
S.ETQ_NOME = "P_EXT:orgvs_nome"     -- track: nome final
S.ETQ_MUSICA = "P_EXT:orgvs_musica" -- item: número da música
S.ETQ_TITULO = "P_EXT:orgvs_titulo" -- item: título

local function etq_track(tr, chave)
  local ok, v = reaper.GetSetMediaTrackInfo_String(tr, chave, "", false)
  if ok and v ~= "" then return v end
  return nil
end

local function etq_item(it, chave)
  local ok, v = reaper.GetSetMediaItemInfo_String(it, chave, "", false)
  if ok and v ~= "" then return v end
  return nil
end

-- Projeto atual e caminho do arquivo .rpp ("" se nunca foi salvo).
function S.projetoAtual()
  local proj, arquivo = reaper.EnumProjects(-1)
  return proj, arquivo or ""
end

function S.pastaDoProjeto(arquivo)
  return (arquivo:match("^(.*)[/\\][^/\\]+$"))
end

-- Estado da sessão relevante para o planejamento.
function S.lerEstado(proj)
  local estado = {
    tracks = {}, pastas = {}, fimVS = nil, fimSemEtiqueta = nil, ultimoNumero = 0,
  }
  local n = reaper.CountTracks(proj)
  for i = 0, n - 1 do
    local tr = reaper.GetTrack(proj, i)
    local tipo = etq_track(tr, S.ETQ_TIPO)
    if tipo == "track" then
      local nome, grupo = etq_track(tr, S.ETQ_NOME), etq_track(tr, S.ETQ_GRUPO)
      if nome and grupo then
        estado.tracks[#estado.tracks + 1] = { nome = nome, grupo = grupo, track = tr, indice = i }
      end
    elseif tipo == "grupo" then
      local grupo = etq_track(tr, S.ETQ_GRUPO)
      if grupo then estado.pastas[#estado.pastas + 1] = { grupo = grupo, track = tr, indice = i } end
    end
  end
  local ni = reaper.CountMediaItems(proj)
  for i = 0, ni - 1 do
    local it = reaper.GetMediaItem(proj, i)
    local fim = reaper.GetMediaItemInfo_Value(it, "D_POSITION") + reaper.GetMediaItemInfo_Value(it, "D_LENGTH")
    local num = etq_item(it, S.ETQ_MUSICA)
    if num then
      if not estado.fimVS or fim > estado.fimVS then estado.fimVS = fim end
      local nn = tonumber(num)
      if nn and nn > estado.ultimoNumero then estado.ultimoNumero = nn end
    else
      if not estado.fimSemEtiqueta or fim > estado.fimSemEtiqueta then estado.fimSemEtiqueta = fim end
    end
  end
  local _, nm, nr = reaper.CountProjectMarkers(proj)
  for i = 0, (nm + nr) - 1 do
    local ret, isrgn, _, _, nome = reaper.EnumProjectMarkers3(proj, i)
    if ret and ret > 0 and not isrgn then
      local num = T.numeroDoRotulo(nome)
      if num and num > estado.ultimoNumero then estado.ultimoNumero = num end
    end
  end
  return estado
end

---------------------------------------------------------------------------
-- Estrutura de pastas

local function profundidade(tr)
  return math.floor(reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH") + 0.5)
end

-- Índice (0-based) da última track dentro da pasta que começa em 'inicio'.
function S.fimDaPasta(proj, inicio)
  local n = reaper.CountTracks(proj)
  local tr = reaper.GetTrack(proj, inicio)
  if profundidade(tr) ~= 1 then return inicio end
  local nivel = 1
  for i = inicio + 1, n - 1 do
    nivel = nivel + profundidade(reaper.GetTrack(proj, i))
    if nivel <= 0 then return i end
  end
  return n - 1
end

local function indice_da_track(proj, tr)
  return math.floor(reaper.GetMediaTrackInfo_Value(tr, "IP_TRACKNUMBER") + 0.5) - 1
end

local function cor_nativa(cfgcor)
  local C = require("reaper.config")
  local r, g, b = C.corParaRGB(cfgcor)
  return reaper.ColorToNative(r, g, b) | 0x1000000
end

---------------------------------------------------------------------------
-- Aplicação do plano (um único ponto de undo; desfaz tudo se algo falhar)

-- plano: resultado de planejador.planejar, com stems[].destino = caminho do
-- áudio já copiado para a pasta do projeto.
-- grupos: lista de grupos da configuração.
function S.aplicar(proj, plano, grupos)
  local diario = { itens = {}, tracks = {}, profundidades = {}, marcadores = {}, nomes = {}, cores = {} }
  local grupo_por_id = {}
  for _, g in ipairs(grupos) do grupo_por_id[g.id] = g end
  local ordem = P.ordemDosGrupos(grupos)

  local function mudar_profundidade(tr, valor)
    diario.profundidades[#diario.profundidades + 1] = { track = tr, valor = profundidade(tr) }
    reaper.SetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH", valor)
  end

  local function nova_track(indice, nome, cor)
    reaper.InsertTrackAtIndex(indice, false)
    local tr = reaper.GetTrack(proj, indice)
    if not tr then error("Não foi possível criar a track " .. nome) end
    diario.tracks[#diario.tracks + 1] = tr
    reaper.SetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH", 0)
    reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", nome, true)
    reaper.SetMediaTrackInfo_Value(tr, "I_CUSTOMCOLOR", cor)
    return tr
  end

  local function etiquetar_track(tr, tipo, grupo, nome)
    reaper.GetSetMediaTrackInfo_String(tr, S.ETQ_TIPO, tipo, true)
    reaper.GetSetMediaTrackInfo_String(tr, S.ETQ_GRUPO, grupo, true)
    if nome then reaper.GetSetMediaTrackInfo_String(tr, S.ETQ_NOME, nome, true) end
  end

  local function trabalho()
    local estado = S.lerEstado(proj)
    local por_chave = {}
    for _, t in ipairs(estado.tracks) do
      local k = P.chave(t.nome, t.grupo)
      if not por_chave[k] then por_chave[k] = t.track end
    end

    -- novas tracks agrupadas por grupo (na ordem da configuração)
    local novas_por_grupo, lista_grupos = {}, {}
    for _, nt in ipairs(plano.novasTracks) do
      if not novas_por_grupo[nt.grupo] then
        novas_por_grupo[nt.grupo] = {}
        lista_grupos[#lista_grupos + 1] = nt.grupo
      end
      table.insert(novas_por_grupo[nt.grupo], nt)
    end
    table.sort(lista_grupos, function(a, b) return ordem[a] < ordem[b] end)

    for _, gid in ipairs(lista_grupos) do
      local g = grupo_por_id[gid]
      local cor = cor_nativa(g.cor)
      -- procura a pasta do grupo (pela etiqueta)
      local pasta
      for _, p in ipairs(S.lerEstado(proj).pastas) do
        if p.grupo == gid then pasta = p.track break end
      end
      if not pasta then
        -- cria um bloco novo: pasta + filhas, sem mexer nas tracks vizinhas
        local pastas = {}
        for _, p in ipairs(S.lerEstado(proj).pastas) do
          pastas[#pastas + 1] = { grupo = p.grupo, inicio = p.indice, fim = S.fimDaPasta(proj, p.indice) }
        end
        local pos = P.posicaoNovaPasta(gid, pastas, ordem, reaper.CountTracks(proj))
        local pai = nova_track(pos, g.nome, cor)
        etiquetar_track(pai, "grupo", gid)
        reaper.SetMediaTrackInfo_Value(pai, "I_FOLDERDEPTH", 1)
        local lista = novas_por_grupo[gid]
        for i, nt in ipairs(lista) do
          local tr = nova_track(pos + i, nt.nome, cor)
          etiquetar_track(tr, "track", gid, nt.nome)
          reaper.SetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH", i == #lista and -1 or 0)
          por_chave[P.chave(nt.nome, gid)] = tr
        end
      else
        for _, nt in ipairs(novas_por_grupo[gid]) do
          local ip = indice_da_track(proj, pasta)
          local tr
          if profundidade(pasta) ~= 1 then
            -- a pasta foi desfeita pelo usuário: refaz com a nova track como filha
            local d = profundidade(pasta)
            tr = nova_track(ip + 1, nt.nome, cor)
            mudar_profundidade(pasta, 1)
            reaper.SetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH", d - 1)
          else
            local fim = S.fimDaPasta(proj, ip)
            local ultima = reaper.GetTrack(proj, fim)
            if fim == ip then
              -- pasta sem filhas no fim do projeto
              tr = nova_track(ip + 1, nt.nome, cor)
              reaper.SetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH", -1)
            elseif etq_track(ultima, S.ETQ_TIPO) == "track" then
              -- a última filha é de VS: a nova entra depois e herda o fechamento
              local d = profundidade(ultima)
              tr = nova_track(fim + 1, nt.nome, cor)
              mudar_profundidade(ultima, 0)
              reaper.SetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH", d)
            else
              -- a última filha não é de VS: não mexemos nela; entra antes dela
              tr = nova_track(fim, nt.nome, cor)
            end
          end
          etiquetar_track(tr, "track", gid, nt.nome)
          por_chave[P.chave(nt.nome, gid)] = tr
        end
      end
    end

    -- atualiza nome/cor das pastas e cor das tracks de VS dos grupos usados
    local usados = {}
    for _, gid in ipairs(plano.gruposUsados) do usados[gid] = true end
    local n = reaper.CountTracks(proj)
    for i = 0, n - 1 do
      local tr = reaper.GetTrack(proj, i)
      local tipo = etq_track(tr, S.ETQ_TIPO)
      local gid = tipo and etq_track(tr, S.ETQ_GRUPO)
      if gid and usados[gid] and grupo_por_id[gid] then
        local cor = cor_nativa(grupo_por_id[gid].cor)
        local atual = math.floor(reaper.GetMediaTrackInfo_Value(tr, "I_CUSTOMCOLOR"))
        if atual ~= cor then
          diario.cores[#diario.cores + 1] = { track = tr, valor = atual }
          reaper.SetMediaTrackInfo_Value(tr, "I_CUSTOMCOLOR", cor)
        end
        if tipo == "grupo" then
          local _, nome = reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", "", false)
          if nome ~= grupo_por_id[gid].nome then
            diario.nomes[#diario.nomes + 1] = { track = tr, valor = nome }
            reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", grupo_por_id[gid].nome, true)
          end
        end
      end
    end

    -- itens e marcadores
    for _, m in ipairs(plano.musicas) do
      for _, s in ipairs(m.stems) do
        local tr = por_chave[s.chave]
        if not tr then error("Track não encontrada para " .. s.nome) end
        local src = reaper.PCM_Source_CreateFromFile(s.destino)
        if not src then error("O Reaper não conseguiu abrir " .. s.destino) end
        local len = reaper.GetMediaSourceLength(src)
        if not len or len <= 0 then
          reaper.PCM_Source_Destroy(src)
          error("Áudio vazio ou inválido: " .. s.destino)
        end
        local item = reaper.AddMediaItemToTrack(tr)
        if not item then
          reaper.PCM_Source_Destroy(src)
          error("Não foi possível criar o item de " .. s.nome)
        end
        diario.itens[#diario.itens + 1] = item
        local take = reaper.AddTakeToMediaItem(item)
        if not take then error("Não foi possível criar o take de " .. s.nome) end
        reaper.SetMediaItemTake_Source(take, src)
        reaper.GetSetMediaItemTakeInfo_String(take, "P_NAME", s.nome, true)
        reaper.SetMediaItemInfo_Value(item, "C_BEATATTACHMODE", 0) -- base de tempo: time
        reaper.SetMediaItemInfo_Value(item, "D_POSITION", m.inicio)
        reaper.SetMediaItemInfo_Value(item, "D_LENGTH", len)
        reaper.GetSetMediaItemInfo_String(item, S.ETQ_MUSICA, tostring(m.numero), true)
        reaper.GetSetMediaItemInfo_String(item, S.ETQ_TITULO, m.titulo, true)
      end
      local idx = reaper.AddProjectMarker2(proj, false, m.inicio, 0, m.rotulo, m.numero, 0)
      if not idx or idx < 0 then error("Não foi possível criar o marcador " .. m.rotulo) end
      diario.marcadores[#diario.marcadores + 1] = idx
    end
  end

  local function desfazer()
    for i = #diario.itens, 1, -1 do
      local it = diario.itens[i]
      if reaper.ValidatePtr2(proj, it, "MediaItem*") then
        reaper.DeleteTrackMediaItem(reaper.GetMediaItem_Track(it), it)
      end
    end
    for _, idx in ipairs(diario.marcadores) do reaper.DeleteProjectMarker(proj, idx, false) end
    for i = #diario.profundidades, 1, -1 do
      local d = diario.profundidades[i]
      if reaper.ValidatePtr2(proj, d.track, "MediaTrack*") then
        reaper.SetMediaTrackInfo_Value(d.track, "I_FOLDERDEPTH", d.valor)
      end
    end
    for _, c in ipairs(diario.cores) do
      if reaper.ValidatePtr2(proj, c.track, "MediaTrack*") then
        reaper.SetMediaTrackInfo_Value(c.track, "I_CUSTOMCOLOR", c.valor)
      end
    end
    for _, c in ipairs(diario.nomes) do
      if reaper.ValidatePtr2(proj, c.track, "MediaTrack*") then
        reaper.GetSetMediaTrackInfo_String(c.track, "P_NAME", c.valor, true)
      end
    end
    for i = #diario.tracks, 1, -1 do
      local tr = diario.tracks[i]
      if reaper.ValidatePtr2(proj, tr, "MediaTrack*") then reaper.DeleteTrack(tr) end
    end
  end

  local titulo_undo
  if #plano.musicas == 1 then
    titulo_undo = "Organizador de VS: incluir " .. plano.musicas[1].rotulo
  else
    titulo_undo = string.format("Organizador de VS: incluir %d músicas", #plano.musicas)
  end

  reaper.Undo_BeginBlock2(proj)
  reaper.PreventUIRefresh(1)
  local ok, err = pcall(trabalho)
  if not ok then
    pcall(desfazer)
  end
  reaper.PreventUIRefresh(-1)
  if ok then
    reaper.Undo_EndBlock2(proj, titulo_undo, -1)
  else
    reaper.Undo_EndBlock2(proj, "Organizador de VS: inclusão cancelada", -1)
  end
  reaper.TrackList_AdjustWindows(false)
  reaper.UpdateArrange()
  if not ok then return false, tostring(err) end
  return true
end

return S
