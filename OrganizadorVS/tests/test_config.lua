local B = require("base")
local C = require("reaper.config")
local json = require("core.json")

B.teste("padrão tem 9 grupos na ordem e 16 regras iniciais", function()
  local cfg = C.padrao()
  B.igual(#cfg.grupos, 9)
  B.igual(cfg.grupos[1].id, "click_guia")
  B.igual(cfg.grupos[9].cor, "#828282")
  B.igual(cfg.espaco_segundos, 10)
  B.igual(cfg.artistas_conhecidos[1], "FHOP")
  B.igual(cfg.regras[16].termo, "sequence fx")
  B.verdade(#cfg.regras > 16)
end)

B.teste("exportar/importar preserva tudo", function()
  local cfg = C.padrao()
  local texto = C.paraTexto(cfg)
  local volta = assert(C.deTexto(texto))
  B.igual(json.codificar(volta), json.codificar(cfg))
  B.verdade(texto:find('"versao": 1'))
end)

B.teste("validação corrige e avisa", function()
  local cfg, avisos = C.validar({
    espaco_segundos = -5,
    grupos = { { id = "a", nome = "A", cor = "vermelho" } },
    regras = { { termo = "x", nome = "X", grupo = "a" }, { termo = "y", nome = "Y", grupo = "b" }, 42 },
  })
  B.igual(cfg.espaco_segundos, 10)
  B.igual(cfg.grupos[1].cor, "#828282")
  B.igual(#cfg.regras, 1)
  B.igual(#avisos, 4)
  B.igual((C.validar({ grupos = {} })), nil)
  B.igual((C.validar({ grupos = { { id = "a" }, { id = "a" } } })), nil)
  B.igual((C.deTexto("{ruim")), nil)
end)

B.teste("id de grupo novo", function()
  local cfg = C.padrao()
  B.igual(C.idDeGrupo("Vocais", cfg.grupos), "vocais")
  B.igual(C.idDeGrupo("Bateria", cfg.grupos), "bateria_2")
end)
