// core/config.js
// Padrões e validação da configuração. Mesmo formato do config.json da versão
// Reaper, então dá para copiar o arquivo de uma para a outra.

const R = require("./regras");
const PADRAO = require("./padrao.json");

const padrao = () => JSON.parse(JSON.stringify(PADRAO));

const corValida = (cor) => typeof cor === "string" && /^#[0-9A-Fa-f]{6}$/.test(cor);

// Retorna [cfg, avisos] ou [null, erro].
function validar(cfg) {
  if (!cfg || typeof cfg !== "object") return [null, "O arquivo não contém uma configuração válida."];
  const avisos = [];
  const out = { versao: 1 };
  let esp = Number(cfg.espaco_segundos);
  if (cfg.espaco_segundos == null || !(esp >= 0 && esp <= 3600)) {
    esp = 10;
    avisos.push("Espaço entre músicas inválido; usando 10 s.");
  }
  out.espaco_segundos = esp;
  out.artistas_conhecidos = (Array.isArray(cfg.artistas_conhecidos) ? cfg.artistas_conhecidos : [])
    .filter((a) => typeof a === "string" && R.aparar(a) !== "").map(R.aparar);
  if (!Array.isArray(cfg.grupos) || cfg.grupos.length === 0) return [null, "A configuração não tem grupos."];
  out.grupos = [];
  const ids = new Set();
  for (let i = 0; i < cfg.grupos.length; i++) {
    const g = cfg.grupos[i];
    if (!g || typeof g.id !== "string" || g.id === "") return [null, `Grupo ${i + 1} sem identificador.`];
    if (ids.has(g.id)) return [null, `Grupo "${g.id}" repetido.`];
    ids.add(g.id);
    const nome = (typeof g.nome === "string" && R.aparar(g.nome)) || g.id;
    let cor = g.cor;
    if (!corValida(cor)) {
      cor = "#828282";
      avisos.push(`Cor inválida no grupo "${nome}"; usando cinza.`);
    }
    out.grupos.push({ id: g.id, nome, cor: cor.toUpperCase() });
  }
  out.regras = [];
  (Array.isArray(cfg.regras) ? cfg.regras : []).forEach((r, i) => {
    const ok = r && typeof r.termo === "string" && typeof r.nome === "string" && typeof r.grupo === "string"
      && R.aparar(r.termo) !== "" && R.aparar(r.nome) !== "";
    if (!ok) avisos.push(`Regra ${i + 1} inválida foi ignorada.`);
    else if (!ids.has(r.grupo)) avisos.push(`Regra "${r.termo}" ignorada: grupo "${r.grupo}" não existe.`);
    else out.regras.push({ termo: R.aparar(r.termo), nome: R.aparar(r.nome), grupo: r.grupo });
  });
  if (typeof cfg.pasta_vs === "string" && R.aparar(cfg.pasta_vs) !== "") out.pasta_vs = R.aparar(cfg.pasta_vs);
  return [out, avisos];
}

const paraTexto = (cfg) => JSON.stringify(cfg, null, 2) + "\n";

function deTexto(texto) {
  let v;
  try { v = JSON.parse(texto); } catch (e) { return [null, "Arquivo inválido: " + e.message]; }
  return validar(v);
}

module.exports = { padrao, corValida, validar, paraTexto, deTexto };
