# Organizador de VS para Reaper

O Organizador de VS coloca os seus VS (stems/multitracks) na sessão que está
aberta no Reaper. Ele já deixa tudo renomeado, separado em pastas coloridas
(Click e guia, Bateria, Baixo…) e posicionado, uma música depois da outra,
com um marcador "1 - Nome da música" no início de cada uma.

Funciona no **Windows 10 ou 11** e no **Mac** (Intel ou Apple M1/M2/M3/M4).
Não precisa instalar mais nada além do Reaper. Não precisa de SWS nem de
outras extensões.

---

## 1. Instalar (só uma vez)

1. Baixe a pasta **OrganizadorVS** inteira.
2. Abra o Reaper.
3. No menu **Options**, clique em **Show REAPER resource path in explorer/finder**.
   Vai abrir uma pasta do Reaper.
4. Dentro dela, abra a pasta **Scripts**.
5. Copie a pasta **OrganizadorVS** inteira para dentro de **Scripts**.
   Fica assim: `Scripts/OrganizadorVS/OrganizadorVS.lua`
6. Volte ao Reaper. No menu **Actions**, clique em **Show action list**.
7. Clique no botão **New action** e depois em **Load ReaScript…**
8. Escolha o arquivo **OrganizadorVS.lua** (dentro de `Scripts/OrganizadorVS`).
9. Pronto! A ação **Script: OrganizadorVS.lua** aparece na lista.
   Clique duas vezes nela para abrir.

> **Dica:** para abrir mais rápido, clique com o botão direito em uma barra de
> ferramentas do Reaper, escolha **Customize toolbar…**, clique em **Add…** e
> procure por "OrganizadorVS".

---

## 2. Usar

### Antes de começar

**Salve o projeto** (Arquivo › Salvar projeto). Os áudios são copiados para
uma pasta chamada **VS**, ao lado do arquivo do projeto. Se você esquecer, o
Organizador avisa e oferece salvar.

### Passo a passo

1. Abra o Organizador de VS.
2. **Arraste** para a janela o zip (ou a pasta) de cada música. Pode arrastar
   vários de uma vez. Também dá para clicar em **Escolher zip…**.
3. Confira a lista na tela **Incluir VS**:
   - o **título** de cada música pode ser corrigido clicando nele;
   - use as **setas** para mudar a ordem;
   - use o **X** para tirar uma música da lista;
   - clique em **Ver tracks** para ver para onde vai cada áudio.
4. Se aparecer um número amarelo na aba **Dúvidas**, abra-a. Ali ficam só os
   áudios que o Organizador não reconheceu. Para cada um, escolha o **grupo**
   e o **nome**. Deixe marcado **Lembrar como regra** para que da próxima vez
   ele já saiba. Depois clique em **Aplicar respostas**.
5. Clique em **Incluir na sessão**.

Se a sessão já tiver outros áudios (que não vieram do Organizador), ele
pergunta se as músicas devem começar **depois** deles.

### Desfazer

Errou? Aperte **Ctrl+Z** (no Mac, **Cmd+Z**) uma vez. Toda a inclusão é
desfeita de uma vez, mesmo que tenham sido várias músicas.

> Os áudios copiados para a pasta **VS** do projeto continuam lá depois do
> Ctrl+Z. Se quiser, apague essa pasta pelo Explorer/Finder.

---

## 3. O que o Organizador faz (e o que ele não faz)

**Faz:**

- Copia os áudios para `pasta do projeto/VS/1 - Nome da música/`.
  Os arquivos originais e os zips **não são alterados**.
  Se a pasta já existir, ele cria outra, por exemplo `1 - Nome (2)`.
- Cria uma pasta de tracks colorida para cada grupo, na ordem das
  Configurações.
- Na segunda música em diante, **reaproveita** as tracks que já existem
  (a guitarra da música 2 vai para a mesma track da guitarra da música 1).
- Coloca cada música depois da anterior, com 10 segundos de espaço
  (você pode mudar). A primeira começa no início, se a sessão estiver vazia.
- Todos os áudios de uma música começam exatamente no mesmo ponto.
- Cria o marcador "N - Título", continuando a numeração que já existe.
- Ignora arquivos que não são de áudio (PDF, imagens) e as pastas
  "__MACOSX" que o Mac cria nos zips. Aceita subpastas dentro do zip.

**Não faz:**

- Não muda o BPM do projeto.
- Não mexe em plugins, roteamento, volume ou em tracks que não foram criadas
  por ele. Suas tracks de teclado, voz, etc. continuam exatamente iguais.
- Não estica os áudios se você mudar o BPM depois (eles ficam presos ao tempo
  em segundos).

### Como ele reconhece as tracks

Ele procura palavras no nome de cada arquivo. Por exemplo, `EG 1.wav` tem a
palavra "eg", que é guitarra, então vira a track **Guitarra 1** no grupo
**Guitarras**. O número e o L/R são mantidos ("GTR L" vira "Guitarra L").
O "156 BPM" do nome do click é removido.

Quando duas palavras combinam, vale a mais longa: "Bass Synth" vira
**Baixo Synth**, e não **Baixo**.

Quando nenhuma palavra combina (por exemplo "Vocal" ou "BV", que não têm grupo
na configuração inicial), o áudio vai para a aba **Dúvidas**.

---

## 4. Configurações

Na aba **Configurações** você pode:

- mudar o **espaço** entre as músicas (em segundos);
- informar **artistas conhecidos** (são ignorados no título — por exemplo,
  "FHOP");
- renomear, recolorir (clique no quadradinho de cor), reordenar, criar e
  apagar **grupos**;
- criar, editar, procurar e apagar **regras** (palavra → nome da track →
  grupo);
- **Exportar** a configuração para um arquivo e **Importar** em outro
  computador;
- **Restaurar padrão**.

Clique em **Salvar** para guardar as mudanças.

A configuração fica em:
`pasta do Reaper/Data/OrganizadorVS/config.json`.
As exportações ficam em `pasta do Reaper/Data/OrganizadorVS/exportados/`.

---

## 5. Problemas comuns

| O que aparece | O que fazer |
|---|---|
| "O projeto precisa estar salvo" | Salve o projeto (Arquivo › Salvar projeto) e tente de novo. |
| "Não encontrei o tar.exe" (Windows) | Seu Windows é anterior ao Windows 10. Extraia o zip (botão direito › Extrair tudo) e arraste a **pasta** para a janela. |
| "Não consegui ler o zip" | O download pode estar incompleto. Baixe de novo, ou extraia e arraste a pasta. |
| "O zip contém caminhos que apontam para fora da pasta" | O zip foi montado de um jeito perigoso e foi recusado por segurança. Extraia manualmente e confira os arquivos. |
| "X ilegível" na lista | O Reaper não conseguiu abrir aquele arquivo de áudio. Ele não será incluído. |
| A janela fica parada por alguns segundos | Normal ao extrair zips grandes. Aguarde. |

---

## Para desenvolvedores

```
OrganizadorVS/
  OrganizadorVS.lua   entrada: janela, fila de tarefas (reaper.defer), fluxo de inclusão
  core/               Lua puro, sem API do Reaper (reaproveitável para Ableton/Logic)
    regras.lua        normalização e identificação das tracks
    titulo.lua        título a partir do nome do zip/pasta
    planejador.lua    posições, numeração, tracks a criar/reaproveitar
    json.lua          JSON
  reaper/
    arquivos.lua      zip (tar.exe / ditto / unzip), listagem, cópia em partes
    sessao.lua        leitura e alteração da sessão (etiquetas P_EXT:orgvs_*)
    config.lua        padrões, validação, leitura/gravação, exportar/importar
  ui/                 telas em gfx: incluir, dúvidas, configurações, componentes
  tests/              testes (rodam fora do Reaper, com API simulada)
```

Rodar os testes (Lua 5.3 ou 5.4), a partir da pasta `OrganizadorVS`:

```
lua tests/run.lua
```

Etiquetas usadas na sessão:

- track: `P_EXT:orgvs_tipo` (`grupo` ou `track`), `P_EXT:orgvs_grupo`, `P_EXT:orgvs_nome`
- item: `P_EXT:orgvs_musica` (número), `P_EXT:orgvs_titulo`
