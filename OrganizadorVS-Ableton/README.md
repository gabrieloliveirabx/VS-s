# Organizador de VS para Ableton Live

O Organizador de VS coloca os seus VS (stems/multitracks) no set que está
aberto no Ableton Live. Ele renomeia e colore as tracks por grupo (Click e
guia, Bateria, Baixo…), coloca uma música depois da outra e cria um marcador
"1 - Nome da música" no início de cada uma.

Precisa do **Ableton Live 12 Suite** (ou Standard com Max for Live). Funciona
no Mac e no Windows.

> **Primeira versão, ainda em teste.** Salve o set antes de usar.

---

## 1. Instalar (só uma vez)

> **Se o dispositivo não abrir** (o Live pede o Max ou mostra o dispositivo
> vazio), instale o Max e mostre ao Live onde ele está:
>
> 1. Baixe e instale o Max em <https://cycling74.com/downloads>.
> 2. No Live, abra **Settings › File & Folder**.
> 3. Em **Max Application**, clique em **Browse** e escolha o Max que você
>    instalou.
>
> O dispositivo também **não carrega sem um dispositivo de áudio** no Live.
> Confira em **Settings › Audio** se há uma placa de som (ou a saída do
> próprio computador) escolhida em **Audio Output Device**.

1. Copie a pasta **OrganizadorVS-Ableton** inteira para um lugar fixo, por
   exemplo **Documentos**. Os arquivos precisam ficar juntos: o
   `Organizador de VS.amxd` usa os arquivos `.js` que estão ao lado dele.
2. Abra o Live e arraste o arquivo **Organizador de VS.amxd**, pelo
   Finder/Explorer, para a track **Master** (ou para qualquer track de áudio).
   O dispositivo não altera o som.
3. Dica: arraste o dispositivo para o seu **Navegador › Places** para achá-lo
   mais rápido da próxima vez.

## 2. Usar

1. **Acerte o BPM do set antes** (veja "Limitações").
2. Extraia o zip da música (dois cliques) e arraste a **pasta** para o quadrado
   da esquerda, ou clique em **Escolher pasta…**. Repita para cada música.
3. Confira a lista. Áudios que o Organizador não reconheceu vão para o grupo
   **Outros** (cinza) com o próprio nome do arquivo.
4. Clique em **Incluir na sessão**.

As músicas entram sempre **depois** de todo áudio que já está no set, 10
segundos uma da outra. Na segunda vez em diante, ele reaproveita as tracks que
já criou (a guitarra da música 2 vai para a mesma track da guitarra da música 1).

### Onde ficam os áudios

O Organizador copia os áudios para `Música/Organizador de VS/VS/1 - Nome da música/`.
Os arquivos originais não são alterados. Para levar os áudios para
dentro da pasta do projeto, use **Arquivo › Reunir tudo e salvar** (Collect All
and Save) no Live.

## 3. Configuração

Clique em **Configuração…**: abre o arquivo `config.json` num editor de texto.
É o mesmo formato da versão Reaper (dá para copiar um arquivo de lá para cá).
Ali você muda o espaço entre músicas, os artistas que não devem entrar no
título, os grupos (nome e cor) e as regras (palavra → nome da track → grupo).
Por exemplo, para o "Vocal" parar de cair em Outros, crie um grupo "vozes" e a
regra `{ "termo": "vocal", "nome": "Vocal", "grupo": "vozes" }`.
Salve o arquivo; vale a partir da próxima pasta.

Opcional: `"pasta_vs": "/caminho/para/outra/pasta"` muda onde os áudios são copiados.

## 4. Limitações (o que o Live não deixa um dispositivo fazer)

- **Sem pastas de grupo.** O Live não deixa dispositivos agruparem tracks; os
  grupos ficam só na cor e na ordem das tracks.
- **Desfazer é passo a passo.** O Cmd+Z/Ctrl+Z desfaz uma ação de cada vez (cada
  track, cada áudio). Se algo der errado, o mais fácil é fechar sem salvar.
- **Não mude o BPM depois.** Os áudios tocam no andamento original (sem warp),
  mas o Live guarda o início de cada um em tempos musicais: se o BPM mudar
  depois, as músicas mudam de lugar e podem se sobrepor. Com automação de
  andamento as posições também saem erradas.
- **Não renomeie os clips.** O Organizador reconhece os áudios dele pelo nome
  do clip ("1 - Nome da música").
- **Windows:** por enquanto só WAV e AIFF. No Mac também FLAC, MP3, OGG e M4A.
- Ainda não há tela de **dúvidas** nem de **configurações** como no Reaper.

---

## Para desenvolvedores

```
OrganizadorVS-Ableton/
  Organizador de VS.amxd   gerado por ferramentas/montar-device.js (não editar à mão)
  organizador.js           [node.script]: títulos, regras, plano, cópia
  organizador_live.js      [js] (ES5): lê e altera o set pelo Live Object Model
  sessao.js                set do Live <-> planejador (puro, testado)
  arquivos.js              listagem, duração (cabeçalho WAV/AIFF, afinfo no Mac)
  core/                    porte para JS de OrganizadorVS/core (manter os dois iguais)
  tests/                   node --test tests/*.test.js
```

Fluxo: `incluir` → node envia `lerSessao` → js responde `sessao <json>` →
node planeja e copia → envia `executar <json>` → js cria tracks, clips e
marcadores → responde `feito <json>`.
