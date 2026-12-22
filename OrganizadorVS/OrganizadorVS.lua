-- @description Organizador de VS
-- @version 1.0.0
-- @about Inclui VS (stems/multitracks) na sessão aberta do Reaper: renomeia,
--   agrupa em pastas coloridas, posiciona e cria marcadores.
--   Sem extensões obrigatórias (não precisa de SWS, js_ReaScriptAPI ou ReaImGui).

---------------------------------------------------------------------------
-- Carregamento dos módulos (a partir da pasta deste script)

local _, caminho_script = reaper.get_action_context()
local PASTA = caminho_script:match("^(.*)[/\\][^/\\]+$") or "."
package.path = PASTA .. "/?.lua;" .. package.path

if not math.type then
  reaper.ShowMessageBox("Este script precisa do REAPER 6 ou mais recente.", "Organizador de VS", 0)
  return
end

local R = require("core.regras")
local Tit = require("core.titulo")
local P = require("core.planejador")
local C = require("reaper.config")
local A = require("reaper.arquivos")
local S = require("reaper.sessao")
local K = require("ui.componentes")
local TelaIncluir = require("ui.incluir")
local TelaDuvidas = require("ui.duvidas")
local TelaConfig = require("ui.configuracoes")

local NOME = "Organizador de VS"

---------------------------------------------------------------------------
-- Estado do aplicativo

local app = {
  tela = 1,
  musicas = {},
  tarefas = {},       -- corrotinas em segundo plano (uma de cada vez)
  tarefa = nil,       -- tarefa atual { co=, nome=, progresso=, texto=, cancelavel= }
  proximoId = 1,
  estadoSessao = nil, -- cache de leitura da sessão (para mostrar números)
  estadoQuando = 0,
}

local function mb(texto, tipo)
  return reaper.ShowMessageBox(texto, NOME, tipo or 0)
end
app.mb = mb

function app.recompilar()
  app.comp = R.compilar(app.cfg.regras)
  app.gruposValidos = {}
  for _, g in ipairs(app.cfg.grupos) do app.gruposValidos[g.id] = true end
end

function app.grupoPorId(id)
  for i, g in ipairs(app.cfg.grupos) do if g.id == id then return g, i end end
  return nil
end

do
  local cfg, avisos = C.carregar()
  app.cfg = cfg
  app.recompilar()
  if avisos and #avisos > 0 then app.avisosIniciais = table.concat(avisos, "\n") end
end

-- pastas de trabalho
A._pastaTemporaria = C.pasta()
local TMP_RAIZ = A.juntar(C.pasta(), "tmp")
A.removerPasta(TMP_RAIZ, C.pasta()) -- sobras de execuções anteriores
local TMP = A.juntar(TMP_RAIZ, os.date("%Y%m%d-%H%M%S"))

---------------------------------------------------------------------------
-- Identificação

-- (Re)identifica os áudios de uma música que não foram resolvidos à mão.
function app.identificar(m)
  for _, a in ipairs(m.audios or {}) do
    if not a.manual and not a.ignorado and a.valido then
      local r = R.identificar(a.nome, app.comp, app.gruposValidos)
      a.ident = r
      if r.status == "ok" then
        a.nomeFinal, a.grupo, a.duvida = r.nome, r.grupo, false
      else
        a.nomeFinal, a.grupo, a.duvida = nil, nil, true
      end
    end
  end
end

function app.reidentificarTudo()
  for _, m in ipairs(app.musicas) do
    if m.status == "pronta" then
      -- respostas manuais cujo grupo foi apagado voltam a ser dúvida
      for _, a in ipairs(m.audios) do
        if a.manual and not app.gruposValidos[a.grupo] then a.manual = false end
      end
      app.identificar(m)
    end
  end
end

-- Lista de dúvidas pendentes: { {tipo="titulo", musica=m} | {tipo="track", musica=m, audio=a} }
function app.duvidas()
  local l = {}
  for _, m in ipairs(app.musicas) do
    if m.status == "pronta" then
      if not Tit.valido(m.titulo) or (m.tituloIncerto and not m.tituloConfirmado) then
        l[#l + 1] = { tipo = "titulo", musica = m }
      end
      for _, a in ipairs(m.audios) do
        if a.valido and not a.ignorado and a.duvida then
          l[#l + 1] = { tipo = "track", musica = m, audio = a }
        end
      end
    end
  end
  return l
end

function app.ocupado()
  return app.tarefa ~= nil or #app.tarefas > 0
end

function app.estado()
  local agora = reaper.time_precise()
  if not app.estadoSessao or agora - app.estadoQuando > 1.5 then
    local proj = S.projetoAtual()
    local ok, est = pcall(S.lerEstado, proj)
    app.estadoSessao = ok and est or { tracks = {}, pastas = {}, ultimoNumero = 0 }
    app.estadoQuando = agora
  end
  return app.estadoSessao
end

---------------------------------------------------------------------------
-- Tarefas em segundo plano (corrotinas + reaper.defer)

local function agendar(nome, fn, cancelavel)
  app.tarefas[#app.tarefas + 1] = { nome = nome, co = coroutine.create(fn), progresso = 0, texto = nome,
    cancelavel = cancelavel }
end

-- Usado dentro das tarefas para informar progresso e devolver o controle.
function app.progresso(frac, texto)
  if app.tarefa then
    app.tarefa.progresso = frac
    if texto then app.tarefa.texto = texto end
  end
  coroutine.yield()
end

local function rodar_tarefas(orcamento)
  local ate = reaper.time_precise() + orcamento
  while reaper.time_precise() < ate do
    if not app.tarefa then
      app.tarefa = table.remove(app.tarefas, 1)
      if not app.tarefa then return end
    end
    app.tarefa.ate = ate
    local ok, err = coroutine.resume(app.tarefa.co)
    if not ok then
      local t = app.tarefa
      app.tarefa = nil
      if t.aoFalhar then pcall(t.aoFalhar) end
      mb("Ocorreu um erro inesperado:\n\n" .. tostring(err) .. "\n\nNada foi alterado na sessão.")
    elseif coroutine.status(app.tarefa.co) == "dead" then
      app.tarefa = nil
    end
    -- uma etapa por quadro para tarefas que bloqueiam (extração)
    if app.tarefa and app.tarefa.umPorQuadro then return end
  end
end

---------------------------------------------------------------------------
-- Preparação de uma música solta na janela

local function preparar(m)
  return function()
    m.status = "lendo"
    local raiz = m.origem
    if m.tipo == "zip" then
      m.etapa = "Extraindo o zip…"
      app.tarefa.umPorQuadro = true
      app.progresso(0, "Extraindo " .. m.nomeOrigem .. " (pode levar alguns segundos)…")
      m.pastaTmp = A.juntar(TMP, tostring(m.id))
      local ok, err = A.extrairZip(m.origem, m.pastaTmp)
      app.tarefa.umPorQuadro = false
      if not ok then
        m.status, m.erro = "erro", err
        return
      end
      raiz = m.pastaTmp
    end
    m.etapa = "Procurando áudios…"
    app.progresso(0, "Procurando áudios em " .. m.nomeOrigem .. "…")
    local lista = A.listarAudios(raiz)
    if #lista == 0 then
      m.status, m.erro = "erro", "Nenhum arquivo de áudio encontrado."
      return
    end
    m.audios = {}
    m.invalidos = 0
    for i, arq in ipairs(lista) do
      m.etapa = string.format("Lendo áudio %d de %d…", i, #lista)
      local dur = A.duracao(arq.caminho)
      local a = { caminho = arq.caminho, relativo = arq.relativo, nome = arq.nome, duracao = dur, valido = dur ~= nil }
      if not a.valido then m.invalidos = m.invalidos + 1 end
      m.audios[#m.audios + 1] = a
      app.progresso(i / #lista, string.format("%s: lendo áudio %d de %d", m.nomeOrigem, i, #lista))
    end
    if m.invalidos == #lista then
      m.status, m.erro = "erro", "Nenhum áudio pôde ser lido pelo Reaper."
      return
    end
    app.identificar(m)
    m.status = "pronta"
    m.etapa = nil
  end
end

function app.adicionarOrigem(caminho)
  caminho = caminho:gsub("[/\\]+$", "")
  for _, m in ipairs(app.musicas) do
    if m.origem == caminho then
      K.avisar("Esta música já está na lista.", "info")
      return
    end
  end
  local nome = R.nomeDoArquivo(caminho)
  local tipo
  if nome:lower():match("%.zip$") then
    tipo = "zip"
  elseif reaper.file_exists(caminho) then
    K.avisar('"' .. nome .. '" não é um zip nem uma pasta. Solte o zip ou a pasta da música.', "erro")
    return
  else
    tipo = "pasta"
  end
  local t = Tit.extrair(nome, app.cfg.artistas_conhecidos)
  local m = {
    id = app.proximoId, origem = caminho, nomeOrigem = nome, tipo = tipo,
    titulo = t.titulo, tituloIncerto = t.incerto, tituloConfirmado = false,
    status = "fila", audios = {},
  }
  app.proximoId = app.proximoId + 1
  app.musicas[#app.musicas + 1] = m
  agendar("Preparando " .. nome, preparar(m))
end

function app.escolherZip()
  local ok, arq = reaper.GetUserFileNameForRead("", "Escolha o zip da música", "zip")
  if ok and arq and arq ~= "" then app.adicionarOrigem(arq) end
end

function app.removerMusica(i)
  local m = table.remove(app.musicas, i)
  if m and m.pastaTmp then A.removerPasta(m.pastaTmp, TMP_RAIZ) end
end

---------------------------------------------------------------------------
-- Inclusão na sessão

local function montar_musicas(prontas)
  local lista = {}
  for _, m in ipairs(prontas) do
    local stems = {}
    for _, a in ipairs(m.audios) do
      if a.valido and not a.ignorado then
        stems[#stems + 1] = { arquivo = a.caminho, nome = a.nomeFinal, grupo = a.grupo, comprimento = a.duracao }
      end
    end
    lista[#lista + 1] = { titulo = m.titulo, stems = stems }
  end
  return lista
end

function app.podeIncluir()
  if app.ocupado() then return false, "Aguarde terminar a tarefa em andamento." end
  local prontas = 0
  for _, m in ipairs(app.musicas) do
    if m.status == "pronta" then prontas = prontas + 1 end
  end
  if prontas == 0 then return false, "Solte pelo menos um zip ou pasta de VS." end
  local d = #app.duvidas()
  if d > 0 then return false, "Resolva as dúvidas antes de incluir." end
  return true
end

local pastas_criadas = {}   -- para limpeza se a inclusão falhar/for interrompida
local pasta_vs_atual = nil

local function limpar_pastas_criadas()
  for _, p in ipairs(pastas_criadas) do A.removerPasta(p, pasta_vs_atual) end
  pastas_criadas = {}
end

local function incluir()
  -- 1) projeto salvo
  local proj, arquivo = S.projetoAtual()
  if arquivo == "" then
    local r = mb("Antes de incluir, o projeto precisa estar salvo (os áudios são copiados para a pasta do projeto).\n\nDeseja salvar agora?", 1)
    if r ~= 1 then return end
    reaper.Main_SaveProject(proj, false)
    proj, arquivo = S.projetoAtual()
    if arquivo == "" then
      mb("O projeto não foi salvo. Nada foi alterado.")
      return
    end
  end
  local pasta_proj = S.pastaDoProjeto(arquivo)
  local pasta_vs = A.juntar(pasta_proj, "VS")

  -- 2) áudio sem etiqueta
  local estado = S.lerEstado(proj)
  local apos_audio = nil
  if P.precisaPerguntarAudio(estado) then
    local r = mb("A sessão já tem áudios que não foram incluídos pelo Organizador de VS.\n\n" ..
      "Deseja que as músicas comecem DEPOIS do último desses áudios?\n\n" ..
      "Sim: começa depois do último áudio.\nNão: começa após o último VS (ou no início, se não houver VS).", 3)
    if r == 2 then return end
    apos_audio = (r == 6)
  end

  -- 3) plano (validação completa antes de qualquer alteração)
  local prontas = {}
  for _, m in ipairs(app.musicas) do if m.status == "pronta" then prontas[#prontas + 1] = m end end
  local parametros = {
    grupos = app.cfg.grupos, espaco = app.cfg.espaco_segundos, sessao = estado,
    musicas = montar_musicas(prontas), comecarAposAudio = apos_audio,
  }
  local plano, err = P.planejar(parametros)
  if not plano then mb(err) return end

  -- 4) cópia dos áudios para <projeto>/VS/<N - Título>/
  agendar("Copiando áudios", function()
    pastas_criadas = {}
    pasta_vs_atual = pasta_vs
    if not A.criarPasta(pasta_vs) then
      mb("Não consegui criar a pasta:\n" .. pasta_vs)
      return
    end
    local total = 0
    for _, m in ipairs(plano.musicas) do total = total + #m.stems end
    local feitos = 0
    for _, m in ipairs(plano.musicas) do
      local destino = A.caminhoLivre(pasta_vs, m.pasta)
      if not A.criarPasta(destino) then
        limpar_pastas_criadas()
        mb("Não consegui criar a pasta:\n" .. destino)
        return
      end
      pastas_criadas[#pastas_criadas + 1] = destino
      local nomes = {}
      for i, s in ipairs(m.stems) do nomes[i] = { nome = R.nomeDoArquivo(s.arquivo) } end
      local nomes_destino = A.nomesDestino(nomes)
      for i, s in ipairs(m.stems) do
        s.destino = A.juntar(destino, nomes_destino[i])
        local cp = A.copiador(s.arquivo, s.destino)
        while true do
          if app.cancelar then
            cp:fechar()
            app.cancelar = false
            limpar_pastas_criadas()
            K.avisar("Inclusão cancelada. Nada foi alterado.", "info")
            return
          end
          local res, msg = cp:passo(app.tarefa.ate)
          local frac = (feitos + (cp.total > 0 and cp.copiados / cp.total or 0)) / total
          if res == "ok" then break end
          if res == "erro" then
            cp:fechar()
            limpar_pastas_criadas()
            mb("Erro ao copiar os áudios:\n\n" .. tostring(msg) .. "\n\nNada foi alterado na sessão.")
            return
          end
          app.progresso(frac, string.format("Copiando %s (%d de %d)", m.rotulo, feitos + 1, total))
        end
        feitos = feitos + 1
        app.progresso(feitos / total, string.format("Copiando %s (%d de %d)", m.rotulo, feitos, total))
      end
    end

    -- 5) alteração da sessão (síncrona: um único ponto de undo)
    local proj2 = S.projetoAtual()
    if proj2 ~= proj then
      limpar_pastas_criadas()
      mb("O projeto ativo mudou durante a cópia. Volte para o projeto original e tente de novo.\nNada foi alterado.")
      return
    end
    -- relê a sessão: o usuário pode ter mexido nela durante a cópia
    parametros.sessao = S.lerEstado(proj)
    if parametros.comecarAposAudio == nil and P.precisaPerguntarAudio(parametros.sessao) then
      parametros.comecarAposAudio = false
    end
    local plano2, err2 = P.planejar(parametros)
    if not plano2 then
      limpar_pastas_criadas()
      mb(err2)
      return
    end
    for im, m in ipairs(plano2.musicas) do
      for is, s in ipairs(m.stems) do s.destino = plano.musicas[im].stems[is].destino end
    end
    app.progresso(1, "Organizando a sessão…")
    local ok, err3 = S.aplicar(proj, plano2, app.cfg.grupos)
    if not ok then
      limpar_pastas_criadas()
      mb("Não foi possível incluir. A sessão foi mantida como estava.\n\nDetalhe: " .. tostring(err3))
      return
    end
    pastas_criadas = {}
    -- tira as músicas incluídas da lista
    for i = #app.musicas, 1, -1 do
      if app.musicas[i].status == "pronta" then app.removerMusica(i) end
    end
    app.estadoSessao = nil
    local nomes = {}
    for _, m in ipairs(plano2.musicas) do nomes[#nomes + 1] = m.rotulo end
    K.avisar("Incluído: " .. table.concat(nomes, ", ") .. ". Para desfazer, use Ctrl+Z (Cmd+Z no Mac).", "ok")
  end, true)
  app.tarefas[#app.tarefas].aoFalhar = limpar_pastas_criadas
end

function app.incluir()
  local ok, motivo = app.podeIncluir()
  if not ok then mb(motivo) return end
  incluir()
end

function app.cancelarTarefa()
  if app.tarefa and app.tarefa.cancelavel then app.cancelar = true end
end

---------------------------------------------------------------------------
-- Configuração

function app.salvarConfig(nova)
  local cfg, avisos = C.validar(nova)
  if not cfg then return false, avisos end
  local ok, err = C.salvar(cfg)
  if not ok then return false, "Não consegui gravar a configuração: " .. tostring(err) end
  app.cfg = cfg
  app.recompilar()
  app.reidentificarTudo()
  for _, m in ipairs(app.musicas) do
    if m.tituloIncerto and not m.tituloConfirmado then
      local t = Tit.extrair(m.nomeOrigem, cfg.artistas_conhecidos)
      m.titulo, m.tituloIncerto = t.titulo, t.incerto
    end
  end
  return true, avisos
end

app.C = C

---------------------------------------------------------------------------
-- Janela

local LARG, ALT = 980, 700

local function iniciar_janela()
  local dock = tonumber(reaper.GetExtState("OrganizadorVS", "dock")) or 0
  local px = tonumber(reaper.GetExtState("OrganizadorVS", "x"))
  local py = tonumber(reaper.GetExtState("OrganizadorVS", "y"))
  local lw = tonumber(reaper.GetExtState("OrganizadorVS", "w")) or LARG
  local lh = tonumber(reaper.GetExtState("OrganizadorVS", "h")) or ALT
  gfx.ext_retina = 1
  if px and py then gfx.init(NOME, lw, lh, dock, px, py) else gfx.init(NOME, lw, lh, dock) end
  K.escala = gfx.ext_retina or 1
  K.iniciarFontes()
end

local function salvar_janela()
  local d, x, y, w, h = gfx.dock(-1, 0, 0, 0, 0)
  reaper.SetExtState("OrganizadorVS", "dock", tostring(d), true)
  if x then
    reaper.SetExtState("OrganizadorVS", "x", tostring(x), true)
    reaper.SetExtState("OrganizadorVS", "y", tostring(y), true)
    reaper.SetExtState("OrganizadorVS", "w", tostring(w), true)
    reaper.SetExtState("OrganizadorVS", "h", tostring(h), true)
  end
end

local function ler_soltos()
  local i = 0
  local algum = false
  while true do
    local ok, arq = gfx.getdropfile(i)
    if not ok or ok == 0 or not arq or arq == "" then break end
    app.adicionarOrigem(arq)
    algum = true
    i = i + 1
  end
  if algum then
    gfx.getdropfile(-1)
    app.tela = 1
  end
end

local escala_anterior = nil

local function desenhar()
  local U = K.U
  local t = K.tema
  if gfx.ext_retina ~= escala_anterior then
    K.escala = gfx.ext_retina or 1
    K.iniciarFontes()
    escala_anterior = gfx.ext_retina
  end
  local W, H = gfx.w, gfx.h
  K.ret(0, 0, W, H, t.fundo)

  -- cabeçalho
  local m = U(24)
  K.texto("Organizador de VS", m, U(14), nil, nil, t.texto, 3)
  K.texto("Reaper", m + K.medir("Organizador de VS", 3) + U(10), U(20), nil, nil, t.texto3, 4)
  local duvidas = #app.duvidas()
  local escolhida = K.abas({
    { texto = "Incluir VS" },
    { texto = "Dúvidas", contador = duvidas },
    { texto = "Configurações" },
  }, app.tela, m - U(14), U(50), U(40))
  if escolhida then
    if app.tela == 3 and escolhida ~= 3 and TelaConfig.alterado(app) then
      local r = mb("Há alterações nas configurações que não foram salvas. Descartar?", 1)
      if r == 1 then TelaConfig.descartar(app) app.tela = escolhida end
    else
      app.tela = escolhida
    end
  end
  K.ret(0, U(90), W, 1, t.borda)

  local cy, rodape = U(104), U(72)
  local ch = H - cy - rodape
  if app.tela == 1 then
    TelaIncluir.desenhar(app, m, cy, W - 2 * m, ch)
  elseif app.tela == 2 then
    TelaDuvidas.desenhar(app, m, cy, W - 2 * m, ch)
  else
    TelaConfig.desenhar(app, m, cy, W - 2 * m, ch)
  end

  -- rodapé
  local ry = H - rodape
  K.ret(0, ry, W, 1, t.borda)
  K.ret(0, ry + 1, W, rodape - 1, t.painel)
  local area_acoes
  if app.tela == 1 then area_acoes = TelaIncluir.rodape(app, m, ry, W - 2 * m, rodape)
  elseif app.tela == 2 then area_acoes = TelaDuvidas.rodape(app, m, ry, W - 2 * m, rodape)
  else area_acoes = TelaConfig.rodape(app, m, ry, W - 2 * m, rodape) end
  local livre = (area_acoes or (W - m)) - m - U(16)

  if app.tarefa then
    local tf = app.tarefa
    K.texto(tf.texto or "", m, ry + U(12), livre, U(22), t.texto2, 4)
    K.progresso(m, ry + U(40), math.max(U(60), livre - (tf.cancelavel and U(100) or 0)), U(8), tf.progresso)
    if tf.cancelavel then
      if K.botao("Cancelar", m + livre - U(90), ry + U(30), U(90), U(28), "fantasma") then app.cancelarTarefa() end
    end
  elseif K.estado.mensagemDica then
    K.texto(K.estado.mensagemDica, m, ry, livre, rodape, t.texto2, 4)
  else
    K.desenharAviso(m, ry + U(14), livre, rodape - U(28))
  end
end

local function principal()
  K.lerEntrada()
  if K.estado.fechou then return end
  ler_soltos()
  local ok, err = pcall(rodar_tarefas, 0.03)
  if not ok then
    app.tarefa = nil
    mb("Erro: " .. tostring(err))
  end
  local ok2, err2 = pcall(desenhar)
  if not ok2 then
    gfx.quit()
    mb("Erro na interface:\n" .. tostring(err2))
    return
  end
  gfx.update()
  reaper.defer(principal)
end

reaper.atexit(function()
  pcall(salvar_janela)
  -- se fechar no meio de uma cópia, remove as pastas incompletas
  if app.tarefa and #pastas_criadas > 0 then pcall(limpar_pastas_criadas) end
  pcall(A.removerPasta, TMP, TMP_RAIZ)
end)

-- gancho para o teste de fumaça fora do Reaper (sem efeito no uso normal)
if type(_G.ORGVS_TESTE) == "table" then _G.ORGVS_TESTE.app = app end

iniciar_janela()
if app.avisosIniciais then mb(app.avisosIniciais) end
principal()
