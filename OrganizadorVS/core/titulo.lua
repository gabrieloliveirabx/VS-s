-- core/titulo.lua
-- Extrai o título da música a partir do nome do zip/pasta.
-- Lua puro: não usa a API do Reaper.

local R = require("core.regras")

local T = {}

-- palavras que não fazem parte do título
local RUIDO = {
  vs = true, multitrack = true, multitracks = true, stems = true, stem = true,
  playback = true, multipista = true, multipistas = true, tracks = true,
}

-- nomes genéricos: se o título for só isso, é incerto
local GENERICOS = {
  ["audio"] = true, ["audios"] = true, ["nova pasta"] = true, ["new folder"] = true,
  ["download"] = true, ["downloads"] = true, ["arquivo"] = true, ["arquivos"] = true,
  ["musica"] = true, ["song"] = true, ["untitled"] = true, ["sem titulo"] = true,
}

-- palavras que ficam minúsculas no meio do título
local MINUSCULAS = {
  ["de"] = true, ["da"] = true, ["do"] = true, ["das"] = true, ["dos"] = true,
  ["e"] = true, ["a"] = true, ["o"] = true, ["as"] = true, ["os"] = true,
  ["em"] = true, ["no"] = true, ["na"] = true, ["nos"] = true, ["nas"] = true,
  ["um"] = true, ["uma"] = true, ["com"] = true, ["por"] = true, ["pra"] = true,
  ["para"] = true, ["ao"] = true, ["of"] = true, ["the"] = true, ["and"] = true,
  ["in"] = true, ["to"] = true, ["el"] = true, ["la"] = true, ["y"] = true,
}

local function eh_tom(seg)
  local s = R.aparar(R.semAcento(seg))
  s = s:gsub("^[Tt][Oo][Mm]%s*:?%s*", ""):gsub("^[Kk][Ee][Yy]%s*:?%s*", "")
  s = s:gsub("♯", "#"):gsub("♭", "b")
  local raiz, resto = s:match("^([A-Ga-g][#b]?)%s*(%a*)$")
  if not raiz then return false end
  resto = resto:lower()
  return resto == "" or resto == "m" or resto == "min" or resto == "maj" or resto == "major"
      or resto == "minor" or resto == "menor" or resto == "maior"
end

-- Capitaliza: palavras só em maiúsculas ou só em minúsculas viram "Palavra";
-- palavras com mistura são mantidas. Não adivinha acentos.
function T.capitalizar(s)
  local partes = {}
  local i = 0
  for p in s:gmatch("%S+") do
    i = i + 1
    local min = R.minusculas(p)
    if p == R.maiusculas(p) or p == min then
      if i > 1 and MINUSCULAS[R.semAcento(min)] then
        partes[#partes + 1] = min
      else
        partes[#partes + 1] = R.capitalizarPalavra(min)
      end
    else
      partes[#partes + 1] = p
    end
  end
  return table.concat(partes, " ")
end

local function remover_palavras(seg, conjunto_norm)
  -- remove palavras inteiras cuja forma normalizada está no conjunto
  local out = {}
  for p in seg:gmatch("%S+") do
    local n = R.normalizar(p, { manterExtensao = true, manterBpm = true })
    if not conjunto_norm[n] then out[#out + 1] = p end
  end
  return table.concat(out, " ")
end

local function remover_sequencia(seg, artista_tokens)
  -- remove uma sequência de palavras (artista com mais de uma palavra)
  local palavras = {}
  for p in seg:gmatch("%S+") do palavras[#palavras + 1] = p end
  local norm = {}
  for i, p in ipairs(palavras) do norm[i] = R.normalizar(p, { manterExtensao = true, manterBpm = true }) end
  local n = #artista_tokens
  local i = 1
  local out = {}
  while i <= #palavras do
    local casa = n > 0 and i + n - 1 <= #palavras
    if casa then
      for k = 1, n do
        if norm[i + k - 1] ~= artista_tokens[k] then casa = false break end
      end
    end
    if casa then i = i + n else out[#out + 1] = palavras[i] i = i + 1 end
  end
  return table.concat(out, " ")
end

-- Retorna { titulo = "Indesculpavel", incerto = false, motivo = nil }
function T.extrair(nomeOrigem, artistas)
  local nome = R.nomeDoArquivo(nomeOrigem or "")
  nome = nome:gsub("%.[Zz][Ii][Pp]$", "")
  nome = nome:gsub("_", " ")
  -- separa segmentos por traços com espaço em volta (ou "|")
  nome = nome:gsub("%s+[%-–—]+%s+", "\1"):gsub("%s*|%s*", "\1")
  nome = nome:gsub("^%s*[%-–—]+%s*", ""):gsub("%s*[%-–—]+%s*$", "")
  local artistas_tok = {}
  for _, a in ipairs(artistas or {}) do
    local toks = R.tokens(R.normalizar(a, { manterExtensao = true, manterBpm = true }))
    if #toks > 0 then artistas_tok[#artistas_tok + 1] = toks end
  end
  local restantes = {}
  for seg in (nome .. "\1"):gmatch("([^\1]*)\1") do
    -- BPM
    local low = R.minusculas(seg)
    local s = seg
    local a, b = low:find("[%(%[]?%s*%d+[%.,]?%d*%s*bpms?%s*[%)%]]?")
    while a do
      s = s:sub(1, a - 1) .. " " .. s:sub(b + 1)
      low = R.minusculas(s)
      a, b = low:find("[%(%[]?%s*%d+[%.,]?%d*%s*bpms?%s*[%)%]]?")
    end
    a, b = low:find("%f[%a]bpms?%s*:?%s*%d+[%.,]?%d*")
    if a then s = s:sub(1, a - 1) .. " " .. s:sub(b + 1) end
    s = R.aparar(s:gsub("%s+", " "))
    if eh_tom(s) then s = "" end
    -- tom entre parênteses: "(Bm)"
    s = s:gsub("[%(%[]%s*([^%)%]]-)%s*[%)%]]", function(dentro)
      if eh_tom(dentro) then return " " end
    end)
    for _, toks in ipairs(artistas_tok) do s = remover_sequencia(s, toks) end
    s = remover_palavras(s, RUIDO)
    s = s:gsub("[%(%[]%s*[%)%]]", " ")
    s = R.aparar(s:gsub("%s+", " "))
    if s ~= "" then restantes[#restantes + 1] = s end
  end
  -- "1 - Canção": o número na frente é a ordem da música
  if #restantes > 1 and restantes[1]:find("^%d%d?$") then table.remove(restantes, 1) end
  local bruto = restantes[1] or ""
  local titulo = T.capitalizar(bruto)
  local norm = R.normalizar(titulo, { manterExtensao = true, manterBpm = true })
  if titulo == "" then
    return { titulo = "", incerto = true, motivo = "vazio" }
  end
  if not norm:find("%a") then
    return { titulo = titulo, incerto = true, motivo = "sem_letras" }
  end
  if GENERICOS[norm] or #norm < 2 then
    return { titulo = titulo, incerto = true, motivo = "generico" }
  end
  return { titulo = titulo, incerto = false }
end

-- Valida um título digitado pelo usuário.
function T.valido(titulo)
  if type(titulo) ~= "string" then return false end
  return R.aparar(titulo) ~= ""
end

-- Nome seguro para pasta/arquivo em Windows e Mac.
function T.nomeDePasta(s)
  s = s:gsub('[\\/:%*%?"<>|%c]', " ")
  s = s:gsub("%s+", " ")
  s = R.aparar(s):gsub("[%. ]+$", "")
  local reservados = { con = 1, prn = 1, aux = 1, nul = 1, com1 = 1, lpt1 = 1 }
  if reservados[s:lower()] then s = s .. "_" end
  if s == "" then s = "Sem titulo" end
  return s
end

-- "N - Título"
function T.rotulo(numero, titulo)
  return string.format("%d - %s", numero, R.aparar(titulo))
end

-- Lê o número de um marcador "N - Título" (ou nil)
function T.numeroDoRotulo(nome)
  local n = (nome or ""):match("^%s*(%d+)%s*%-")
  return n and tonumber(n) or nil
end

return T
