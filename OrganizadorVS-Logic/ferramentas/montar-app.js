// Gera "Organizador de VS.app": node ferramentas/montar-app.js [pasta de saída]
// Junta logic.js, app.js e os módulos da versão Ableton num script só (o core não é copiado para cá).
const fs = require("fs");
const os = require("os");
const path = require("path");
const { execFileSync } = require("child_process");

const AQUI = path.join(__dirname, "..");
const ABLETON = path.join(AQUI, "..", "OrganizadorVS-Ableton");
const MODULOS = {
  regras: path.join(ABLETON, "core/regras.js"), titulo: path.join(ABLETON, "core/titulo.js"),
  planejador: path.join(ABLETON, "core/planejador.js"), config: path.join(ABLETON, "core/config.js"),
  sessao: path.join(ABLETON, "sessao.js"), logic: path.join(AQUI, "logic.js"),
};
const ler = (p) => fs.readFileSync(p, "utf8");

function juntar() {
  const mods = Object.entries(MODULOS).map(([n, p]) => `${JSON.stringify(n)}: function (module, require) {\n${ler(p)}\n}`);
  mods.push(`"padrao.json": function (module) { module.exports = ${ler(path.join(ABLETON, "core/padrao.json"))}; }`);
  return `const MODULOS = {\n${mods.join(",\n")}\n};
const PRONTOS = {};
function require(nome) {
  const n = nome.replace(/^.*\\//, "");
  if (!PRONTOS[n]) { PRONTOS[n] = { exports: {} }; MODULOS[n](PRONTOS[n], require); }
  return PRONTOS[n].exports;
}
${ler(path.join(AQUI, "app.js"))}`;
}

function montar(saida) {
  const alvo = path.join(saida, "Organizador de VS.app");
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "orgvs-"));
  const fonte = path.join(tmp, "app.js");
  fs.writeFileSync(fonte, juntar());
  fs.rmSync(alvo, { recursive: true, force: true });
  execFileSync("/usr/bin/osacompile", ["-l", "JavaScript", "-o", alvo, fonte]);
  fs.rmSync(tmp, { recursive: true });
  const plist = path.join(alvo, "Contents/Info.plist");
  const definir = (chave, json) => execFileSync("/usr/bin/plutil", ["-replace", chave, "-json", JSON.stringify(json), plist]);
  definir("CFBundleDocumentTypes", [{ CFBundleTypeRole: "Viewer", LSHandlerRank: "None", LSItemContentTypes: ["public.folder"] }]);
  execFileSync("/usr/bin/plutil", ["-replace", "CFBundleIdentifier", "-string", "com.organizadorvs.logic", plist]);
  execFileSync("/usr/bin/codesign", ["--force", "--sign", "-", alvo], { stdio: "pipe" }); // o plist mudou
  return alvo;
}

module.exports = { juntar };
if (require.main === module) console.log(montar(process.argv[2] || AQUI));
