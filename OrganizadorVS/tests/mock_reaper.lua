-- tests/mock_reaper.lua
-- Simulação mínima da API do Reaper para testar reaper/sessao.lua fora do Reaper.
-- Inclui um undo simples: Undo_BeginBlock2 tira uma foto da sessão e
-- M.ctrlZ() restaura a foto do último bloco.

local M = {}

local function copia(v, vistos)
  if type(v) ~= "table" then return v end
  vistos = vistos or {}
  if vistos[v] then return vistos[v] end
  local c = {}
  vistos[v] = c
  for k, x in pairs(v) do c[copia(k, vistos)] = copia(x, vistos) end
  return setmetatable(c, getmetatable(v))
end

function M.novo(opcoes)
  opcoes = opcoes or {}
  local st = { tracks = {}, marcadores = {}, proximoMarcador = 1 }
  local api = {}
  local ctl = {
    st = st, duracoes = opcoes.duracoes or {}, blocos = 0, foraDoBloco = 0,
    nivel = 0, pilha = {}, os = opcoes.os or "macOS-arm64", arquivo = opcoes.arquivo or "/proj/Show.rpp",
    falharEm = nil, -- nome de arquivo cuja fonte falha (para testar rollback)
  }

  local function mudou()
    if ctl.nivel == 0 then ctl.foraDoBloco = ctl.foraDoBloco + 1 end
  end

  local function nova_track()
    return { info = { I_FOLDERDEPTH = 0, I_CUSTOMCOLOR = 0 }, str = { P_NAME = "" }, itens = {}, fx = 0 }
  end

  function ctl.adicionarTrack(nome, profundidade, fx)
    local t = nova_track()
    t.str.P_NAME = nome
    t.info.I_FOLDERDEPTH = profundidade or 0
    t.fx = fx or 0
    st.tracks[#st.tracks + 1] = t
    return t
  end

  function ctl.adicionarItem(t, pos, len)
    local it = { info = { D_POSITION = pos, D_LENGTH = len, C_BEATATTACHMODE = -1 }, str = {}, track = t, takes = {} }
    t.itens[#t.itens + 1] = it
    return it
  end

  function ctl.ctrlZ()
    local foto = table.remove(ctl.pilha)
    assert(foto, "nada para desfazer")
    st.tracks = foto.tracks
    st.marcadores = foto.marcadores
    for _, t in ipairs(st.tracks) do for _, it in ipairs(t.itens) do it.track = t end end
  end

  function ctl.marcadores() return st.marcadores end

  local function indice(t)
    for i, x in ipairs(st.tracks) do if x == t then return i end end
    return nil
  end

  api.GetOS = function() return ctl.os end
  api.EnumProjects = function(i) return "PROJ", ctl.arquivo end
  api.CountTracks = function() return #st.tracks end
  api.GetTrack = function(_, i) return st.tracks[i + 1] end
  api.InsertTrackAtIndex = function(i, _)
    mudou()
    if i > #st.tracks then i = #st.tracks end
    table.insert(st.tracks, i + 1, nova_track())
  end
  api.DeleteTrack = function(t)
    mudou()
    local i = indice(t)
    if i then table.remove(st.tracks, i) end
  end
  api.GetMediaTrackInfo_Value = function(t, p)
    if p == "IP_TRACKNUMBER" then return indice(t) or 0 end
    return t.info[p] or 0
  end
  api.SetMediaTrackInfo_Value = function(t, p, v) mudou() t.info[p] = v return true end
  api.GetSetMediaTrackInfo_String = function(t, p, v, set)
    if set then mudou() t.str[p] = v return true, v end
    local x = t.str[p]
    return x ~= nil, x or ""
  end
  api.TrackFX_GetCount = function(t) return t.fx end

  local function todos_itens()
    local l = {}
    for _, t in ipairs(st.tracks) do for _, it in ipairs(t.itens) do l[#l + 1] = it end end
    return l
  end
  api.CountMediaItems = function() return #todos_itens() end
  api.GetMediaItem = function(_, i) return todos_itens()[i + 1] end
  api.CountTrackMediaItems = function(t) return #t.itens end
  api.GetTrackMediaItem = function(t, i) return t.itens[i + 1] end
  api.GetMediaItem_Track = function(it) return it.track end
  api.AddMediaItemToTrack = function(t)
    mudou()
    local it = { info = { D_POSITION = 0, D_LENGTH = 0, C_BEATATTACHMODE = -1 }, str = {}, track = t, takes = {} }
    t.itens[#t.itens + 1] = it
    return it
  end
  api.DeleteTrackMediaItem = function(t, it)
    mudou()
    for i, x in ipairs(t.itens) do if x == it then table.remove(t.itens, i) return true end end
    return false
  end
  api.GetMediaItemInfo_Value = function(it, p) return it.info[p] or 0 end
  api.SetMediaItemInfo_Value = function(it, p, v) mudou() it.info[p] = v return true end
  api.GetSetMediaItemInfo_String = function(it, p, v, set)
    if set then mudou() it.str[p] = v return true, v end
    local x = it.str[p]
    return x ~= nil, x or ""
  end
  api.AddTakeToMediaItem = function(it)
    mudou()
    local tk = { str = {}, item = it }
    it.takes[#it.takes + 1] = tk
    return tk
  end
  api.GetSetMediaItemTakeInfo_String = function(tk, p, v, set)
    if set then mudou() tk.str[p] = v return true, v end
    return tk.str[p] ~= nil, tk.str[p] or ""
  end
  api.PCM_Source_CreateFromFile = function(f)
    if ctl.falharEm and f:find(ctl.falharEm, 1, true) then return nil end
    local nome = f:match("([^/\\]+)$")
    local d = ctl.duracoes[nome] or ctl.duracoes["*"]
    if not d then return nil end
    return { arquivo = f, len = d }
  end
  api.GetMediaSourceLength = function(src) return src.len, false end
  api.GetMediaSourceType = function(src) return "WAVE" end
  api.PCM_Source_Destroy = function() end
  api.SetMediaItemTake_Source = function(tk, src) mudou() tk.fonte = src return true end

  api.AddProjectMarker2 = function(_, isrgn, pos, fim, nome, want, cor)
    mudou()
    local idx = want
    for _, m in ipairs(st.marcadores) do if m.idx == idx then idx = nil break end end
    if not idx or idx < 0 then
      idx = 1
      local usados = {}
      for _, m in ipairs(st.marcadores) do usados[m.idx] = true end
      while usados[idx] do idx = idx + 1 end
    end
    st.marcadores[#st.marcadores + 1] = { isrgn = isrgn, pos = pos, fim = fim, nome = nome, idx = idx, cor = cor }
    table.sort(st.marcadores, function(a, b) return a.pos < b.pos end)
    return idx
  end
  api.CountProjectMarkers = function()
    local nm, nr = 0, 0
    for _, m in ipairs(st.marcadores) do if m.isrgn then nr = nr + 1 else nm = nm + 1 end end
    return nm + nr, nm, nr
  end
  api.EnumProjectMarkers3 = function(_, i)
    local m = st.marcadores[i + 1]
    if not m then return 0 end
    return i + 1, m.isrgn, m.pos, m.fim, m.nome, m.idx, m.cor
  end
  api.DeleteProjectMarker = function(_, idx, isrgn)
    mudou()
    for i, m in ipairs(st.marcadores) do
      if m.idx == idx and m.isrgn == isrgn then table.remove(st.marcadores, i) return true end
    end
    return false
  end
  api.ColorToNative = function(r, g, b) return r | (g << 8) | (b << 16) end
  api.Undo_BeginBlock2 = function()
    ctl.nivel = ctl.nivel + 1
    ctl.pilha[#ctl.pilha + 1] = copia({ tracks = st.tracks, marcadores = st.marcadores })
  end
  api.Undo_EndBlock2 = function() ctl.nivel = ctl.nivel - 1 ctl.blocos = ctl.blocos + 1 end
  api.PreventUIRefresh = function() end
  api.UpdateArrange = function() end
  api.TrackList_AdjustWindows = function() end
  api.ValidatePtr2 = function(_, p, tipo)
    if tipo == "MediaTrack*" then return indice(p) ~= nil end
    if tipo == "MediaItem*" then
      for _, it in ipairs(todos_itens()) do if it == p then return true end end
      return false
    end
    return false
  end
  api.time_precise = os.clock
  api.file_exists = function() return false end
  api.EnumerateFiles = function() return nil end
  api.EnumerateSubdirectories = function() return nil end

  return api, ctl
end

M.copia = copia
return M
