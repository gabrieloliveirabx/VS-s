-- ui/duvidas.lua
-- Tela "Dúvidas": títulos incertos e tracks não reconhecidas.
-- A resposta de uma track pode ser salva como regra para as próximas vezes.

local K = require("ui.componentes")
local R = require("core.regras")
local Tit = require("core.titulo")

local M = {}

-- respostas em edição, por áudio: { grupo=, nome=, termo=, lembrar= }
local respostas = setmetatable({}, { __mode = "k" })

local function resposta(a)
  local r = respostas[a]
  if not r then
    r = { nome = R.nomeSugerido(a.nome), termo = R.termoSugerido(a.nome), lembrar = true }
    -- empate: sugere o primeiro candidato
    if a.ident and a.ident.motivo == "empate" and a.ident.candidatos[1] then
      r.grupo = a.ident.candidatos[1].grupo
    end
    respostas[a] = r
  end
  return r
end

local function completa(r)
  return r.grupo ~= nil and R.aparar(r.nome or "") ~= "" and (not r.lembrar or R.aparar(r.termo or "") ~= "")
end

-- nome da regra: sem número/L-R no final (eles são preservados do arquivo)
local function nome_base(nome)
  local partes = {}
  for p in nome:gmatch("%S+") do partes[#partes + 1] = p end
  while #partes > 1 do
    local u = R.minusculas(partes[#partes])
    if u:match("^%d+$") or R.LADOS[u] then partes[#partes] = nil else break end
  end
  return table.concat(partes, " ")
end

local function aplicar(app, lista)
  local regras_novas = 0
  local cfg = app.cfg
  local respondidos = {}
  for _, d in ipairs(lista) do
    if d.tipo == "track" then
      local a = d.audio
      local r = respostas[a]
      if r and completa(r) then
        respondidos[#respondidos + 1] = { audio = a, nome = R.aparar(r.nome), grupo = r.grupo }
        if r.lembrar then
          R.salvarRegra(cfg.regras, r.termo, nome_base(R.aparar(r.nome)), r.grupo)
          regras_novas = regras_novas + 1
        else
          a.manual = true
          a.nomeFinal, a.grupo, a.duvida = R.aparar(r.nome), r.grupo, false
        end
        respostas[a] = nil
      end
    end
  end
  if regras_novas > 0 then
    local ok, err = app.salvarConfig(cfg)
    if not ok then
      app.mb("Não consegui salvar as regras: " .. tostring(err))
      return
    end
  end
  -- se o termo salvo não reconhece o próprio arquivo, usa a resposta direto
  for _, x in ipairs(respondidos) do
    if x.audio.duvida then
      x.audio.manual = true
      x.audio.nomeFinal, x.audio.grupo, x.audio.duvida = x.nome, x.grupo, false
    end
  end
  K.avisar(regras_novas > 0 and string.format("Respostas aplicadas. %d regra%s salva%s.", regras_novas,
    regras_novas == 1 and "" or "s", regras_novas == 1 and "" or "s") or "Respostas aplicadas.", "ok")
end

local function opcoes_grupos(app)
  local l = {}
  for _, g in ipairs(app.cfg.grupos) do l[#l + 1] = { rotulo = g.nome, cor = g.cor, id = g.id } end
  return l
end

function M.desenhar(app, x, y, w, h)
  local U, t = K.U, K.tema
  local lista = app.duvidas()
  M._lista = lista
  if #lista == 0 then
    local cy = y + h / 2 - U(60)
    K.ret(x + w / 2 - U(30), cy, U(60), U(60), t.painel2, U(30))
    K.cor(t.sucesso)
    local cx, yy = x + w / 2, cy + U(30)
    gfx.line(cx - U(12), yy, cx - U(3), yy + U(9), 1)
    gfx.line(cx - U(3), yy + U(9), cx + U(13), yy - U(9), 1)
    gfx.line(cx - U(12), yy + 1, cx - U(3), yy + U(9) + 1, 1)
    gfx.line(cx - U(3), yy + U(9) + 1, cx + U(13), yy - U(9) + 1, 1)
    K.texto("Nenhuma dúvida", x, cy + U(76), w, U(30), t.texto, 3, 1)
    K.texto("Tudo reconhecido. Volte para \"Incluir VS\" para incluir na sessão.", x, cy + U(110), w, U(24), t.texto2, 1, 1)
    return
  end

  local grupos = opcoes_grupos(app)
  local ly, lh = y + U(56), h - U(56)
  local alt_titulo, alt_track = U(76), U(112)
  local total = 0
  for _, d in ipairs(lista) do total = total + (d.tipo == "titulo" and alt_titulo or alt_track) + U(8) end
  local rol = K.rolagem("duvidas", x, ly, w, lh, total)
  K.iniciarLista(x, ly, w, lh)
  local yy = ly - rol
  for i, d in ipairs(lista) do
    local hh = d.tipo == "titulo" and alt_titulo or alt_track
    if K.visivel(yy, hh, ly, lh) then
      local inteira = yy >= ly and yy + hh <= ly + lh
      K.painel(x, yy, w - U(12), hh)
      K.ret(x, yy + U(12), U(4), hh - U(24), t.alerta, U(2))
      local rx = x + U(20)
      if d.tipo == "titulo" then
        local m = d.musica
        K.texto("Título da música", rx, yy + U(10), nil, nil, t.texto, 2)
        K.texto("Origem: " .. m.nomeOrigem, rx, yy + U(32), w - U(520), U(18), t.texto3, 4)
        local fx = x + w - U(12) - U(470)
        if inteira then
          local novo, terminou = K.campo("dtitulo" .. m.id, m.titulo, fx, yy + U(22), U(300), U(32),
            { placeholder = "Digite o título", aviso = true })
          m.titulo = novo
          if terminou and Tit.valido(novo) then m.tituloConfirmado = true end
        end
        if K.botao("Confirmar", fx + U(312), yy + U(22), U(130), U(32), "primario", not Tit.valido(m.titulo)) then
          m.tituloConfirmado = true
        end
      else
        local a, m = d.audio, d.musica
        local r = resposta(a)
        K.texto(a.relativo, rx, yy + U(10), w - U(300), U(22), t.texto, 2)
        local motivo
        if a.ident and a.ident.motivo == "empate" then
          local c = {}
          for _, cand in ipairs(a.ident.candidatos) do
            local g = app.grupoPorId(cand.grupo)
            c[#c + 1] = cand.nome .. " (" .. (g and g.nome or cand.grupo) .. ")"
          end
          motivo = "Mais de um grupo possível: " .. table.concat(c, ", ")
        else
          motivo = "Nenhuma regra reconhece este nome."
        end
        K.texto(motivo .. "   Música: " .. (m.titulo ~= "" and m.titulo or m.nomeOrigem),
          rx, yy + U(32), w - U(60), U(18), t.texto2, 4)
        local cy = yy + U(58)
        -- grupo
        K.texto("Grupo", rx, cy - U(4), nil, nil, t.texto3, 4)
        local atual
        for gi, g in ipairs(grupos) do if g.id == r.grupo then atual = gi end end
        local esc = K.seletor(atual and grupos[atual].rotulo or "Escolha…", rx, cy + U(12), U(170), U(32),
          grupos, atual, not atual)
        if esc then r.grupo = grupos[esc].id end
        -- nome
        local nx = rx + U(184)
        K.texto("Nome da track", nx, cy - U(4), nil, nil, t.texto3, 4)
        if inteira then
          r.nome = K.campo("dnome" .. tostring(a), r.nome, nx, cy + U(12), U(200), U(32), { placeholder = "Nome" })
        end
        -- lembrar
        local lx = nx + U(214)
        local marc = K.caixa(r.lembrar, "Lembrar como regra", lx, cy - U(4),
          "Da próxima vez, arquivos com este termo vão direto para o grupo escolhido.")
        r.lembrar = marc
        if r.lembrar and inteira then
          r.termo = K.campo("dtermo" .. tostring(a), r.termo, lx, cy + U(16), U(170), U(28),
            { placeholder = "termo", fonte = 4 })
        end
        -- ignorar
        if K.botao("Ignorar arquivo", x + w - U(12) - U(150), cy + U(12), U(136), U(32), "fantasma", false,
            "Não incluir este arquivo") then
          a.ignorado = true
          respostas[a] = nil
        end
      end
    end
    yy = yy + hh + U(8)
  end
  K.fimLista()
  K.cobrir(x - U(24), ly, w + U(48), lh, y - U(12), y + h)
  local nt, ntr = 0, 0
  for _, d in ipairs(lista) do if d.tipo == "titulo" then nt = nt + 1 else ntr = ntr + 1 end end
  K.texto("Resolva as dúvidas", x, y, nil, nil, t.texto, 2)
  local partes = {}
  if ntr > 0 then partes[#partes + 1] = string.format("%d track%s não reconhecida%s", ntr, ntr == 1 and "" or "s", ntr == 1 and "" or "s") end
  if nt > 0 then partes[#partes + 1] = string.format("%d título%s para confirmar", nt, nt == 1 and "" or "s") end
  K.texto(table.concat(partes, " · ") .. ". Nada é alterado na sessão até você clicar em \"Incluir na sessão\".",
    x, y + U(24), w, U(20), t.texto2, 4)
end

function M.rodape(app, x, y, w, h)
  local U = K.U
  local lista = M._lista or {}
  local prontas = 0
  for _, d in ipairs(lista) do
    if d.tipo == "track" and respostas[d.audio] and completa(respostas[d.audio]) then prontas = prontas + 1 end
  end
  local bw = U(210)
  local bx = x + w - bw
  local rot = prontas > 0 and string.format("Aplicar %d resposta%s", prontas, prontas == 1 and "" or "s") or "Aplicar respostas"
  if K.botao(rot, bx, y + U(16), bw, h - U(32), "primario", prontas == 0,
      "Escolha o grupo e o nome de pelo menos uma track.") then
    aplicar(app, lista)
  end
  if #lista == 0 then
    bx = bx - U(170) - U(10)
    if K.botao("Voltar para Incluir", bx, y + U(16), U(170), h - U(32), "secundario") then app.tela = 1 end
  end
  return bx
end

return M
