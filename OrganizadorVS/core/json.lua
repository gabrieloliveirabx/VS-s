-- core/json.lua
-- Codificador/decodificador JSON em Lua puro (sem dependências).
-- Strings são tratadas como UTF-8.

local json = {}

-- Marca uma tabela como objeto (útil para objetos vazios: {} viraria []).
local OBJ_MT = { __jsontype = "object" }
function json.objeto(t)
  return setmetatable(t or {}, OBJ_MT)
end

local function eh_array(t)
  local mt = getmetatable(t)
  if mt and mt.__jsontype == "object" then return false end
  local n = 0
  for k in pairs(t) do
    if type(k) ~= "number" or k < 1 or math.floor(k) ~= k then return false end
    n = n + 1
  end
  for i = 1, n do
    if t[i] == nil then return false end
  end
  return true
end

local escapes = {
  ['"'] = '\\"', ['\\'] = '\\\\', ['\b'] = '\\b', ['\f'] = '\\f',
  ['\n'] = '\\n', ['\r'] = '\\r', ['\t'] = '\\t',
}

local function codificar_string(s)
  return '"' .. s:gsub('[%c"\\]', function(c)
    return escapes[c] or string.format("\\u%04x", c:byte())
  end) .. '"'
end

local function codificar_numero(n)
  if n ~= n or n == math.huge or n == -math.huge then
    error("json: número inválido")
  end
  if math.type and math.type(n) == "integer" then
    return tostring(n)
  end
  if n == math.floor(n) and math.abs(n) < 1e15 then
    return string.format("%d", n)
  end
  local s = string.format("%.14g", n)
  return s
end

local function chaves_ordenadas(t, ordem)
  local ks = {}
  for k in pairs(t) do
    if type(k) ~= "string" then error("json: chave de objeto não é string") end
    ks[#ks + 1] = k
  end
  local pos = {}
  if ordem then for i, k in ipairs(ordem) do pos[k] = i end end
  table.sort(ks, function(a, b)
    local pa, pb = pos[a], pos[b]
    if pa and pb then return pa < pb end
    if pa then return true end
    if pb then return false end
    return a < b
  end)
  return ks
end

local function codificar(v, bonito, nivel, ordem, visitados)
  local tv = type(v)
  if v == nil or v == json.null then return "null" end
  if tv == "boolean" then return tostring(v) end
  if tv == "number" then return codificar_numero(v) end
  if tv == "string" then return codificar_string(v) end
  if tv ~= "table" then error("json: tipo não suportado: " .. tv) end
  if visitados[v] then error("json: referência circular") end
  visitados[v] = true
  local nl = bonito and "\n" or ""
  local ind = bonito and string.rep("  ", nivel + 1) or ""
  local ind_fim = bonito and string.rep("  ", nivel) or ""
  local sep = bonito and ": " or ":"
  local partes = {}
  local res
  if eh_array(v) then
    if #v == 0 then visitados[v] = nil return "[]" end
    -- arrays de valores simples ficam em uma linha
    local simples = true
    for _, x in ipairs(v) do if type(x) == "table" then simples = false break end end
    for i, x in ipairs(v) do partes[i] = codificar(x, bonito, nivel + 1, ordem, visitados) end
    if simples then
      res = "[" .. table.concat(partes, bonito and ", " or ",") .. "]"
    else
      res = "[" .. nl .. ind .. table.concat(partes, "," .. nl .. ind) .. nl .. ind_fim .. "]"
    end
  else
    local ks = chaves_ordenadas(v, ordem)
    if #ks == 0 then visitados[v] = nil return "{}" end
    for i, k in ipairs(ks) do
      partes[i] = codificar_string(k) .. sep .. codificar(v[k], bonito, nivel + 1, ordem, visitados)
    end
    res = "{" .. nl .. ind .. table.concat(partes, "," .. nl .. ind) .. nl .. ind_fim .. "}"
  end
  visitados[v] = nil
  return res
end

-- opcoes: { bonito = true, ordem = {"chave1","chave2",...} }
function json.codificar(v, opcoes)
  opcoes = opcoes or {}
  return codificar(v, opcoes.bonito, 0, opcoes.ordem, {})
end

json.null = setmetatable({}, { __tostring = function() return "null" end })

---------------------------------------------------------------------------
-- Decodificação

local function erro(s, i, msg)
  local linha = 1
  for _ in s:sub(1, i):gmatch("\n") do linha = linha + 1 end
  error(string.format("json: %s (linha %d)", msg, linha), 0)
end

local function pular(s, i)
  local _, f = s:find("^[ \t\r\n]*", i)
  return f + 1
end

local function utf8_de(cp)
  if cp < 0x80 then return string.char(cp) end
  if cp < 0x800 then
    return string.char(0xC0 | (cp >> 6), 0x80 | (cp & 0x3F))
  end
  if cp < 0x10000 then
    return string.char(0xE0 | (cp >> 12), 0x80 | ((cp >> 6) & 0x3F), 0x80 | (cp & 0x3F))
  end
  return string.char(0xF0 | (cp >> 18), 0x80 | ((cp >> 12) & 0x3F),
    0x80 | ((cp >> 6) & 0x3F), 0x80 | (cp & 0x3F))
end

local decodificar_valor

local function decodificar_string(s, i)
  -- s:sub(i,i) == '"'
  local partes = {}
  local j = i + 1
  while true do
    local c = s:sub(j, j)
    if c == "" then erro(s, j, "string não terminada") end
    if c == '"' then return table.concat(partes), j + 1 end
    if c == "\\" then
      local e = s:sub(j + 1, j + 1)
      local mapa = { ['"'] = '"', ['\\'] = '\\', ['/'] = '/', b = '\b', f = '\f', n = '\n', r = '\r', t = '\t' }
      if mapa[e] then
        partes[#partes + 1] = mapa[e]
        j = j + 2
      elseif e == "u" then
        local hex = s:sub(j + 2, j + 5)
        if not hex:match("^%x%x%x%x$") then erro(s, j, "escape \\u inválido") end
        local cp = tonumber(hex, 16)
        j = j + 6
        if cp >= 0xD800 and cp <= 0xDBFF then
          local hex2 = s:match("^\\u(%x%x%x%x)", j)
          if hex2 then
            local lo = tonumber(hex2, 16)
            if lo >= 0xDC00 and lo <= 0xDFFF then
              cp = 0x10000 + ((cp - 0xD800) << 10) + (lo - 0xDC00)
              j = j + 6
            end
          end
        end
        partes[#partes + 1] = utf8_de(cp)
      else
        erro(s, j, "escape inválido")
      end
    else
      local f = s:find('["\\]', j)
      if not f then erro(s, j, "string não terminada") end
      local trecho = s:sub(j, f - 1)
      if trecho:find("[%z\1-\31]") then erro(s, j, "caractere de controle na string") end
      partes[#partes + 1] = trecho
      j = f
    end
  end
end

local function decodificar_numero(s, i)
  local num = s:match("^-?%d+%.?%d*[eE]?[-+]?%d*", i)
  if not num or num == "" or num == "-" then erro(s, i, "número inválido") end
  local n = tonumber(num)
  if not n then erro(s, i, "número inválido") end
  if math.tointeger and n == math.floor(n) and not num:find("[%.eE]") then
    n = math.tointeger(n) or n
  end
  return n, i + #num
end

function decodificar_valor(s, i)
  i = pular(s, i)
  local c = s:sub(i, i)
  if c == "{" then
    local obj = json.objeto({})
    i = pular(s, i + 1)
    if s:sub(i, i) == "}" then return obj, i + 1 end
    while true do
      i = pular(s, i)
      if s:sub(i, i) ~= '"' then erro(s, i, "esperava chave") end
      local k
      k, i = decodificar_string(s, i)
      i = pular(s, i)
      if s:sub(i, i) ~= ":" then erro(s, i, "esperava ':'") end
      local v
      v, i = decodificar_valor(s, i + 1)
      if v == json.null then v = nil end
      obj[k] = v
      i = pular(s, i)
      local d = s:sub(i, i)
      if d == "}" then return obj, i + 1 end
      if d ~= "," then erro(s, i, "esperava ',' ou '}'") end
      i = i + 1
    end
  elseif c == "[" then
    local arr = {}
    i = pular(s, i + 1)
    if s:sub(i, i) == "]" then return arr, i + 1 end
    while true do
      local v
      v, i = decodificar_valor(s, i)
      arr[#arr + 1] = v
      i = pular(s, i)
      local d = s:sub(i, i)
      if d == "]" then return arr, i + 1 end
      if d ~= "," then erro(s, i, "esperava ',' ou ']'") end
      i = i + 1
    end
  elseif c == '"' then
    return decodificar_string(s, i)
  elseif c == "-" or c:match("%d") then
    return decodificar_numero(s, i)
  elseif s:sub(i, i + 3) == "true" then
    return true, i + 4
  elseif s:sub(i, i + 4) == "false" then
    return false, i + 5
  elseif s:sub(i, i + 3) == "null" then
    return json.null, i + 4
  end
  erro(s, i, "valor inesperado")
end

-- Retorna valor (ou nil, mensagem de erro). Nunca lança erro.
function json.decodificar(s)
  if type(s) ~= "string" then return nil, "json: entrada não é texto" end
  -- remove BOM UTF-8
  if s:sub(1, 3) == "\239\187\191" then s = s:sub(4) end
  local ok, v, i = pcall(decodificar_valor, s, 1)
  if not ok then return nil, v end
  i = pular(s, i)
  if i <= #s then return nil, "json: conteúdo extra após o valor" end
  if v == json.null then v = nil end
  return v
end

return json
