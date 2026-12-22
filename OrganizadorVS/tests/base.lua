-- tests/base.lua — mini framework de testes
local B = { ok = 0, falhas = {} }
local atual = "?"

function B.arquivo(nome) atual = nome end

local function repr(v)
  if type(v) == "string" then return string.format("%q", v) end
  return tostring(v)
end

function B.teste(nome, fn)
  local ok, err = xpcall(fn, debug.traceback)
  if ok then
    B.ok = B.ok + 1
  else
    B.falhas[#B.falhas + 1] = atual .. " :: " .. nome .. "\n    " .. tostring(err)
  end
end

function B.igual(obtido, esperado, msg)
  if obtido ~= esperado then
    error((msg and (msg .. ": ") or "") .. "esperado " .. repr(esperado) .. ", obtido " .. repr(obtido), 2)
  end
end

function B.perto(obtido, esperado, msg)
  if type(obtido) ~= "number" or math.abs(obtido - esperado) > 1e-6 then
    error((msg and (msg .. ": ") or "") .. "esperado ~" .. repr(esperado) .. ", obtido " .. repr(obtido), 2)
  end
end

function B.verdade(v, msg)
  if not v then error(msg or "esperava verdadeiro", 2) end
end

function B.resumo()
  for _, f in ipairs(B.falhas) do print("FALHOU: " .. f) end
  print(string.format("%d testes ok, %d falhas", B.ok, #B.falhas))
  return #B.falhas == 0
end

return B
