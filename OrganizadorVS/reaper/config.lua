-- reaper/config.lua
-- Leitura, gravação, validação, exportação e importação da configuração.
-- Os padrões e a validação não dependem do Reaper (testáveis fora dele).

local json = require("core.json")
local R = require("core.regras")

local C = {}

C.VERSAO = 1
C.ORDEM_CHAVES = { "versao", "espaco_segundos", "artistas_conhecidos", "grupos", "regras",
  "id", "nome", "cor", "termo", "grupo" }

local GRUPOS_PADRAO = {
  { "click_guia", "Click e guia", "#F2C94C" },
  { "bateria",    "Bateria",      "#EB5757" },
  { "baixo",      "Baixo",        "#9B51E0" },
  { "guitarras",  "Guitarras",    "#F2994A" },
  { "teclados",   "Teclados",     "#2F80ED" },
  { "pads",       "Pads",         "#56CCF2" },
  { "leads",      "Leads",        "#27AE60" },
  { "metais",     "Metais",       "#D4A017" },
  { "efeitos",    "Efeitos",      "#828282" },
}

-- termo | nome final | grupo
local REGRAS_PADRAO = {
  -- iniciais
  { "click", "Click", "click_guia" },
  { "guide", "Guia", "click_guia" },
  { "drums", "Bateria", "bateria" },
  { "trap", "Trap", "bateria" },
  { "bass synth", "Baixo Synth", "baixo" },
  { "bass", "Baixo", "baixo" },
  { "eg", "Guitarra", "guitarras" },
  { "piano pad", "Piano Pad", "pads" },
  { "pad intro", "Pad Intro", "pads" },
  { "piano", "Piano", "teclados" },
  { "organ", "Órgão", "teclados" },
  { "key stranger", "Key Stranger", "teclados" },
  { "lead ataque", "Lead Ataque", "leads" },
  { "lead riff", "Lead Riff", "leads" },
  { "trompetes", "Trompetes", "metais" },
  { "sequence fx", "Sequence FX", "efeitos" },
  -- sinônimos: click e guia
  { "metronomo", "Click", "click_guia" },
  { "metronome", "Click", "click_guia" },
  { "clique", "Click", "click_guia" },
  { "guia", "Guia", "click_guia" },
  { "guias", "Guia", "click_guia" },
  { "cue", "Guia", "click_guia" },
  { "cues", "Guia", "click_guia" },
  -- bateria
  { "drum", "Bateria", "bateria" },
  { "bateria", "Bateria", "bateria" },
  { "kick", "Bumbo", "bateria" },
  { "bumbo", "Bumbo", "bateria" },
  { "bombo", "Bumbo", "bateria" },
  { "snare", "Caixa", "bateria" },
  { "caixa", "Caixa", "bateria" },
  { "hat", "Hi-hat", "bateria" },
  { "hats", "Hi-hat", "bateria" },
  { "hihat", "Hi-hat", "bateria" },
  { "hi hat", "Hi-hat", "bateria" },
  { "chimbal", "Hi-hat", "bateria" },
  { "tom", "Tom", "bateria" },
  { "toms", "Tom", "bateria" },
  { "overhead", "Overhead", "bateria" },
  { "overheads", "Overhead", "bateria" },
  { "oh", "Overhead", "bateria" },
  { "room", "Room", "bateria" },
  { "pratos", "Pratos", "bateria" },
  { "cymbals", "Pratos", "bateria" },
  { "perc", "Percussão", "bateria" },
  { "percussion", "Percussão", "bateria" },
  { "percussao", "Percussão", "bateria" },
  -- baixo
  { "baixo", "Baixo", "baixo" },
  { "synth bass", "Baixo Synth", "baixo" },
  { "baixo synth", "Baixo Synth", "baixo" },
  { "sub bass", "Sub", "baixo" },
  -- guitarras / violão
  { "gtr", "Guitarra", "guitarras" },
  { "gtrs", "Guitarra", "guitarras" },
  { "guitar", "Guitarra", "guitarras" },
  { "guitars", "Guitarra", "guitarras" },
  { "guitarra", "Guitarra", "guitarras" },
  { "guitarras", "Guitarra", "guitarras" },
  { "electric guitar", "Guitarra", "guitarras" },
  { "acoustic", "Violão", "guitarras" },
  { "acoustic guitar", "Violão", "guitarras" },
  { "ag", "Violão", "guitarras" },
  { "violao", "Violão", "guitarras" },
  { "nylon", "Violão Nylon", "guitarras" },
  -- teclados
  { "keys", "Teclado", "teclados" },
  { "teclado", "Teclado", "teclados" },
  { "teclados", "Teclado", "teclados" },
  { "orgao", "Órgão", "teclados" },
  { "hammond", "Órgão", "teclados" },
  { "rhodes", "Rhodes", "teclados" },
  { "wurli", "Wurlitzer", "teclados" },
  { "synth", "Synth", "teclados" },
  { "synths", "Synth", "teclados" },
  -- pads
  { "pad", "Pad", "pads" },
  { "pads", "Pad", "pads" },
  { "strings", "Strings", "pads" },
  { "cordas", "Cordas", "pads" },
  { "atmosfera", "Atmosfera", "pads" },
  { "ambient", "Ambiente", "pads" },
  -- leads
  { "lead", "Lead", "leads" },
  { "leads", "Lead", "leads" },
  -- metais
  { "brass", "Metais", "metais" },
  { "metais", "Metais", "metais" },
  { "horns", "Metais", "metais" },
  { "trompete", "Trompetes", "metais" },
  { "trumpet", "Trompetes", "metais" },
  { "trumpets", "Trompetes", "metais" },
  { "sax", "Sax", "metais" },
  { "trombone", "Trombone", "metais" },
  -- efeitos
  { "fx", "FX", "efeitos" },
  { "sfx", "FX", "efeitos" },
  { "efeito", "Efeitos", "efeitos" },
  { "efeitos", "Efeitos", "efeitos" },
  { "sequence", "Sequence", "efeitos" },
  { "seq", "Sequence", "efeitos" },
  { "sequencia", "Sequência", "efeitos" },
  { "riser", "Riser", "efeitos" },
  { "sweep", "Sweep", "efeitos" },
  -- Vocal, BV, coro e voz NÃO têm grupo na configuração padrão:
  -- ficam como dúvida até o usuário escolher.
}

function C.padrao()
  local cfg = {
    versao = C.VERSAO,
    espaco_segundos = 10,
    artistas_conhecidos = { "FHOP" },
    grupos = {},
    regras = {},
  }
  for _, g in ipairs(GRUPOS_PADRAO) do
    cfg.grupos[#cfg.grupos + 1] = { id = g[1], nome = g[2], cor = g[3] }
  end
  for _, r in ipairs(REGRAS_PADRAO) do
    cfg.regras[#cfg.regras + 1] = { termo = r[1], nome = r[2], grupo = r[3] }
  end
  return cfg
end

function C.corValida(cor)
  return type(cor) == "string" and cor:match("^#%x%x%x%x%x%x$") ~= nil
end

function C.corParaRGB(cor)
  if not C.corValida(cor) then return 128, 128, 128 end
  return tonumber(cor:sub(2, 3), 16), tonumber(cor:sub(4, 5), 16), tonumber(cor:sub(6, 7), 16)
end

-- Gera um id de grupo a partir do nome ("Vocais" -> "vocais").
function C.idDeGrupo(nome, grupos)
  local base = R.normalizar(nome or "", { manterExtensao = true, manterBpm = true }):gsub(" ", "_")
  if base == "" then base = "grupo" end
  local id, n = base, 2
  local existe = function(x)
    for _, g in ipairs(grupos) do if g.id == x then return true end end
    return false
  end
  while existe(id) do id = base .. "_" .. n n = n + 1 end
  return id
end

-- Valida e corrige uma configuração lida de arquivo.
-- Retorna cfg, avisos (lista) ou nil, erro.
function C.validar(cfg)
  if type(cfg) ~= "table" then return nil, "O arquivo não contém uma configuração válida." end
  local avisos = {}
  local out = { versao = C.VERSAO }
  local esp = tonumber(cfg.espaco_segundos)
  if not esp or esp < 0 or esp > 3600 then
    esp = 10
    avisos[#avisos + 1] = "Espaço entre músicas inválido; usando 10 s."
  end
  out.espaco_segundos = esp
  out.artistas_conhecidos = {}
  if type(cfg.artistas_conhecidos) == "table" then
    for _, a in ipairs(cfg.artistas_conhecidos) do
      if type(a) == "string" and R.aparar(a) ~= "" then
        out.artistas_conhecidos[#out.artistas_conhecidos + 1] = R.aparar(a)
      end
    end
  end
  if type(cfg.grupos) ~= "table" or #cfg.grupos == 0 then
    return nil, "A configuração não tem grupos."
  end
  out.grupos = {}
  local ids = {}
  for i, g in ipairs(cfg.grupos) do
    if type(g) ~= "table" or type(g.id) ~= "string" or g.id == "" then
      return nil, string.format("Grupo %d sem identificador.", i)
    end
    if ids[g.id] then return nil, string.format('Grupo "%s" repetido.', g.id) end
    ids[g.id] = true
    local nome = type(g.nome) == "string" and R.aparar(g.nome) or ""
    if nome == "" then nome = g.id end
    local cor = g.cor
    if not C.corValida(cor) then
      cor = "#828282"
      avisos[#avisos + 1] = string.format('Cor inválida no grupo "%s"; usando cinza.', nome)
    end
    out.grupos[#out.grupos + 1] = { id = g.id, nome = nome, cor = cor:upper() }
  end
  out.regras = {}
  if type(cfg.regras) == "table" then
    for i, r in ipairs(cfg.regras) do
      if type(r) == "table" and type(r.termo) == "string" and type(r.nome) == "string"
          and type(r.grupo) == "string" and R.aparar(r.termo) ~= "" and R.aparar(r.nome) ~= "" then
        if ids[r.grupo] then
          out.regras[#out.regras + 1] = { termo = R.aparar(r.termo), nome = R.aparar(r.nome), grupo = r.grupo }
        else
          avisos[#avisos + 1] = string.format('Regra "%s" ignorada: grupo "%s" não existe.', r.termo, r.grupo)
        end
      else
        avisos[#avisos + 1] = string.format("Regra %d inválida foi ignorada.", i)
      end
    end
  end
  return out, avisos
end

function C.paraTexto(cfg)
  return json.codificar(cfg, { bonito = true, ordem = C.ORDEM_CHAVES }) .. "\n"
end

function C.deTexto(texto)
  local v, err = json.decodificar(texto)
  if v == nil then return nil, "Arquivo inválido: " .. tostring(err) end
  return C.validar(v)
end

---------------------------------------------------------------------------
-- Parte que depende do Reaper

local SEP = package.config:sub(1, 1)

function C.pasta()
  return reaper.GetResourcePath() .. SEP .. "Data" .. SEP .. "OrganizadorVS"
end

function C.caminho()
  return C.pasta() .. SEP .. "config.json"
end

local function ler_arquivo(p)
  local f = io.open(p, "rb")
  if not f then return nil end
  local s = f:read("a")
  f:close()
  return s
end

local function gravar_arquivo(p, conteudo)
  local tmp = p .. ".tmp"
  local f, err = io.open(tmp, "wb")
  if not f then return false, err end
  local ok, err2 = f:write(conteudo)
  f:close()
  if not ok then os.remove(tmp) return false, err2 end
  os.remove(p)
  local ok3, err3 = os.rename(tmp, p)
  if not ok3 then return false, err3 end
  return true
end

-- Carrega a configuração (cria com os padrões se não existir).
-- Retorna cfg, avisos.
function C.carregar()
  reaper.RecursiveCreateDirectory(C.pasta(), 0)
  local texto = ler_arquivo(C.caminho())
  if not texto then
    local cfg = C.padrao()
    C.salvar(cfg)
    return cfg, {}
  end
  local cfg, avisos = C.deTexto(texto)
  if not cfg then
    -- guarda o arquivo com problema e recomeça dos padrões
    local backup = C.caminho() .. ".invalido-" .. os.date("%Y%m%d-%H%M%S")
    gravar_arquivo(backup, texto)
    cfg = C.padrao()
    C.salvar(cfg)
    return cfg, { "A configuração estava corrompida e foi restaurada. Cópia: " .. backup }
  end
  return cfg, avisos
end

function C.salvar(cfg)
  reaper.RecursiveCreateDirectory(C.pasta(), 0)
  return gravar_arquivo(C.caminho(), C.paraTexto(cfg))
end

-- Exporta para a pasta "exportados" e retorna o caminho.
function C.exportar(cfg)
  local pasta = C.pasta() .. SEP .. "exportados"
  reaper.RecursiveCreateDirectory(pasta, 0)
  local p = pasta .. SEP .. "OrganizadorVS-config-" .. os.date("%Y%m%d-%H%M%S") .. ".json"
  local ok, err = gravar_arquivo(p, C.paraTexto(cfg))
  if not ok then return nil, err end
  return p
end

-- Pede um arquivo e importa. Retorna cfg, avisos | nil, erro | nil (cancelado).
function C.importar()
  local ok, arquivo = reaper.GetUserFileNameForRead("", "Importar configuração do Organizador de VS", "json")
  if not ok or not arquivo or arquivo == "" then return nil end
  local texto = ler_arquivo(arquivo)
  if not texto then return nil, "Não foi possível ler o arquivo." end
  return C.deTexto(texto)
end

return C
