-- ui/incluir.lua
-- Tela "Incluir VS": soltar zips/pastas, revisar títulos, reordenar e incluir.

local K = require("ui.componentes")
local Tit = require("core.titulo")

local M = {}

local abertos = {} -- músicas com detalhes expandidos (por id)

local function resumo_musica(app, m)
  if m.status == "fila" then return "Na fila…", K.tema.texto3 end
  if m.status == "lendo" then return m.etapa or "Lendo…", K.tema.texto2 end
  if m.status == "erro" then return m.erro or "Erro", K.tema.erro end
  local n, d, ign = 0, 0, 0
  for _, a in ipairs(m.audios) do
    if a.valido and not a.ignorado then
      n = n + 1
      if a.duvida then d = d + 1 end
    elseif a.ignorado then
      ign = ign + 1
    end
  end
  local s = string.format("%d áudio%s", n, n == 1 and "" or "s")
  if d > 0 then s = s .. string.format(" · %d dúvida%s", d, d == 1 and "" or "s") end
  if ign > 0 then s = s .. string.format(" · %d ignorado%s", ign, ign == 1 and "" or "s") end
  if (m.invalidos or 0) > 0 then s = s .. string.format(" · %d ilegível", m.invalidos) end
  return s, d > 0 and K.tema.alerta or K.tema.sucesso
end

local function zona_soltar(app, x, y, w, h)
  local U, t = K.U, K.tema
  K.ret(x, y, w, h, t.painel, U(14))
  -- borda tracejada
  K.cor(t.borda)
  local passo, tam = U(14), U(7)
  for px = x + U(14), x + w - U(14), passo do
    gfx.rect(px, y, tam, 2, 1)
    gfx.rect(px, y + h - 2, tam, 2, 1)
  end
  for py = y + U(14), y + h - U(14), passo do
    gfx.rect(x, py, 2, tam, 1)
    gfx.rect(x + w - 2, py, 2, tam, 1)
  end
  -- ícone: seta para baixo numa bandeja
  local cx, cy = x + w / 2, y + h / 2 - U(70)
  K.ret(cx - U(32), cy - U(32), U(64), U(64), t.painel2, U(32))
  K.cor(t.destaque)
  gfx.rect(cx - U(3), cy - U(16), U(6), U(18), 1)
  gfx.triangle(cx - U(11), cy, cx + U(11), cy, cx, cy + U(12))
  gfx.rect(cx - U(16), cy + U(16), U(32), U(3), 1)
  K.texto("Arraste aqui os zips ou as pastas das músicas", x, cy + U(46), w, U(30), t.texto, 3, 1)
  K.texto("Pode soltar várias de uma vez. Os arquivos originais não são alterados.",
    x, cy + U(80), w, U(24), t.texto2, 1, 1)
  local bw = U(170)
  if K.botao("Escolher zip…", cx - bw / 2, cy + U(122), bw, U(36), "secundario") then app.escolherZip() end
end

function M.desenhar(app, x, y, w, h)
  local U, t = K.U, K.tema
  if #app.musicas == 0 then
    zona_soltar(app, x, y + U(6), w, h - U(12))
    return
  end

  local estado = app.estado()
  local proximo = (estado.ultimoNumero or 0)

  local ly, lh = y + U(56), h - U(56) - U(34)
  -- alturas
  local alturas, total = {}, 0
  for i, m in ipairs(app.musicas) do
    local hh = U(64)
    if abertos[m.id] and m.status == "pronta" then hh = hh + U(8) + #m.audios * U(24) end
    alturas[i] = hh
    total = total + hh + U(8)
  end
  local rol = K.rolagem("incluir", x, ly, w, lh, total)
  K.iniciarLista(x, ly, w, lh)
  local yy = ly - rol
  local acao = nil
  local ocupado = app.ocupado()
  for i, m in ipairs(app.musicas) do
    local hh = alturas[i]
    if K.visivel(yy, hh, ly, lh) and yy >= ly - hh then
      local visivel_total = yy >= ly and yy + hh <= ly + lh
      K.painel(x, yy, w - U(12), hh)
      local rx = x + U(14)
      -- número previsto
      local pronta = m.status == "pronta"
      local num = "–"
      if pronta then
        local k = 0
        for j = 1, i do if app.musicas[j].status == "pronta" then k = k + 1 end end
        num = tostring(proximo + k)
      end
      K.ret(rx, yy + U(14), U(36), U(36), pronta and t.painel2 or t.campo, U(8))
      K.texto(num, rx, yy + U(14), U(36), U(36), pronta and t.texto or t.texto3, 2, 1)
      rx = rx + U(50)
      -- título editável
      local fw = math.min(U(360), w - U(470))
      if visivel_total then
        local incerto = m.tituloIncerto and not m.tituloConfirmado
        local novo, terminou = K.campo("titulo" .. m.id, m.titulo, rx, yy + U(12), fw, U(30),
          { placeholder = "Digite o título da música", aviso = incerto or not Tit.valido(m.titulo) })
        if novo ~= m.titulo then m.titulo = novo end
        if terminou and Tit.valido(m.titulo) then m.tituloConfirmado = true end
      else
        K.texto(m.titulo, rx + U(8), yy + U(12), fw, U(30), t.texto, 1)
      end
      local orig = (m.tipo == "zip" and "Zip: " or "Pasta: ") .. m.nomeOrigem
      K.texto(orig, rx + U(2), yy + U(44), fw, U(16), t.texto3, 4)
      -- status
      local sx = rx + fw + U(16)
      local texto, cor = resumo_musica(app, m)
      if m.tituloIncerto and not m.tituloConfirmado and pronta then
        texto, cor = "Confirme o título", t.alerta
      end
      K.ret(sx, yy + U(24), U(8), U(8), cor, U(4))
      local sw = x + w - U(12) - U(150) - sx - U(16)
      K.texto(texto, sx + U(14), yy + U(12), sw, U(32), cor == t.texto3 and t.texto3 or t.texto2, 4)
      if pronta and K.botao(abertos[m.id] and "Ocultar" or "Ver tracks", sx + U(10), yy + U(40), U(84), U(20), "fantasma") then
        abertos[m.id] = not abertos[m.id]
      end
      -- ações
      local ax = x + w - U(12) - U(130)
      if K.icone("cima", ax, yy + U(16), U(30), i == 1 or ocupado, "Mover para cima") then acao = { "cima", i } end
      if K.icone("baixo", ax + U(34), yy + U(16), U(30), i == #app.musicas or ocupado, "Mover para baixo") then acao = { "baixo", i } end
      if K.icone("x", ax + U(80), yy + U(16), U(30), ocupado, "Remover da lista") then acao = { "remover", i } end
      -- detalhes
      if abertos[m.id] and pronta then
        local dy = yy + U(70)
        for _, a in ipairs(m.audios) do
          local cor_a, destino
          if not a.valido then cor_a, destino = t.erro, "não pôde ser lido"
          elseif a.ignorado then cor_a, destino = t.texto3, "ignorado"
          elseif a.duvida then cor_a, destino = t.alerta, "dúvida"
          else
            local g = app.grupoPorId(a.grupo)
            cor_a = g and g.cor or t.texto2
            destino = a.nomeFinal .. "   ·   " .. (g and g.nome or a.grupo)
          end
          K.ret(x + U(66), dy + U(8), U(8), U(8), cor_a, U(2))
          K.texto(a.relativo, x + U(82), dy, U(300), U(24), t.texto2, 4)
          K.texto("→  " .. destino, x + U(400), dy, w - U(440), U(24), t.texto, 4)
          dy = dy + U(24)
        end
      end
    end
    yy = yy + hh + U(8)
  end
  K.fimLista()
  K.cobrir(x - U(24), ly, w + U(48), lh, y - U(12), y + h)
  -- cabeçalho da lista
  K.texto("Músicas para incluir", x, y, nil, nil, t.texto, 2)
  K.texto("Confira os títulos e a ordem. Cada música vira um marcador \"N - Título\".",
    x, y + U(24), w - U(200), U(20), t.texto2, 4)
  if K.botao("Escolher zip…", x + w - U(150), y + U(2), U(150), U(32), "secundario") then app.escolherZip() end

  K.texto("Solte mais zips ou pastas na janela para adicionar.", x, y + h - U(26), w, U(20), t.texto3, 4)

  if acao then
    local i = acao[2]
    if acao[1] == "cima" then
      app.musicas[i], app.musicas[i - 1] = app.musicas[i - 1], app.musicas[i]
    elseif acao[1] == "baixo" then
      app.musicas[i], app.musicas[i + 1] = app.musicas[i + 1], app.musicas[i]
    elseif acao[1] == "remover" then
      app.removerMusica(i)
    end
  end
end

-- Desenha os botões do rodapé; devolve o x onde começam (para o texto à esquerda).
function M.rodape(app, x, y, w, h)
  local U = K.U
  local bw = U(190)
  local bx = x + w - bw
  local duv = #app.duvidas()
  local ok, motivo = app.podeIncluir()
  if K.botao("Incluir na sessão", bx, y + U(16), bw, h - U(32), "primario", not ok, motivo) then
    app.incluir()
  end
  if duv > 0 and not app.ocupado() then
    local dw = U(190)
    bx = bx - dw - U(10)
    if K.botao(string.format("Resolver %d dúvida%s", duv, duv == 1 and "" or "s"), bx, y + U(16), dw, h - U(32), "secundario") then
      app.tela = 2
    end
  end
  return bx
end

return M
