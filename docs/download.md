# Download do JoystickPxg

Baixe a versão mais recente do **JoystickPxg** (`v1.2.1`) para Windows 10 e Windows 11.

::: warning Pré-requisito obrigatório (antes de abrir o JoystickPxg)
O JoystickPxg roda em **AutoHotkey v2.0+**. Se o computador ainda não tem o AutoHotkey v2 instalado, instale-o primeiro (leva menos de 30 segundos):

<div class="dl-prereq-actions">
  <a class="dl-btn-outline" href="https://www.autohotkey.com/download/ahk-v2.exe" target="_blank" rel="noreferrer">Baixar AutoHotkey v2 (Instalador Oficial)</a>
  <a class="dl-btn-link" href="https://www.autohotkey.com/" target="_blank" rel="noreferrer">Site oficial autohotkey.com</a>
</div>
:::

---

## Escolha como baixar (v1.2.1)

<div class="dl-grid">
  <div class="dl-card dl-card-featured">
    <span class="cookbook-step">Recomendado</span>
    <h3>Instalador Windows (.exe)</h3>
    <p>Instala automaticamente em <code>%LOCALAPPDATA%\JoystickPxg</code> sem pedir senha de administrador, cria atalhos com o ícone oficial e preserva seus perfis e imagens em atualizações futuras.</p>
    <div class="dl-meta">Arquivo: <code>JoystickPxg-Setup-v1.2.1.exe</code> • ~2,2 MB</div>
    <a class="dl-btn-primary" href="/JoystickPxg/downloads/JoystickPxg-Setup-v1.2.1.exe" download>
      Baixar Instalador v1.2.1 (.exe)
    </a>
  </div>

  <div class="dl-card">
    <span class="cookbook-step">Portátil</span>
    <h3>Pacote Portátil (.zip)</h3>
    <p>Não precisa instalar: basta extrair o ZIP em qualquer pasta do computador (ex.: <code>Documentos\JoystickPxg</code>) e dar duplo clique em <code>JoystickPxg.ahk</code>.</p>
    <div class="dl-meta">Arquivo: <code>JoystickPxg-v1.2.1-portable.zip</code> • ~390 KB</div>
    <a class="dl-btn-outline" href="/JoystickPxg/downloads/JoystickPxg-v1.2.1-portable.zip" download>
      Baixar Portátil v1.2.1 (.zip)
    </a>
  </div>
</div>

---

## Como instalar em um computador novo (3 passos)

Se você recebeu este link de um amigo, siga exatamente esta ordem:

### Passo 1 — Instalar o AutoHotkey v2
1. Clique em **Baixar AutoHotkey v2 (Instalador Oficial)** no quadro amarelo acima.
2. Execute o arquivo `ahk-v2.exe` e clique em **Install** (pode manter todas as opções padrão).

### Passo 2 — Instalar o JoystickPxg
1. Clique em **Baixar Instalador v1.2.1 (.exe)** acima.
2. Execute o `JoystickPxg-Setup-v1.2.1.exe`.
3. Se o **Windows SmartScreen** exibir o aviso *"O Windows protegeu o computador"* (normal em programas independentes sem assinatura paga), clique em **Mais informações** e depois em **Executar assim mesmo**.
4. Avance até concluir — marque **Criar atalho na Área de Trabalho** se quiser acesso rápido.

### Passo 3 — Abrir e importar um perfil (opcional)
1. Abra o **JoystickPxg** pelo atalho criado.
   - **Importante:** se o seu jogo rodar como Administrador (ex.: `pxgme.exe`), clique com o botão direito no atalho do JoystickPxg e escolha **Executar como administrador** para que o jogo reconheça as teclas e macros.
2. Se um amigo te enviou um arquivo de perfil pronto (`.json`), clique no menu superior **`Perfis → Importar perfil...`**, selecione o arquivo e dê um nome — todos os widgets, grupos, macros e **posições exatas na tela** já vão abrir prontos!

---

## Atualizações futuras (sem perder nada)

Depois de instalado, você **não precisa baixar o instalador toda vez** que sair uma correção:
- O JoystickPxg verifica automaticamente novas versões ao iniciar (ou manualmente em **`Atualizações → Verificar atualizações agora...`**).
- Ao confirmar a atualização, ele atualiza apenas o motor do programa e **mantém 100% intactos** seus perfis (`profiles/`), imagens (`assets/`) e configurações (`settings.json`).

---

## Novidades da versão v1.2.1

- **Correção dos botões laterais do mouse (`XButton1` / `XButton2`):** bloqueada a navegação Back/Forward do WebView2 para impedir que a tela fique branca ou suma ao apertar os botões laterais do mouse.
- **Botões laterais em gatilhos e macros:** agora `XButton1`, `XButton2` e `MButton` (ou apelidos `MX1`/`MX2`/`Mouse4`/`Mouse5`) podem ser usados e capturados diretamente pelo botão **Capturar** tanto como gatilho de widgets/macros quanto como passos de macro.
- **Inclui tudo da `v1.2.0`:** nova interface moderna em WebView2 inspirada no PokeXGames, tema Escuro/Claro acessível e menu de contexto nas pastas e widgets.

> Código-fonte completo da tag `v1.2.1`: [Baixar código-fonte no GitHub (.zip)](https://github.com/Jeypow/JoystickPxg/archive/refs/tags/v1.2.1.zip)
