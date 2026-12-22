-- core/planejador.lua
-- Calcula, sem tocar na sessão, onde cada música entra, quais tracks
-- reaproveitar/criar e quais marcadores criar.
-- Lua puro: não usa a API do Reaper.

local R = require("core.regras")
local T = require("core.titulo")

local P = {}

local EPS = 1e-9

local function chave(nome, grupo)
  return (grupo or "") .. "\0" .. R.minusculas(R.aparar(nome or ""))
end
P.chave = chave

-- Precisa perguntar sobre áudio sem etiqueta?
-- sessao.fimVS: fim do último item de VS (nil se não houver)
-- sessao.fimSemEtiqueta: fim do último item sem etiqueta (nil se não houver)
function P.precisaPerguntarAudio(sessao)
  local fs = sessao.fimSemEtiqueta
  if not fs then return false end
  local fv = sessao.fimVS
  return (fv == nil) or (fs > fv + EPS)
end

-- Ponto de início da primeira música.
function P.inicio(sessao, espaco, comecarAposAudio)
  local fim = sessao.fimVS
  if comecarAposAudio and sessao.fimSemEtiqueta then
    if not fim or sessao.fimSemEtiqueta > fim then fim = sessao.fimSemEtiqueta end
  end
  if fim == nil then return 0 end
  return fim + espaco
end

-- Valida a entrada e devolve o plano.
-- params = {
--   grupos = { {id=, nome=, cor=}, ... }              -- ordem da configuração
--   espaco = 10,
--   sessao = { tracks = { {nome=, grupo=}, ... },    -- tracks de VS existentes
--              fimVS = n|nil, fimSemEtiqueta = n|nil, ultimoNumero = n },
--   musicas = { { titulo=, stems = { {arquivo=, nome=, grupo=, comprimento=} } } },
--   comecarAposAudio = true|false|nil,
-- }
-- Retorna plano ou nil, mensagem.
function P.planejar(params)
  local grupos = params.grupos or {}
  local ordem = {}
  for i, g in ipairs(grupos) do ordem[g.id] = i end
  local espaco = tonumber(params.espaco) or 0
  if espaco < 0 then return nil, "O espaço entre músicas não pode ser negativo." end
  local sessao = params.sessao or {}
  local musicas = params.musicas or {}
  if #musicas == 0 then return nil, "Nenhuma música para incluir." end

  if P.precisaPerguntarAudio(sessao) and params.comecarAposAudio == nil then
    return nil, "Falta decidir se a inclusão começa após o áudio existente."
  end

  -- tracks existentes
  local existentes = {}
  for _, t in ipairs(sessao.tracks or {}) do
    existentes[chave(t.nome, t.grupo)] = true
  end

  local plano = { musicas = {}, novasTracks = {}, gruposUsados = {} }
  local novas_por_chave = {}
  local grupos_usados = {}

  local inicio = P.inicio(sessao, espaco, params.comecarAposAudio)
  local numero = (tonumber(sessao.ultimoNumero) or 0)

  for im, m in ipairs(musicas) do
    if not T.valido(m.titulo) then
      return nil, string.format("A música %d está sem título.", im)
    end
    if not m.stems or #m.stems == 0 then
      return nil, string.format('"%s" não tem áudios.', m.titulo)
    end
    numero = numero + 1
    local titulo = R.aparar(m.titulo)
    local saida = {
      numero = numero,
      titulo = titulo,
      rotulo = T.rotulo(numero, titulo),
      pasta = T.nomeDePasta(T.rotulo(numero, titulo)),
      inicio = inicio,
      stems = {},
      indiceOrigem = im,
    }
    -- copia e garante nomes únicos dentro da música
    local copia = {}
    for _, s in ipairs(m.stems) do
      if not s.grupo or not ordem[s.grupo] then
        return nil, string.format('"%s": a track "%s" está sem grupo válido.', titulo, s.nome or s.arquivo or "?")
      end
      if not s.nome or R.aparar(s.nome) == "" then
        return nil, string.format('"%s": há uma track sem nome.', titulo)
      end
      local c = tonumber(s.comprimento)
      if not c or c <= 0 then
        return nil, string.format('"%s": não foi possível ler a duração de "%s".', titulo, s.arquivo or s.nome)
      end
      copia[#copia + 1] = { arquivo = s.arquivo, nome = R.aparar(s.nome), grupo = s.grupo, comprimento = c }
    end
    R.nomesUnicos(copia)
    local maior = 0
    for _, s in ipairs(copia) do
      if s.comprimento > maior then maior = s.comprimento end
      local k = chave(s.nome, s.grupo)
      if not existentes[k] and not novas_por_chave[k] then
        local nt = { nome = s.nome, grupo = s.grupo, ordemEntrada = #plano.novasTracks + 1 }
        novas_por_chave[k] = nt
        plano.novasTracks[#plano.novasTracks + 1] = nt
      end
      grupos_usados[s.grupo] = true
      saida.stems[#saida.stems + 1] = {
        arquivo = s.arquivo, nome = s.nome, grupo = s.grupo,
        comprimento = s.comprimento, posicao = inicio, chave = k,
      }
    end
    saida.fim = inicio + maior
    saida.comprimento = maior
    plano.musicas[#plano.musicas + 1] = saida
    inicio = saida.fim + espaco
  end

  -- novas tracks na ordem dos grupos (estável dentro do grupo)
  table.sort(plano.novasTracks, function(a, b)
    if ordem[a.grupo] ~= ordem[b.grupo] then return ordem[a.grupo] < ordem[b.grupo] end
    return a.ordemEntrada < b.ordemEntrada
  end)
  for _, g in ipairs(grupos) do
    if grupos_usados[g.id] then plano.gruposUsados[#plano.gruposUsados + 1] = g.id end
  end
  plano.ultimoNumero = numero
  return plano
end

-- Ordem de um grupo na configuração (para inserir pastas na posição certa).
function P.ordemDosGrupos(grupos)
  local o = {}
  for i, g in ipairs(grupos) do o[g.id] = i end
  return o
end

-- Decide onde inserir a pasta de um grupo novo, dadas as pastas de grupo
-- que já existem na sessão: { {grupo=, inicio=idx, fim=idx}, ... }.
-- Retorna o índice (0-based) onde o bloco deve entrar.
-- totalTracks: número atual de tracks.
function P.posicaoNovaPasta(grupoId, pastasExistentes, ordem, totalTracks)
  local alvo = ordem[grupoId] or math.huge
  local depois, antes = nil, nil
  for _, p in ipairs(pastasExistentes) do
    local o = ordem[p.grupo] or math.huge
    if o > alvo then
      if not depois or p.inicio < depois.inicio then depois = p end
    else
      if not antes or p.fim > antes.fim then antes = p end
    end
  end
  if depois and (not antes or depois.inicio > antes.fim) then return depois.inicio end
  if antes then return antes.fim + 1 end
  if depois then return depois.inicio end
  return totalTracks
end

return P
