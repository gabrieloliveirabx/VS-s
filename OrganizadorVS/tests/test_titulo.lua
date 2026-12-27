local B = require("base")
local T = require("core.titulo")

local art = { "FHOP" }

B.teste("exemplo da especificação", function()
  local r = T.extrair("INDESCULPAVEL FHOP - 78 Bpm - Bm - FABIO LAPA.zip", art)
  B.igual(r.titulo, "Indesculpavel")
  B.igual(r.incerto, false)
end)

B.teste("underscore vira espaço e caminho é ignorado", function()
  local r = T.extrair("/Users/x/Downloads/DEUS_DE_PROMESSAS_-_72_BPM_-_G.zip", art)
  B.igual(r.titulo, "Deus de Promessas")
end)

B.teste("não adivinha acentos e mantém caixa mista", function()
  B.igual(T.extrair("ORACAO - 70bpm.zip", art).titulo, "Oracao")
  B.igual(T.extrair("Aleluia McGregor - C#m.zip", art).titulo, "Aleluia McGregor")
  B.igual(T.extrair("ÓRGÃOS.zip", art).titulo, "Órgãos")
end)

B.teste("BPM e tom no meio ou entre parênteses", function()
  B.igual(T.extrair("Grande e Forte (78 BPM) (Bm)", art).titulo, "Grande e Forte")
  B.igual(T.extrair("Bm - 120bpm - Santo", art).titulo, "Santo")
  B.igual(T.extrair("Tom: F#m - Santo Espirito", art).titulo, "Santo Espirito")
end)

B.teste("artista conhecido com várias palavras", function()
  B.igual(T.extrair("Bondade de Deus Isaias Saad - 70 bpm", { "Isaías Saad" }).titulo, "Bondade de Deus")
end)

B.teste("palavras de ruído", function()
  B.igual(T.extrair("VS - Indesculpavel - Multitracks.zip", art).titulo, "Indesculpavel")
end)

B.teste("número da ordem na frente não é o título", function()
  B.igual(T.extrair("1 - Canção & Fé", art).titulo, "Canção & Fé")
  B.igual(T.extrair("02 - 78 BPM - Coração", art).titulo, "Coração")
  B.igual(T.extrair("7", art).titulo, "7")
end)

B.teste("vazio ou genérico é incerto", function()
  local r = T.extrair("FHOP - 78 BPM - Bm.zip", art)
  B.igual(r.incerto, true) B.igual(r.titulo, "")
  B.igual(T.extrair("120 - 78bpm", art).incerto, true)
  B.igual(T.extrair("Nova Pasta", art).incerto, true)
end)

B.teste("rótulo e pasta", function()
  B.igual(T.rotulo(3, "Indesculpavel"), "3 - Indesculpavel")
  B.igual(T.numeroDoRotulo("12 - Algo"), 12)
  B.igual(T.numeroDoRotulo("Refrão"), nil)
  B.igual(T.nomeDePasta('1 - A/B: "C"?.'), "1 - A B C")
  B.igual(T.nomeDePasta("CON"), "CON_")
end)
