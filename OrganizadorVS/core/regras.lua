-- core/regras.lua
-- Identificação de stems por regras (termo -> nome final | grupo).
-- Lua puro: não usa a API do Reaper.

local R = {}

---------------------------------------------------------------------------
-- Texto UTF-8 (somente o necessário para nomes em PT/EN/ES)

local ACENTOS = {
  ["à"]="a",["á"]="a",["â"]="a",["ã"]="a",["ä"]="a",["å"]="a",
  ["À"]="A",["Á"]="A",["Â"]="A",["Ã"]="A",["Ä"]="A",["Å"]="A",
  ["ç"]="c",["Ç"]="C",
  ["è"]="e",["é"]="e",["ê"]="e",["ë"]="e",
  ["È"]="E",["É"]="E",["Ê"]="E",["Ë"]="E",
  ["ì"]="i",["í"]="i",["î"]="i",["ï"]="i",
  ["Ì"]="I",["Í"]="I",["Î"]="I",["Ï"]="I",
  ["ñ"]="n",["Ñ"]="N",
  ["ò"]="o",["ó"]="o",["ô"]="o",["õ"]="o",["ö"]="o",
  ["Ò"]="O",["Ó"]="O",["Ô"]="O",["Õ"]="O",["Ö"]="O",
  ["ù"]="u",["ú"]="u",["û"]="u",["ü"]="u",
  ["Ù"]="U",["Ú"]="U",["Û"]="U",["Ü"]="U",
  ["ý"]="y",["ÿ"]="y",["Ý"]="Y",
  ["º"]="o",["ª"]="a",
}

-- Itera caracteres UTF-8 (tolerante a bytes inválidos).
local function caracteres(s)
  return s:gmatch("[%z\1-\127\194-\244][\128-\191]*")
end
R.caracteres = caracteres

function R.semAcento(s)
  local out = {}
  for ch in caracteres(s) do out[#out + 1] = ACENTOS[ch] or ch end
  return table.concat(out)
end

-- Maiúsculas/minúsculas para ASCII e Latin-1 (U+00C0..U+00DE <-> U+00E0..U+00FE)
local function ch_minuscula(ch)
  if #ch == 1 then return ch:lower() end
  if #ch == 2 and ch:byte(1) == 0xC3 then
    local b = ch:byte(2)
    if b >= 0x80 and b <= 0x9E and b ~= 0x97 then return string.char(0xC3, b + 0x20) end
  end
  return ch
end
local function ch_maiuscula(ch)
  if #ch == 1 then return ch:upper() end
  if #ch == 2 and ch:byte(1) == 0xC3 then
    local b = ch:byte(2)
    if b >= 0xA0 and b <= 0xBE and b ~= 0xB7 then return string.char(0xC3, b - 0x20) end
  end
  return ch
end

function R.minusculas(s)
  local out = {}
  for ch in caracteres(s) do out[#out + 1] = ch_minuscula(ch) end
  return table.concat(out)
end

function R.maiusculas(s)
  local out = {}
  for ch in caracteres(s) do out[#out + 1] = ch_maiuscula(ch) end
  return table.concat(out)
end

-- Primeira letra maiúscula, resto como está.
function R.capitalizarPalavra(p)
  local primeiro = true
  local out = {}
  for ch in caracteres(p) do
    if primeiro then out[#out + 1] = ch_maiuscula(ch) primeiro = false
    else out[#out + 1] = ch end
  end
  return table.concat(out)
end

function R.aparar(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

---------------------------------------------------------------------------
-- Normalização

local EXT_AUDIO = {
  wav = true, wave = true, aif = true, aiff = true, aifc = true, flac = true,
  mp3 = true, ogg = true, opus = true, m4a = true, wv = true, caf = true,
  bwf = true, w64 = true,
}
R.EXT_AUDIO = EXT_AUDIO

-- Remove a extensão do nome de arquivo (".wav", ".zip", etc.).
function R.semExtensao(nome)
  local base, ext = nome:match("^(.+)%.([%w]+)$")
  if base and #ext <= 5 and not ext:match("^%d+$") then return base end
  return nome
end

-- Extrai só o nome do arquivo de um caminho (/ ou \).
function R.nomeDoArquivo(caminho)
  return caminho:match("([^/\\]+)[/\\]*$") or caminho
end

-- Remove "NNN BPM", "NNNbpm", "BPM NNN" (texto já em minúsculas, sem acento).
function R.removerBpm(s)
  s = s:gsub("%d+[%.,]?%d*%s*%-?%s*bpms?%f[%A]", " ")
  s = s:gsub("%f[%a]bpms?%s*[:%-]?%s*%d+[%.,]?%d*", " ")
  s = s:gsub("%f[%a]bpms?%f[%A]", " ")
  return s
end

-- minúsculas, sem acento, sem extensão, sem BPM, separadores viram espaço,
-- letras e números grudados são separados ("eg1" -> "eg 1").
function R.normalizar(nome, opcoes)
  opcoes = opcoes or {}
  local s = nome
  if not opcoes.manterExtensao then s = R.semExtensao(R.nomeDoArquivo(s)) end
  s = R.semAcento(R.minusculas(s))
  if not opcoes.manterBpm then s = R.removerBpm(s) end
  s = s:gsub("[^%w]", " ")
  s = s:gsub("(%a)(%d)", "%1 %2"):gsub("(%d)(%a)", "%1 %2")
  s = s:gsub("%s+", " ")
  return R.aparar(s)
end

function R.tokens(s)
  local t = {}
  for w in s:gmatch("%S+") do t[#t + 1] = w end
  return t
end

---------------------------------------------------------------------------
-- Modificadores preservados (número e L/R)

local LADOS = {
  l = "L", r = "R", left = "L", right = "R", lft = "L", rgt = "R",
  esq = "L", dir = "R", esquerda = "L", direita = "R", esquerdo = "L", direito = "R",
}
R.LADOS = LADOS

local function modificador(tok)
  if tok:match("^%d+$") then
    local n = tonumber(tok)
    return tostring(math.tointeger(n) or n)
  end
  return LADOS[tok]
end

---------------------------------------------------------------------------
-- Regras

-- Compila uma lista de regras { {termo=, nome=, grupo=}, ... }.
function R.compilar(lista)
  local c = {}
  for i, r in ipairs(lista or {}) do
    if type(r) == "table" and type(r.termo) == "string" then
      local toks = R.tokens(R.normalizar(r.termo, { manterExtensao = true, manterBpm = true }))
      if #toks > 0 then
        c[#c + 1] = { tokens = toks, n = #toks, nome = r.nome, grupo = r.grupo, termo = r.termo, indice = i }
      end
    end
  end
  return c
end

local function casa_em(tokens, termo, pos)
  for k = 1, termo.n do
    if tokens[pos + k - 1] ~= termo.tokens[k] then return false end
  end
  return true
end

-- Identifica um arquivo/nome de track.
-- Retorna:
--   { status = "ok", nome = "Guitarra 1", grupo = "guitarras", termo = "eg", base = "Guitarra" }
--   { status = "duvida", motivo = "sem_regra" | "empate", candidatos = {...} }
-- gruposValidos (opcional): conjunto id->true; regras de grupos inexistentes são ignoradas.
function R.identificar(nomeArquivo, compiladas, gruposValidos)
  local norm = R.normalizar(nomeArquivo)
  local tokens = R.tokens(norm)
  local achados = {}
  local maior = 0
  for _, termo in ipairs(compiladas) do
    if not gruposValidos or gruposValidos[termo.grupo] then
      for pos = 1, #tokens - termo.n + 1 do
        if casa_em(tokens, termo, pos) then
          achados[#achados + 1] = { termo = termo, pos = pos }
          if termo.n > maior then maior = termo.n end
        end
      end
    end
  end
  if #achados == 0 then
    return { status = "duvida", motivo = "sem_regra", candidatos = {}, normalizado = norm }
  end
  local melhores, grupos, ngrupos = {}, {}, 0
  for _, a in ipairs(achados) do
    if a.termo.n == maior then
      melhores[#melhores + 1] = a
      if not grupos[a.termo.grupo] then grupos[a.termo.grupo] = true ngrupos = ngrupos + 1 end
    end
  end
  if ngrupos > 1 then
    local cand = {}
    for _, a in ipairs(melhores) do
      cand[#cand + 1] = { termo = a.termo.termo, nome = a.termo.nome, grupo = a.termo.grupo }
    end
    return { status = "duvida", motivo = "empate", candidatos = cand, normalizado = norm }
  end
  table.sort(melhores, function(a, b)
    if a.pos ~= b.pos then return a.pos < b.pos end
    return a.termo.indice < b.termo.indice
  end)
  local escolhido = melhores[1]
  -- número e L/R que vêm depois do termo
  local mods = {}
  for i = escolhido.pos + escolhido.termo.n, #tokens do
    local m = modificador(tokens[i])
    if m then mods[#mods + 1] = m end
  end
  local nome = escolhido.termo.nome
  if #mods > 0 then nome = nome .. " " .. table.concat(mods, " ") end
  return {
    status = "ok", nome = nome, base = escolhido.termo.nome,
    grupo = escolhido.termo.grupo, termo = escolhido.termo.termo, normalizado = norm,
  }
end

-- Termo sugerido para salvar como regra a partir de um arquivo em dúvida:
-- normalizado, sem BPM e sem número/L-R no final.
function R.termoSugerido(nomeArquivo)
  local toks = R.tokens(R.normalizar(nomeArquivo))
  while #toks > 0 and modificador(toks[#toks]) do toks[#toks] = nil end
  -- remove números soltos no início ("01 violino")
  while #toks > 0 and toks[1]:match("^%d+$") do table.remove(toks, 1) end
  return table.concat(toks, " ")
end

-- Nome sugerido para uma track em dúvida: nome original sem extensão/BPM,
-- palavras capitalizadas.
function R.nomeSugerido(nomeArquivo)
  local s = R.semExtensao(R.nomeDoArquivo(nomeArquivo))
  s = s:gsub("[_%.]", " ")
  -- remove BPM preservando acentos/maiúsculas do restante
  local low = R.minusculas(s)
  local ini, fim = low:find("%d+[%.,]?%d*%s*%-?%s*bpms?")
  if ini then s = s:sub(1, ini - 1) .. " " .. s:sub(fim + 1) end
  s = s:gsub("%s[%-–—]+%s", " "):gsub("^[%-–—%s]+", ""):gsub("[%-–—%s]+$", "")
  s = s:gsub("%s+", " ")
  s = R.aparar(s)
  local partes = {}
  for p in s:gmatch("%S+") do
    local min = R.minusculas(p)
    if p == R.maiusculas(p) or p == min then
      if LADOS[min] and #min == 1 then partes[#partes + 1] = R.maiusculas(p)
      else partes[#partes + 1] = R.capitalizarPalavra(min) end
    else
      partes[#partes + 1] = p
    end
  end
  return table.concat(partes, " ")
end

-- Nomes repetidos na mesma música recebem numeração: o primeiro mantém o
-- nome; os seguintes recebem " 2", " 3"... sem colidir com nomes existentes.
-- itens: lista de { nome=, grupo= }. Altera e devolve a lista.
function R.nomesUnicos(itens)
  local usados = {}
  local function chave(nome, grupo) return (grupo or "") .. "\0" .. R.minusculas(nome) end
  -- nomes "fixos" (que não colidem) são reservados primeiro
  local contagem = {}
  for _, it in ipairs(itens) do
    local k = chave(it.nome, it.grupo)
    contagem[k] = (contagem[k] or 0) + 1
  end
  for _, it in ipairs(itens) do
    local k = chave(it.nome, it.grupo)
    if contagem[k] == 1 then usados[k] = true end
  end
  local vistos = {}
  for _, it in ipairs(itens) do
    local k = chave(it.nome, it.grupo)
    if contagem[k] > 1 then
      if not vistos[k] and not usados[k] then
        vistos[k] = true
        usados[k] = true
      else
        local n = 2
        local base = it.nome
        while usados[chave(base .. " " .. n, it.grupo)] do n = n + 1 end
        it.nome = base .. " " .. n
        usados[chave(it.nome, it.grupo)] = true
      end
    end
  end
  return itens
end

-- Insere ou atualiza uma regra (mesmo termo normalizado = atualiza).
function R.salvarRegra(lista, termo, nome, grupo)
  local nt = R.normalizar(termo, { manterExtensao = true, manterBpm = true })
  if nt == "" then return false, "Termo vazio" end
  for _, r in ipairs(lista) do
    if R.normalizar(r.termo, { manterExtensao = true, manterBpm = true }) == nt then
      r.nome, r.grupo = nome, grupo
      return true, "atualizada"
    end
  end
  lista[#lista + 1] = { termo = nt, nome = nome, grupo = grupo }
  return true, "criada"
end

return R
