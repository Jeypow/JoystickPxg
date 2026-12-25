# Download do JoystickPxg

Baixe a versão mais recente do **JoystickPxg** (`v1.2.0`) para Windows 10 e Windows 11.

::: warning Pré-requisito obrigatório (antes de abrir o JoystickPxg)
O JoystickPxg roda em **AutoHotkey v2.0+**. Se o computador ainda não tem o AutoHotkey v2 instalado, instale-o primeiro (leva menos de 30 segundos):

<div class="dl-prereq-actions">
  <a class="dl-btn-outline" href="https://www.autohotkey.com/download/ahk-v2.exe" target="_blank" rel="noreferrer">Baixar AutoHotkey v2 (Instalador Oficial)</a>
  <a class="dl-btn-link" href="https://www.autohotkey.com/" target="_blank" rel="noreferrer">Site oficial autohotkey.com</a>
</div>
:::

---

## Escolha como baixar (v1.2.0)

<div class="dl-grid">
  <div class="dl-card dl-card-featured">
    <span class="cookbook-step">Recomendado</span>
    <h3>Instalador Windows (.exe)</h3>
    <p>Instala automaticamente em <code>%LOCALAPPDATA%\JoystickPxg</code> sem pedir senha de administrador, cria atalhos com o ícone oficial e preserva seus perfis e imagens em atualizações futuras.</p>
    <div class="dl-meta">Arquivo: <code>JoystickPxg-Setup-v1.2.0.exe</code> • ~2,2 MB</div>
    <a class="dl-btn-primary" href="/JoystickPxg/downloads/JoystickPxg-Setup-v1.2.0.exe" download>
      Baixar Instalador v1.2.0 (.exe)
    </a>
  </div>

  <div class="dl-card">
    <span class="cookbook-step">Portátil</span>
    <h3>Pacote Portátil (.zip)</h3>
    <p>Não precisa instalar: basta extrair o ZIP em qualquer pasta do computador (ex.: <code>Documentos\JoystickPxg</code>) e dar duplo clique em <code>JoystickPxg.ahk</code>.</p>
    <div class="dl-meta">Arquivo: <code>JoystickPxg-v1.2.0-portable.zip</code> • ~390 KB</div>
    <a class="dl-btn-outline" href="/JoystickPxg/downloads/JoystickPxg-v1.2.0-portable.zip" download>
      Baixar Portátil v1.2.0 (.zip)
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
1. Clique em **Baixar Instalador v1.2.0 (.exe)** acima.
2. Execute o `JoystickPxg-Setup-v1.2.0.exe`.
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

## Novidades da versão v1.2.0

- **Nova interface moderna em WebView2 (`WebViewToo`):** layout inspirado no PokeXGames (pós-2022) rodando 100% offline dentro do AutoHotkey v2, com fallback automático para a janela clássica caso o WebView2 não esteja disponível.
- **Acessibilidade — Tema Escuro e Claro:** botão de alternância rápida (`☀ Claro` / `☾ Escuro`) na barra de título, com alto contraste e preferência salva automaticamente em `settings.json`.
- **Menu de contexto nas pastas e widgets:** clique com o botão direito (ou no botão `⋮`) em qualquer grupo ou widget para exibir/ocultar, ativar/desativar hotkeys, mover entre grupos, trocar ícones, renomear, duplicar ou excluir.
- **Captura direta de teclas no inspetor:** botões **Capturar** para gatilhos do teclado, teclas de ação e passos de macro (incluindo `Tap`, `Aguardar ms`, `Down`, `Up` e `Clique de Mouse`).

> Código-fonte completo da tag `v1.2.0`: [Baixar código-fonte no GitHub (.zip)](https://github.com/Jeypow/JoystickPxg/archive/refs/tags/v1.2.0.zip)
