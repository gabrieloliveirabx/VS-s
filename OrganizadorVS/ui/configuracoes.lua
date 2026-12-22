-- ui/configuracoes.lua
-- Tela "Configurações": espaço entre músicas, artistas conhecidos, grupos
-- (nome, cor, ordem), regras e exportar/importar.

local K = require("ui.componentes")
local R = require("core.regras")
local json = require("core.json")

local M = {}

local edit = nil      -- cópia em edição
local original = nil  -- texto da configuração salva (para detectar mudanças)
local filtro = ""
local esp_texto, art_texto = nil, nil

local function copiar(v) return json.decodificar(json.codificar(v)) end

local function sincronizar_campos()
  local n = tonumber(((esp_texto or ""):gsub(",", ".")))
  if n then edit.espaco_segundos = n end
  edit.artistas_conhecidos = {}
  for a in (art_texto or ""):gmatch("[^,;]+") do
    a = R.aparar(a)
    if a ~= "" then edit.artistas_conhecidos[#edit.artistas_conhecidos + 1] = a end
  end
end

local function preparar(app)
  -- a configuração mudou fora desta tela (ex.: regra salva em Dúvidas)
  if edit and json.codificar(app.cfg) ~= original then
    sincronizar_campos()
    if json.codificar(edit) == original then edit = nil end
  end
  if not edit then
    edit = copiar(app.cfg)
    original = json.codificar(app.cfg)
    esp_texto = tostring(edit.espaco_segundos)
    art_texto = table.concat(edit.artistas_conhecidos, ", ")
  end
end

function M.alterado(app)
  if not edit then return false end
  sincronizar_campos()
  return json.codificar(edit) ~= original
end

function M.descartar(app)
  edit, original = nil, nil
end

local function opcoes_grupos()
  local l = {}
  for _, g in ipairs(edit.grupos) do l[#l + 1] = { rotulo = g.nome, cor = g.cor, id = g.id } end
  return l
end

local function cor_do_sistema(cor_atual)
  local C = require("reaper.config")
  local r, g, b = C.corParaRGB(cor_atual)
  local ok, nativa = reaper.GR_SelectColor(reaper.GetMainHwnd())
  if not ok or ok == 0 then return nil end
  r, g, b = reaper.ColorFromNative(nativa)
  return string.format("#%02X%02X%02X", r, g, b)
end

local function secao(titulo, x, y, w)
  K.texto(titulo, x, y, nil, nil, K.tema.texto, 2)
end

local function coluna_grupos(app, x, y, w, h)
  local U, t = K.U, K.tema
  secao("Geral", x, y, w)
  local yy = y + U(30)
  K.texto("Espaço entre músicas (segundos)", x, yy, nil, nil, t.texto2, 4)
  esp_texto = K.campo("cfg_esp", esp_texto, x + w - U(90), yy - U(8), U(90), U(30), { numerico = true,
    aviso = tonumber(((esp_texto or ""):gsub(",", "."))) == nil })
  yy = yy + U(40)
  K.texto("Artistas conhecidos (ignorados no título)", x, yy, nil, nil, t.texto2, 4)
  yy = yy + U(20)
  art_texto = K.campo("cfg_art", art_texto, x, yy, w, U(30), { placeholder = "Separe por vírgula. Ex.: FHOP, Isaías Saad" })
  yy = yy + U(48)

  secao("Grupos", x, yy, w)
  K.texto("A ordem aqui é a ordem das pastas na sessão.", x, yy + U(22), w, U(18), t.texto3, 4)
  if K.botao("+ Grupo", x + w - U(100), yy - U(4), U(100), U(28), "secundario") then
    local C = require("reaper.config")
    local nome = "Novo grupo"
    edit.grupos[#edit.grupos + 1] = { id = C.idDeGrupo(nome, edit.grupos), nome = nome, cor = "#828282" }
    K.rolarPara("grupos", 1e9)
  end
  local ly = yy + U(48)
  local lh = y + h - ly
  local alt = U(40)
  local total = #edit.grupos * alt
  local rol = K.rolagem("grupos", x, ly, w, lh, total)
  K.iniciarLista(x, ly, w, lh)
  local acao
  local ry = ly - rol
  local usos = {}
  for _, r in ipairs(edit.regras) do usos[r.grupo] = (usos[r.grupo] or 0) + 1 end
  for i, g in ipairs(edit.grupos) do
    if K.visivel(ry, alt, ly, lh) then
      local inteira = ry >= ly and ry + alt <= ly + lh
      -- amostra de cor (clique abre o seletor do sistema)
      K.ret(x, ry + U(5), U(28), U(28), g.cor, U(6))
      if K.dentro(x, ry + U(5), U(28), U(28)) then K.estado.mensagemDica = "Clique para mudar a cor (" .. g.cor .. ")" end
      if K.cliqueEm(x, ry + U(5), U(28), U(28)) then
        local nova = cor_do_sistema(g.cor)
        if nova then g.cor = nova end
      end
      if inteira then
        g.nome = K.campo("gnome" .. g.id, g.nome, x + U(38), ry + U(4), w - U(38) - U(112), U(30))
      else
        K.texto(g.nome, x + U(46), ry + U(4), w - U(160), U(30), t.texto, 1)
      end
      local ax = x + w - U(106)
      if K.icone("cima", ax, ry + U(5), U(28), i == 1, "Subir") then acao = { "cima", i } end
      if K.icone("baixo", ax + U(30), ry + U(5), U(28), i == #edit.grupos, "Descer") then acao = { "baixo", i } end
      if K.icone("x", ax + U(64), ry + U(5), U(28), #edit.grupos <= 1,
          string.format("Apagar grupo (%d regra%s)", usos[g.id] or 0, (usos[g.id] or 0) == 1 and "" or "s")) then
        acao = { "apagar", i }
      end
    end
    ry = ry + alt
  end
  K.fimLista()
  K.cobrir(x, ly, w, lh, ly - U(4), y + h + U(2), t.fundo)
  if acao then
    local i = acao[2]
    if acao[1] == "cima" then edit.grupos[i], edit.grupos[i - 1] = edit.grupos[i - 1], edit.grupos[i]
    elseif acao[1] == "baixo" then edit.grupos[i], edit.grupos[i + 1] = edit.grupos[i + 1], edit.grupos[i]
    elseif acao[1] == "apagar" then
      local g = edit.grupos[i]
      local n = usos[g.id] or 0
      local ok = true
      if n > 0 then
        ok = app.mb(string.format('Apagar o grupo "%s"? As %d regras deste grupo também serão apagadas.\n' ..
          "As tracks que já estão na sessão não são alteradas.", g.nome, n), 1) == 1
      end
      if ok then
        table.remove(edit.grupos, i)
        for j = #edit.regras, 1, -1 do if edit.regras[j].grupo == g.id then table.remove(edit.regras, j) end end
      end
    end
  end
end

local function coluna_regras(app, x, y, w, h)
  local U, t = K.U, K.tema
  secao("Regras", x, y, w)
  K.texto("Termo no nome do arquivo → nome final da track e grupo. O termo mais longo vence.",
    x, y + U(22), w, U(18), t.texto3, 4)
  local fy = y + U(48)
  filtro = K.campo("cfg_filtro", filtro, x, fy, w - U(130), U(30), { placeholder = "Procurar regra…" })
  if K.botao("+ Regra", x + w - U(120), fy, U(120), U(30), "secundario") then
    table.insert(edit.regras, 1, { termo = "", nome = "", grupo = edit.grupos[1].id })
    filtro = ""
    K.rolarPara("regras", 0)
  end
  -- cabeçalho
  local hy = fy + U(40)
  local cw_termo = math.floor((w - U(60)) * 0.32)
  local cw_nome = math.floor((w - U(60)) * 0.34)
  local cw_grupo = (w - U(60)) - cw_termo - cw_nome
  K.texto("Termo", x + U(2), hy, nil, nil, t.texto3, 4)
  K.texto("Nome final", x + cw_termo + U(10), hy, nil, nil, t.texto3, 4)
  K.texto("Grupo", x + cw_termo + cw_nome + U(20), hy, nil, nil, t.texto3, 4)

  local visiveis = {}
  local f = R.normalizar(filtro, { manterExtensao = true, manterBpm = true })
  for i, r in ipairs(edit.regras) do
    if f == "" or R.normalizar(r.termo .. " " .. r.nome, { manterExtensao = true, manterBpm = true }):find(f, 1, true) then
      visiveis[#visiveis + 1] = i
    end
  end
  local ly = hy + U(24)
  local lh = y + h - ly
  local alt = U(38)
  local rol = K.rolagem("regras", x, ly, w, lh, #visiveis * alt)
  K.iniciarLista(x, ly, w, lh)
  local grupos = opcoes_grupos()
  local apagar
  local ry = ly - rol
  for _, i in ipairs(visiveis) do
    local r = edit.regras[i]
    if K.visivel(ry, alt, ly, lh) then
      local inteira = ry >= ly and ry + alt <= ly + lh
      local chave = tostring(r)
      if inteira then
        r.termo = K.campo("rt" .. chave, r.termo, x, ry + U(3), cw_termo, U(30),
          { aviso = R.aparar(r.termo) == "", placeholder = "termo" })
        r.nome = K.campo("rn" .. chave, r.nome, x + cw_termo + U(10), ry + U(3), cw_nome, U(30),
          { aviso = R.aparar(r.nome) == "", placeholder = "nome" })
        local atual
        for gi, g in ipairs(grupos) do if g.id == r.grupo then atual = gi end end
        local esc = K.seletor(atual and grupos[atual].rotulo or "?", x + cw_termo + cw_nome + U(20), ry + U(3),
          cw_grupo, U(30), grupos, atual, not atual)
        if esc then r.grupo = grupos[esc].id end
        if K.icone("x", x + w - U(36), ry + U(4), U(28), false, "Apagar regra") then apagar = i end
      end
    end
    ry = ry + alt
  end
  K.fimLista()
  K.cobrir(x, ly, w, lh, ly - U(4), y + h + U(2), t.fundo)
  if #visiveis == 0 then K.texto("Nenhuma regra encontrada.", x, ly + U(10), nil, nil, t.texto3, 4) end
  if apagar then table.remove(edit.regras, apagar) end
end

function M.desenhar(app, x, y, w, h)
  local U = K.U
  preparar(app)
  local cw = math.floor(w * 0.38)
  coluna_grupos(app, x, y, cw, h)
  K.ret(x + cw + U(20), y, 1, h, K.tema.borda)
  coluna_regras(app, x + cw + U(40), y, w - cw - U(40), h)
end

function M.rodape(app, x, y, w, h)
  local U = K.U
  local alterado = M.alterado(app)
  local bh = h - U(32)
  local bx = x + w - U(150)
  if K.botao("Salvar", bx, y + U(16), U(150), bh, "primario", not alterado, "Nada para salvar.") then
    -- remove regras vazias antes de validar
    for i = #edit.regras, 1, -1 do
      local r = edit.regras[i]
      if R.aparar(r.termo) == "" and R.aparar(r.nome) == "" then table.remove(edit.regras, i) end
    end
    local ok, avisos = app.salvarConfig(edit)
    if ok then
      edit = nil
      if avisos and #avisos > 0 then app.mb("Configuração salva com avisos:\n\n" .. table.concat(avisos, "\n"))
      else K.avisar("Configuração salva.", "ok") end
    else
      app.mb("Não foi possível salvar:\n\n" .. tostring(avisos))
    end
  end
  bx = bx - U(130)
  if K.botao("Descartar", bx, y + U(16), U(120), bh, "secundario", not alterado) then edit = nil end
  bx = bx - U(130)
  if K.botao("Importar…", bx, y + U(16), U(120), bh, "secundario", false, "Carrega um arquivo .json exportado") then
    local cfg, avisos = app.C.importar()
    if cfg then
      edit = cfg
      esp_texto = tostring(edit.espaco_segundos)
      art_texto = table.concat(edit.artistas_conhecidos, ", ")
      K.avisar("Configuração importada. Confira e clique em Salvar.", "info")
      if avisos and #avisos > 0 then app.mb("Avisos da importação:\n\n" .. table.concat(avisos, "\n")) end
    elseif avisos then
      app.mb(tostring(avisos))
    end
  end
  bx = bx - U(130)
  if K.botao("Exportar", bx, y + U(16), U(120), bh, "secundario", false, "Salva a configuração atual em um arquivo") then
    local p, err = app.C.exportar(app.cfg)
    if p then
      app.mb("Configuração exportada para:\n\n" .. p .. (alterado and "\n\n(As alterações não salvas não foram incluídas.)" or ""))
    else
      app.mb("Não foi possível exportar: " .. tostring(err))
    end
  end
  bx = bx - U(160)
  if K.botao("Restaurar padrão", bx, y + U(16), U(150), bh, "fantasma") then
    if app.mb("Restaurar os grupos e regras originais? Suas regras serão substituídas ao clicar em Salvar.", 1) == 1 then
      edit = app.C.padrao()
      esp_texto = tostring(edit.espaco_segundos)
      art_texto = table.concat(edit.artistas_conhecidos, ", ")
    end
  end
  return bx
end

return M
