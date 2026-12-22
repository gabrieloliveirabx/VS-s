-- tests/run.lua
-- Executa todos os testes fora do Reaper:
--   lua tests/run.lua            (a partir da pasta OrganizadorVS)
local dir = (arg and arg[0] or ""):match("^(.*)[/\\]tests[/\\]run%.lua$") or "."
package.path = dir .. "/?.lua;" .. dir .. "/tests/?.lua;" .. package.path

local T = require("base")
local arquivos = {
  "test_json", "test_regras", "test_titulo", "test_planejador",
  "test_config", "test_arquivos", "test_sessao",
}
for _, a in ipairs(arquivos) do
  T.arquivo(a)
  require(a)
end
os.exit(T.resumo() and 0 or 1)
