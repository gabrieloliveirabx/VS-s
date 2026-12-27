# Organizador de VS para Logic Pro

O Organizador de VS monta o show inteiro para o Logic Pro a partir das pastas
dos seus VS (stems/multitracks): dá nome às tracks, separa por pastas de grupo
(Click e guia, Bateria, Baixo…), coloca uma música depois da outra e cria um
marcador "1 - Nome da música" no início de cada uma.

Só para Mac. Feito e testado com o Logic Pro 11.0.1.

> **Primeira versão, ainda em teste.**

---

## 1. Instalar

Copie o **Organizador de VS.app** para a pasta **Aplicativos**. Não precisa
instalar mais nada.

Se o Mac disser que não pode verificar o aplicativo, vá em **Ajustes do Sistema ›
Privacidade e Segurança** e clique em **Abrir Mesmo Assim**. Na primeira vez, o
Mac também pode pedir permissão para acessar as pastas: clique em **Permitir**.

## 2. Usar

1. Extraia os zips das músicas (dois cliques em cada um).
2. Selecione as pastas de **todas** as músicas do show e arraste para o ícone do
   Organizador. Ou abra o aplicativo e clique em **Escolher pastas…**.
3. Confira a ordem e os títulos e clique em **Montar show**.
4. Clique em **Abrir no Logic**. O projeto abre só com os marcadores. Se o Logic pedir
   para criar uma track, clique em **Create** (Criar); depois você pode apagá-la.
5. **Nesse mesmo projeto**, vá em **File › Import › Final Cut Pro XML**
   (Arquivo › Importar) e escolha o arquivo **2 - Importar no Logic.fcpxml**, na
   pasta que apareceu no Finder.
6. Salve o projeto. Marque a opção de **copiar os arquivos de áudio** para dentro
   do projeto; sem ela, não apague nem mova a pasta do show.

Áudios que o Organizador não reconheceu vão para o grupo **Outros**, com o
próprio nome do arquivo.

### Onde ficam os arquivos

Em `Música/Organizador de VS/Logic/Show <data>/`. Os áudios originais não são
alterados. MP3, M4A e FLAC viram WAV, e todos os áudios ficam na mesma taxa de
amostragem (a mais comum entre eles).

## 3. Configuração

Abra o aplicativo e clique em **Configuração…**. É o mesmo `config.json` da versão
Ableton: espaço entre músicas, artistas que não entram no título, grupos e regras
(palavra → nome da track → grupo). As cores não são usadas no Logic.

## 4. Limitações

- **O show é montado de uma vez.** O Logic não deixa outro programa mexer num
  projeto aberto. Importar uma segunda vez no mesmo projeto cria pastas repetidas.
  Para acrescentar uma música, monte o show de novo num projeto novo.
- **Sem cores.** As pastas recebem um número na frente ("1 Click e guia") porque
  o Logic as coloca em ordem alfabética. Dentro delas a ordem também é alfabética.
- **O projeto abre em 120 BPM.** Os áudios tocam no andamento original, mas não
  mude o BPM depois de importar: as músicas podem sair do lugar.
- **"Fim do show".** É uma região curta e silenciosa no fim da última track. Ela faz o
  projeto ir até a última música; sem ela, o Logic pode parar de tocar antes.
- **O espaço entre as músicas** pode ficar até 1 segundo maior, porque cada música
  começa num segundo exato.

---

## Para desenvolvedores

```
OrganizadorVS-Logic/
  Organizador de VS.app    gerado por ferramentas/montar-app.js (não editar à mão)
  app.js                   telas e arquivos (JavaScript for Automation)
  logic.js                 plano -> .fcpxml e .mid (puro, testado)
  tests/                   node --test tests/*.test.js
```

As regras, os títulos e o planejador vêm de `OrganizadorVS-Ableton/` na hora de
montar. Depois de mudar qualquer um deles: `node ferramentas/montar-app.js`.
