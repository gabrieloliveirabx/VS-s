-- reaper/arquivos.lua
-- Arquivos e pastas: extração de zip, listagem de áudios, cópia em partes,
-- remoção segura de pastas temporárias.

local R = require("core.regras")

local A = {}

---------------------------------------------------------------------------
-- Sistema e caminhos

function A.sistema()
  local os_ = reaper.GetOS()
  if os_:match("^Win") then return "win" end
  if os_:match("^OSX") or os_:match("^macOS") then return "mac" end
  return "outro"
end

function A.sep()
  return A.sistema() == "win" and "\\" or "/"
end

function A.juntar(...)
  local sep = A.sep()
  local partes = { ... }
  local s = partes[1] or ""
  for i = 2, #partes do
    local p = partes[i]
    if p and p ~= "" then
      if s:sub(-1) == "/" or s:sub(-1) == "\\" then s = s .. p else s = s .. sep .. p end
    end
  end
  return s
end

function A.pai(caminho)
  return (caminho:gsub("[/\\]+$", ""):match("^(.*)[/\\][^/\\]*$")) or ""
end

-- Comparação de caminhos (Windows não diferencia maiúsculas)
local function canon(p)
  p = p:gsub("\\", "/"):gsub("/+$", "")
  if A.sistema() == "win" then p = p:lower() end
  return p
end

function A.dentroDe(caminho, raiz)
  local c, r = canon(caminho), canon(raiz)
  return #r > 3 and #c > #r + 1 and c:sub(1, #r + 1) == r .. "/"
end

---------------------------------------------------------------------------
-- Filtros (puros)

function A.ignorado(nome)
  if nome == "__MACOSX" or nome:sub(1, 2) == "._" then return true end
  local l = nome:lower()
  return l == ".ds_store" or l == "thumbs.db" or l == "desktop.ini"
end

function A.ehAudio(nome)
  if A.ignorado(nome) then return false end
  local ext = nome:match("%.([%w]+)$")
  return ext ~= nil and R.EXT_AUDIO[ext:lower()] == true
end

-- Uma entrada de zip é segura se não for absoluta e não subir de pasta.
function A.entradaZipSegura(entrada)
  if type(entrada) ~= "string" or entrada == "" then return true end
  local e = entrada:gsub("\\", "/")
  if e:sub(1, 1) == "/" then return false end
  if e:match("^%a:") then return false end           -- C:\...
  for parte in e:gmatch("[^/]+") do
    if parte == ".." then return false end
    if parte:find(":", 1, true) then return false end  -- fluxos alternativos / unidade
  end
  return true
end

---------------------------------------------------------------------------
-- Execução de comandos

local function aspas_win(s)
  if s:find('"', 1, true) then error("Caminho com aspas não é suportado: " .. s) end
  return '"' .. s .. '"'
end

local function aspas_sh(s)
  return "'" .. s:gsub("'", "'\\''") .. "'"
end

A._pastaTemporaria = nil -- definida pelo script principal

-- Executa uma lista de argumentos. Retorna codigo (número), saída (texto).
function A.executar(args, timeout)
  timeout = timeout or 0
  local sis = A.sistema()
  local linha
  if sis == "win" then
    local q = {}
    for i, a in ipairs(args) do q[i] = aspas_win(a) end
    linha = table.concat(q, " ")
  else
    -- No Mac escrevemos um script de shell com cada argumento entre aspas
    -- simples: assim espaços, acentos, $, ` e aspas não causam problema.
    local q = {}
    for i, a in ipairs(args) do q[i] = aspas_sh(a) end
    local pasta = assert(A._pastaTemporaria, "pasta temporária não definida")
    reaper.RecursiveCreateDirectory(pasta, 0)
    local script = A.juntar(pasta, "cmd.sh")
    local f = assert(io.open(script, "wb"))
    f:write("#!/bin/sh\n", table.concat(q, " "), "\n")
    f:close()
    linha = '/bin/sh "' .. script .. '"'
  end
  local res = reaper.ExecProcess(linha, timeout)
  if not res then return -1, "" end
  local codigo, saida = res:match("^(%-?%d+)\r?\n(.*)$")
  return tonumber(codigo) or -1, saida or res
end

---------------------------------------------------------------------------
-- Existência e pastas

function A.existe(caminho)
  if reaper.file_exists(caminho) then return true end
  reaper.EnumerateFiles(caminho, -1)
  if reaper.EnumerateFiles(caminho, 0) or reaper.EnumerateSubdirectories(caminho, 0) then return true end
  local ok = os.rename(caminho, caminho)
  return ok and true or false
end

function A.ehPasta(caminho)
  if reaper.file_exists(caminho) then return false end
  return A.existe(caminho)
end

-- Devolve um caminho que ainda não existe: base/nome, base/nome (2), ...
function A.caminhoLivre(base, nome)
  local p = A.juntar(base, nome)
  local n = 2
  while A.existe(p) do
    p = A.juntar(base, string.format("%s (%d)", nome, n))
    n = n + 1
  end
  return p
end

function A.criarPasta(caminho)
  return reaper.RecursiveCreateDirectory(caminho, 0) > 0
end

-- Remove uma pasta e tudo dentro dela, SOMENTE se estiver dentro de 'raiz'.
function A.removerPasta(caminho, raiz)
  if not caminho or not raiz or not A.dentroDe(caminho, raiz) then return false end
  if not A.existe(caminho) then return true end
  if A.sistema() == "win" then
    A.executar({ "cmd.exe", "/C", "rmdir", "/S", "/Q", caminho }, 60000)
  else
    A.executar({ "/bin/rm", "-rf", caminho }, 60000)
  end
  return not A.existe(caminho)
end

---------------------------------------------------------------------------
-- Listagem recursiva de áudios

-- Retorna lista { {caminho=, relativo=, nome=} } ordenada por caminho relativo.
function A.listarAudios(raiz)
  local res = {}
  local function visitar(pasta, rel, nivel)
    if nivel > 20 then return end
    reaper.EnumerateFiles(pasta, -1)
    local i = 0
    while true do
      local f = reaper.EnumerateFiles(pasta, i)
      if not f then break end
      if A.ehAudio(f) then
        res[#res + 1] = { caminho = A.juntar(pasta, f), relativo = (rel == "" and f or rel .. "/" .. f), nome = f }
      end
      i = i + 1
    end
    reaper.EnumerateSubdirectories(pasta, -1)
    local j = 0
    local subs = {}
    while true do
      local d = reaper.EnumerateSubdirectories(pasta, j)
      if not d then break end
      if not A.ignorado(d) then subs[#subs + 1] = d end
      j = j + 1
    end
    for _, d in ipairs(subs) do
      visitar(A.juntar(pasta, d), rel == "" and d or rel .. "/" .. d, nivel + 1)
    end
  end
  visitar(raiz, "", 0)
  table.sort(res, function(a, b) return a.relativo:lower() < b.relativo:lower() end)
  return res
end

---------------------------------------------------------------------------
-- Zip

function A.ferramentaZip()
  local sis = A.sistema()
  if sis == "win" then
    local raiz = os.getenv("SystemRoot") or "C:\\Windows"
    local tar = raiz .. "\\System32\\tar.exe"
    if reaper.file_exists(tar) then return { tipo = "tar", exe = tar } end
    return nil, "Não encontrei o tar.exe do Windows (Windows 10 ou mais recente). " ..
      "Extraia o zip manualmente e solte a pasta na janela."
  elseif sis == "mac" then
    return { tipo = "mac" }
  end
  if reaper.file_exists("/usr/bin/unzip") then return { tipo = "unzip" } end
  return nil, "Sistema não suportado para extrair zip. Extraia manualmente e solte a pasta."
end

-- Lista as entradas do zip. Retorna lista ou nil, erro.
function A.listarZip(zip)
  local ferr, err = A.ferramentaZip()
  if not ferr then return nil, err end
  local codigo, saida
  if ferr.tipo == "tar" then
    codigo, saida = A.executar({ ferr.exe, "-tf", zip }, 0)
  else
    codigo, saida = A.executar({ "/usr/bin/unzip", "-Z1", zip }, 0)
  end
  if codigo ~= 0 then return nil, "Não consegui ler o zip (arquivo corrompido ou incompleto?)." end
  local entradas = {}
  for linha in saida:gmatch("[^\r\n]+") do entradas[#entradas + 1] = linha end
  return entradas
end

-- Extrai o zip em 'destino' (que deve estar vazia) após checar as entradas.
function A.extrairZip(zip, destino)
  local entradas, err = A.listarZip(zip)
  if not entradas then return false, err end
  for _, e in ipairs(entradas) do
    if not A.entradaZipSegura(e) then
      return false, "O zip contém caminhos que apontam para fora da pasta (" .. e .. "). Por segurança, foi recusado."
    end
  end
  if not A.criarPasta(destino) then return false, "Não consegui criar a pasta temporária." end
  local ferr = A.ferramentaZip()
  local codigo
  if ferr.tipo == "tar" then
    codigo = A.executar({ ferr.exe, "-xf", zip, "-C", destino }, 0)
  elseif ferr.tipo == "mac" then
    codigo = A.executar({ "/usr/bin/ditto", "-x", "-k", zip, destino }, 0)
    if codigo ~= 0 then
      codigo = A.executar({ "/usr/bin/unzip", "-qq", "-o", zip, "-d", destino }, 0)
    end
  else
    codigo = A.executar({ "/usr/bin/unzip", "-qq", "-o", zip, "-d", destino }, 0)
  end
  if codigo ~= 0 then return false, "Falha ao extrair o zip." end
  return true
end

---------------------------------------------------------------------------
-- Áudio

-- Duração em segundos (nil se o Reaper não conseguir ler).
function A.duracao(caminho)
  local src = reaper.PCM_Source_CreateFromFile(caminho)
  if not src then return nil end
  local tipo = reaper.GetMediaSourceType(src)
  local len, emQN = reaper.GetMediaSourceLength(src)
  reaper.PCM_Source_Destroy(src)
  if not tipo or tipo == "" or tipo == "EMPTY" or emQN or not len or len <= 0 then return nil end
  return len
end

---------------------------------------------------------------------------
-- Cópia em partes (para não travar a interface)

local BLOCO = 4 * 1024 * 1024

-- Cria um copiador. copiador:passo(ate) copia até o instante 'ate'
-- (reaper.time_precise). Retorna "ok" quando termina, nil enquanto copia,
-- ou "erro", mensagem.
function A.copiador(origem, destino)
  local c = { origem = origem, destino = destino, copiados = 0, total = 0 }
  function c:abrir()
    if A.existe(self.destino) then return false, "O arquivo de destino já existe: " .. self.destino end
    self.fin = io.open(self.origem, "rb")
    if not self.fin then return false, "Não consegui abrir " .. self.origem end
    self.total = self.fin:seek("end") or 0
    self.fin:seek("set", 0)
    self.fout = io.open(self.destino, "wb")
    if not self.fout then
      self.fin:close()
      return false, "Não consegui criar " .. self.destino .. " (sem permissão ou disco cheio?)"
    end
    return true
  end
  function c:fechar()
    if self.fin then self.fin:close() self.fin = nil end
    if self.fout then self.fout:close() self.fout = nil end
  end
  function c:passo(ate)
    if not self.fin then
      local ok, err = self:abrir()
      if not ok then return "erro", err end
    end
    repeat
      local bloco = self.fin:read(BLOCO)
      if not bloco then
        self:fechar()
        if self.copiados ~= self.total then return "erro", "Cópia incompleta de " .. self.origem end
        return "ok"
      end
      local ok, err = self.fout:write(bloco)
      if not ok then
        self:fechar()
        return "erro", "Erro ao gravar " .. self.destino .. ": " .. tostring(err)
      end
      self.copiados = self.copiados + #bloco
    until reaper.time_precise() >= ate
    return nil
  end
  return c
end

-- Nome de destino sem colisão dentro de uma pasta (achatando subpastas).
function A.nomesDestino(lista)
  local usados = {}
  local out = {}
  for i, it in ipairs(lista) do
    local nome = it.nome
    local base, ext = nome:match("^(.*)(%.[^%.]+)$")
    base, ext = base or nome, ext or ""
    local cand, n = nome, 2
    while usados[cand:lower()] do
      cand = string.format("%s (%d)%s", base, n, ext)
      n = n + 1
    end
    usados[cand:lower()] = true
    out[i] = cand
  end
  return out
end

return A
