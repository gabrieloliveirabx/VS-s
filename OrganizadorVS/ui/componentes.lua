-- ui/componentes.lua
-- Componentes de interface em gfx (modo imediato): texto, botões, campos,
-- caixas de seleção, menus, abas, barra de progresso e listas com rolagem.

local K = {}

---------------------------------------------------------------------------
-- Tema (escuro, cantos arredondados, cor de destaque azul)

K.tema = {
  fundo = "#111318", painel = "#1A1D24", painel2 = "#222632", borda = "#2D3240",
  texto = "#E8EAED", texto2 = "#9AA0AB", texto3 = "#6B7280",
  destaque = "#3B82F6", destaque2 = "#2563EB", sucesso = "#27AE60",
  alerta = "#F2C94C", erro = "#EB5757", campo = "#0D0F14",
}

K.escala = 1
K.estado = {
  mx = 0, my = 0, cap = 0, capAnterior = 0, clicou = false, soltou = false,
  roda = 0, chars = {}, foco = nil, cursor = 0, quente = nil, ativo = nil,
  duploClique = false, ultimoClique = 0, mensagemDica = nil,
}

local function hex(c)
  return tonumber(c:sub(2, 3), 16) / 255, tonumber(c:sub(4, 5), 16) / 255, tonumber(c:sub(6, 7), 16) / 255
end

function K.cor(c, a)
  local r, g, b = hex(c)
  gfx.set(r, g, b, a or 1)
end

function K.U(v) return math.floor(v * K.escala + 0.5) end
local U = K.U

local FONTE = "Arial"

function K.iniciarFontes()
  local os_ = reaper.GetOS()
  if os_:match("OSX") or os_:match("macOS") then FONTE = "Helvetica Neue" else FONTE = "Segoe UI" end
  gfx.setfont(1, FONTE, U(15))
  gfx.setfont(2, FONTE, U(15), string.byte("b"))
  gfx.setfont(3, FONTE, U(21), string.byte("b"))
  gfx.setfont(4, FONTE, U(13))
  gfx.setfont(5, FONTE, U(28))
  gfx.setfont(1)
end

function K.fonte(n) gfx.setfont(n or 1) end

---------------------------------------------------------------------------
-- Entrada

function K.lerEntrada()
  local e = K.estado
  e.capAnterior = e.cap
  e.mx, e.my, e.cap = gfx.mouse_x, gfx.mouse_y, gfx.mouse_cap
  e.clicou = (e.cap & 1 == 1) and (e.capAnterior & 1 == 0)
  e.soltou = (e.cap & 1 == 0) and (e.capAnterior & 1 == 1)
  e.duploClique = false
  if e.clicou then
    local agora = reaper.time_precise()
    if agora - e.ultimoClique < 0.35 then e.duploClique = true end
    e.ultimoClique = agora
  end
  e.roda = gfx.mouse_wheel
  gfx.mouse_wheel = 0
  e.chars = {}
  e.fechou = false
  while true do
    local c = gfx.getchar()
    if c == -1 then e.fechou = true break end
    if c == 0 then break end
    e.chars[#e.chars + 1] = c
  end
  e.cliqueConsumido = false
  e.mensagemDica = nil
end

function K.dentro(x, y, w, h)
  local e = K.estado
  return e.mx >= x and e.mx < x + w and e.my >= y and e.my < y + h
end

-- Clique dentro do retângulo (consumido por um só componente por quadro).
function K.cliqueEm(x, y, w, h)
  local e = K.estado
  if e.clicou and not e.cliqueConsumido and K.dentro(x, y, w, h) then
    e.cliqueConsumido = true
    return true
  end
  return false
end

---------------------------------------------------------------------------
-- Desenho básico

function K.ret(x, y, w, h, cor, raio, a)
  K.cor(cor, a)
  raio = raio or 0
  if raio <= 0 or w < 2 * raio or h < 2 * raio then
    gfx.rect(x, y, w, h, 1)
    return
  end
  gfx.rect(x + raio, y, w - 2 * raio, h, 1)
  gfx.rect(x, y + raio, raio, h - 2 * raio, 1)
  gfx.rect(x + w - raio, y + raio, raio, h - 2 * raio, 1)
  gfx.circle(x + raio, y + raio, raio, 1, 1)
  gfx.circle(x + w - raio - 1, y + raio, raio, 1, 1)
  gfx.circle(x + raio, y + h - raio - 1, raio, 1, 1)
  gfx.circle(x + w - raio - 1, y + h - raio - 1, raio, 1, 1)
end

function K.contorno(x, y, w, h, cor, raio, a)
  K.cor(cor, a)
  if raio and raio > 0 then gfx.roundrect(x, y, w - 1, h - 1, raio, 1)
  else gfx.rect(x, y, w, h, 0) end
end

-- flags: 0 esquerda, 1 centro, 2 direita; vertical sempre centralizado.
function K.texto(s, x, y, w, h, cor, fonte, alinh)
  K.fonte(fonte or 1)
  K.cor(cor or K.tema.texto)
  s = tostring(s)
  if w and h then
    -- corta com reticências se não couber
    local tw = gfx.measurestr(s)
    if tw > w then
      local r = s
      while #r > 0 and gfx.measurestr(r .. "…") > w do
        r = r:gsub("[%z\1-\127\194-\244][\128-\191]*$", "")
      end
      s = r .. "…"
    end
    gfx.x, gfx.y = x, y
    local f = 4
    if alinh == 1 then f = f | 1 elseif alinh == 2 then f = f | 2 end
    gfx.drawstr(s, f, x + w, y + h)
  else
    gfx.x, gfx.y = x, y
    gfx.drawstr(s)
  end
end

function K.medir(s, fonte)
  K.fonte(fonte or 1)
  return gfx.measurestr(tostring(s))
end

-- Texto com quebra de linha dentro da largura w. Retorna altura usada.
function K.paragrafo(s, x, y, w, cor, fonte)
  K.fonte(fonte or 1)
  K.cor(cor or K.tema.texto2)
  local linha, yy = "", y
  local lh = gfx.texth + U(3)
  for palavra in tostring(s):gmatch("%S+") do
    local teste = linha == "" and palavra or (linha .. " " .. palavra)
    if gfx.measurestr(teste) > w and linha ~= "" then
      gfx.x, gfx.y = x, yy
      gfx.drawstr(linha)
      yy = yy + lh
      linha = palavra
    else
      linha = teste
    end
  end
  if linha ~= "" then gfx.x, gfx.y = x, yy gfx.drawstr(linha) yy = yy + lh end
  return yy - y
end

---------------------------------------------------------------------------
-- Botões

-- estilo: "primario" | "secundario" | "perigo" | "fantasma"
function K.botao(rotulo, x, y, w, h, estilo, desativado, dica)
  estilo = estilo or "secundario"
  local t = K.tema
  local sobre = not desativado and K.dentro(x, y, w, h)
  local fundo, cor_txt, borda
  if estilo == "primario" then
    fundo, cor_txt = sobre and t.destaque2 or t.destaque, "#FFFFFF"
  elseif estilo == "perigo" then
    fundo, cor_txt = sobre and "#3A1F24" or t.painel2, t.erro
  elseif estilo == "fantasma" then
    fundo, cor_txt = sobre and t.painel2 or nil, t.texto2
  else
    fundo, cor_txt, borda = sobre and "#2B3040" or t.painel2, t.texto, t.borda
  end
  if desativado then fundo, cor_txt, borda = t.painel, t.texto3, t.borda end
  if fundo then K.ret(x, y, w, h, fundo, U(6)) end
  if borda then K.contorno(x, y, w, h, borda, U(6)) end
  K.texto(rotulo, x + U(6), y, w - U(12), h, cor_txt, estilo == "primario" and 2 or 1, 1)
  if sobre and dica then K.estado.mensagemDica = dica end
  if desativado then
    if K.dentro(x, y, w, h) and dica then K.estado.mensagemDica = dica end
    return false
  end
  return K.cliqueEm(x, y, w, h)
end

-- Botão pequeno com símbolo desenhado (seta cima/baixo, x, +).
function K.icone(tipo, x, y, s, desativado, dica)
  local t = K.tema
  local sobre = not desativado and K.dentro(x, y, s, s)
  if sobre then K.ret(x, y, s, s, t.painel2, U(5)) end
  if sobre and dica then K.estado.mensagemDica = dica end
  K.cor(desativado and t.texto3 or (tipo == "x" and sobre and t.erro or t.texto2))
  local cx, cy, r = x + s / 2, y + s / 2, s * 0.22
  if tipo == "cima" then
    gfx.triangle(cx - r, cy + r * 0.6, cx + r, cy + r * 0.6, cx, cy - r * 0.8)
  elseif tipo == "baixo" then
    gfx.triangle(cx - r, cy - r * 0.6, cx + r, cy - r * 0.6, cx, cy + r * 0.8)
  elseif tipo == "x" then
    gfx.line(cx - r, cy - r, cx + r, cy + r, 1)
    gfx.line(cx - r, cy + r, cx + r, cy - r, 1)
    gfx.line(cx - r + 1, cy - r, cx + r + 1, cy + r, 1)
    gfx.line(cx - r + 1, cy + r, cx + r + 1, cy - r, 1)
  elseif tipo == "mais" then
    gfx.rect(cx - r, cy - 1, 2 * r, 2, 1)
    gfx.rect(cx - 1, cy - r, 2, 2 * r, 1)
  end
  if desativado then return false end
  return K.cliqueEm(x, y, s, s)
end

---------------------------------------------------------------------------
-- Campo de texto (uma linha)

local function utf8_de(cp)
  if cp < 0x80 then return string.char(cp) end
  if cp < 0x800 then return string.char(0xC0 | (cp >> 6), 0x80 | (cp & 0x3F)) end
  if cp < 0x10000 then
    return string.char(0xE0 | (cp >> 12), 0x80 | ((cp >> 6) & 0x3F), 0x80 | (cp & 0x3F))
  end
  return string.char(0xF0 | (cp >> 18), 0x80 | ((cp >> 12) & 0x3F), 0x80 | ((cp >> 6) & 0x3F), 0x80 | (cp & 0x3F))
end

local function chars_de(s)
  local t = {}
  for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do t[#t + 1] = ch end
  return t
end

local TECLA = {
  esquerda = 0x6C656674, direita = 0x72676874, inicio = 0x686F6D65, fim = 0x656E64,
  del = 0x64656C,
}

-- Retorna: novo valor, terminou (Enter ou perdeu o foco)
-- opcoes: { placeholder=, aviso=true (borda amarela), numerico=true, fonte= }
function K.campo(id, valor, x, y, w, h, opcoes)
  opcoes = opcoes or {}
  local e, t = K.estado, K.tema
  valor = valor or ""
  local focado = e.foco == id
  local terminou = false
  if K.cliqueEm(x, y, w, h) then
    if not focado then
      e.foco = id
      focado = true
      e.cursor = #chars_de(valor)
    end
  elseif focado and e.clicou and not K.dentro(x, y, w, h) then
    e.foco = nil
    focado = false
    terminou = true
  end
  if focado then
    local cs = chars_de(valor)
    if e.cursor > #cs then e.cursor = #cs end
    for _, c in ipairs(e.chars) do
      if c == 13 or c == 9 then
        e.foco = nil
        terminou = true
        break
      elseif c == 27 then
        e.foco = nil
        terminou = true
        break
      elseif c == 8 then
        if e.cursor > 0 then table.remove(cs, e.cursor) e.cursor = e.cursor - 1 end
      elseif c == TECLA.del then
        if e.cursor < #cs then table.remove(cs, e.cursor + 1) end
      elseif c == TECLA.esquerda then
        e.cursor = math.max(0, e.cursor - 1)
      elseif c == TECLA.direita then
        e.cursor = math.min(#cs, e.cursor + 1)
      elseif c == TECLA.inicio then
        e.cursor = 0
      elseif c == TECLA.fim then
        e.cursor = #cs
      elseif c == 22 and reaper.CF_GetClipboard then -- Ctrl/Cmd+V (só com SWS)
        local clip = reaper.CF_GetClipboard(""):gsub("[\r\n]", " ")
        for _, ch in ipairs(chars_de(clip)) do
          table.insert(cs, e.cursor + 1, ch)
          e.cursor = e.cursor + 1
        end
      elseif c == 21 then -- Ctrl/Cmd+U: limpa
        cs = {}
        e.cursor = 0
      else
        local cp
        if c >= 32 and c < 256 and c ~= 127 then cp = c
        elseif c >= 0x75000000 and c < 0x76000000 then cp = c - 0x75000000 end
        if cp and (not opcoes.numerico or (cp >= 48 and cp <= 57) or cp == 46 or cp == 44) then
          table.insert(cs, e.cursor + 1, utf8_de(cp))
          e.cursor = e.cursor + 1
        end
      end
    end
    e.chars = {}
    valor = table.concat(cs)
  end
  -- desenho
  local borda = focado and t.destaque or (opcoes.aviso and t.alerta or t.borda)
  K.ret(x, y, w, h, t.campo, U(6))
  K.contorno(x, y, w, h, borda, U(6))
  local fonte = opcoes.fonte or 1
  local px = x + U(8)
  local area = w - U(16)
  if valor == "" and not focado and opcoes.placeholder then
    K.texto(opcoes.placeholder, px, y, area, h, t.texto3, fonte)
  else
    K.fonte(fonte)
    local cs = chars_de(valor)
    local ini = 1
    local fim_cursor = focado and math.min(e.cursor, #cs) or 0
    -- se o texto antes do cursor não cabe, esconde o começo
    while focado and ini <= fim_cursor and gfx.measurestr(table.concat(cs, "", ini, fim_cursor)) > area do
      ini = ini + 1
    end
    local visivel = table.concat(cs, "", ini)
    local larg_antes = focado and gfx.measurestr(table.concat(cs, "", ini, fim_cursor)) or 0
    local desloc = 0
    K.texto(visivel, px, y, area, h, t.texto, fonte)
    if focado and (reaper.time_precise() % 1) < 0.55 then
      K.cor(t.texto)
      local cx = px + larg_antes - desloc
      gfx.rect(cx, y + U(6), U(1) < 1 and 1 or U(1), h - U(12), 1)
    end
  end
  return valor, terminou
end

---------------------------------------------------------------------------
-- Caixa de seleção

function K.caixa(marcado, rotulo, x, y, dica)
  local t = K.tema
  local s = U(16)
  local w = s + U(8) + K.medir(rotulo, 4)
  local sobre = K.dentro(x, y - U(2), w, s + U(4))
  K.ret(x, y, s, s, marcado and t.destaque or t.campo, U(4))
  if not marcado then K.contorno(x, y, s, s, sobre and t.texto2 or t.borda, U(4)) end
  if marcado then
    K.cor("#FFFFFF")
    gfx.line(x + s * 0.25, y + s * 0.52, x + s * 0.43, y + s * 0.7, 1)
    gfx.line(x + s * 0.43, y + s * 0.7, x + s * 0.76, y + s * 0.3, 1)
    gfx.line(x + s * 0.25, y + s * 0.52 + 1, x + s * 0.43, y + s * 0.7 + 1, 1)
    gfx.line(x + s * 0.43, y + s * 0.7 + 1, x + s * 0.76, y + s * 0.3 + 1, 1)
  end
  K.texto(rotulo, x + s + U(8), y - U(1), w, s + U(2), t.texto2, 4)
  if sobre and dica then K.estado.mensagemDica = dica end
  if K.cliqueEm(x, y - U(2), w, s + U(4)) then return not marcado, true end
  return marcado, false
end

---------------------------------------------------------------------------
-- Seletor (menu nativo do gfx)

-- opcoes: lista de { rotulo=, cor= (opcional) }. Retorna índice escolhido ou nil.
function K.seletor(rotulo, x, y, w, h, opcoes, atual, aviso)
  local t = K.tema
  local sobre = K.dentro(x, y, w, h)
  K.ret(x, y, w, h, sobre and t.painel2 or t.campo, U(6))
  K.contorno(x, y, w, h, aviso and t.alerta or t.borda, U(6))
  local px = x + U(8)
  if atual and opcoes[atual] and opcoes[atual].cor then
    K.ret(px, y + h / 2 - U(5), U(10), U(10), opcoes[atual].cor, U(3))
    px = px + U(16)
  end
  K.texto(rotulo, px, y, w - (px - x) - U(24), h, rotulo == "" and t.texto3 or t.texto, 1)
  K.cor(t.texto2)
  local cx, cy = x + w - U(13), y + h / 2
  gfx.triangle(cx - U(4), cy - U(2), cx + U(4), cy - U(2), cx, cy + U(3))
  if K.cliqueEm(x, y, w, h) then
    local itens = {}
    for i, o in ipairs(opcoes) do
      local r = o.rotulo:gsub("|", "/")
      if r:match("^[#!<>]") then r = " " .. r end
      itens[i] = (i == atual and "!" or "") .. r
    end
    gfx.x, gfx.y = x, y + h
    local escolha = gfx.showmenu(table.concat(itens, "|"))
    if escolha and escolha > 0 then return escolha end
  end
  return nil
end

---------------------------------------------------------------------------
-- Abas

function K.abas(lista, atual, x, y, h)
  local t = K.tema
  local px = x
  local escolhida = nil
  for i, rot in ipairs(lista) do
    local w = K.medir(rot.texto, 2) + U(28) + (rot.contador and rot.contador > 0 and U(28) or 0)
    local sel = i == atual
    local sobre = K.dentro(px, y, w, h)
    if sel then
      K.ret(px, y + h - U(3), w, U(3), t.destaque)
    end
    K.texto(rot.texto, px + U(14), y, w - U(14), h - U(2), sel and t.texto or (sobre and t.texto or t.texto2), 2)
    if rot.contador and rot.contador > 0 then
      local tw = K.medir(rot.texto, 2)
      local bx = px + U(14) + tw + U(8)
      local bw = math.max(U(20), K.medir(tostring(rot.contador), 4) + U(10))
      K.ret(bx, y + h / 2 - U(10), bw, U(20), t.alerta, U(10))
      K.texto(tostring(rot.contador), bx, y + h / 2 - U(10), bw, U(20), "#1A1D24", 4, 1)
    end
    if K.cliqueEm(px, y, w, h) then escolhida = i end
    px = px + w + U(4)
  end
  return escolhida
end

---------------------------------------------------------------------------
-- Barra de progresso

function K.progresso(x, y, w, h, frac, cor)
  local t = K.tema
  K.ret(x, y, w, h, t.painel2, h / 2)
  frac = math.max(0, math.min(1, frac or 0))
  if frac > 0 then K.ret(x, y, math.max(h, w * frac), h, cor or t.destaque, h / 2) end
end

---------------------------------------------------------------------------
-- Rolagem de listas

K.rolagens = {}

-- Retorna deslocamento atual (pixels) para a área; trata a roda do mouse.
function K.rolagem(id, x, y, w, h, alturaConteudo)
  local r = K.rolagens[id] or { pos = 0 }
  K.rolagens[id] = r
  local max = math.max(0, alturaConteudo - h)
  if K.dentro(x, y, w, h) and K.estado.roda ~= 0 then
    r.pos = r.pos - K.estado.roda / 120 * U(48)
    K.estado.roda = 0
  end
  if r.pos > max then r.pos = max end
  if r.pos < 0 then r.pos = 0 end
  -- barra
  if max > 0 then
    local t = K.tema
    local bh = math.max(U(30), h * h / alturaConteudo)
    local by = y + (h - bh) * (r.pos / max)
    K.ret(x + w - U(6), by, U(4), bh, t.borda, U(2))
  end
  return math.floor(r.pos)
end

function K.rolarPara(id, pos)
  K.rolagens[id] = K.rolagens[id] or { pos = 0 }
  K.rolagens[id].pos = pos
end

-- Listas sem recorte nativo: enquanto o mouse está fora da área visível da
-- lista, os cliques não chegam às linhas (que podem estar parcialmente
-- escondidas). Depois de desenhar as linhas, cubra as bordas com K.cobrir.
function K.iniciarLista(x, y, w, h)
  local e = K.estado
  e._forcado = (not K.dentro(x, y, w, h)) and not e.cliqueConsumido
  if e._forcado then e.cliqueConsumido = true end
end

function K.fimLista()
  local e = K.estado
  if e._forcado then e.cliqueConsumido = false end
  e._forcado = nil
end

-- Cobre a área acima e abaixo da lista com a cor de fundo.
function K.cobrir(x, y, w, h, topo, base, cor)
  K.ret(x, topo, w, y - topo, cor or K.tema.fundo)
  K.ret(x, y + h, w, base - (y + h), cor or K.tema.fundo)
end

-- Recorte simples: diz se a linha [ly, ly+lh] aparece em [y, y+h].
function K.visivel(ly, lh, y, h)
  return ly + lh > y and ly < y + h
end

---------------------------------------------------------------------------
-- Painéis

function K.painel(x, y, w, h)
  K.ret(x, y, w, h, K.tema.painel, U(10))
  K.contorno(x, y, w, h, K.tema.borda, U(10))
end

-- Mensagem temporária no rodapé
K.aviso = nil
function K.avisar(texto, tipo)
  K.aviso = { texto = texto, tipo = tipo or "info", ate = reaper.time_precise() + 6 }
end

function K.desenharAviso(x, y, w, h)
  local a = K.aviso
  if not a or reaper.time_precise() > a.ate then K.aviso = nil return end
  local t = K.tema
  local cor = a.tipo == "erro" and t.erro or (a.tipo == "ok" and t.sucesso or t.destaque)
  K.ret(x, y, w, h, t.painel2, U(8))
  K.ret(x, y, U(4), h, cor, U(2))
  K.texto(a.texto, x + U(14), y, w - U(28), h, t.texto, 1)
end

return K
