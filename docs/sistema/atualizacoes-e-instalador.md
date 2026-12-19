# Atualizações Seguras e Instalador

O JoystickPxg foi estruturado para separar o **motor do programa** dos **seus dados pessoais**. Assim, você pode receber correções e novidades sem nunca perder seus perfis, macros ou imagens.

## O que é Atualizado vs o que é Sempre Protegido

| Categoria | Arquivos / Pastas | Na Atualização |
| :--- | :--- | :--- |
| **Motor do Programa** | `JoystickPxg.ahk`, `src/`, `version.json`, `README*.md` | ✅ **Atualizado** para a versão mais nova |
| **Seus Perfis** | `profiles/*.json` | 🛡️ **100% Preservado** (nunca sobrescrito) |
| **Suas Imagens e Ícones** | `assets/**` | 🛡️ **100% Preservado** (nunca sobrescrito) |
| **Suas Preferências** | `settings.json` | 🛡️ **100% Preservado** (nunca sobrescrito) |

---

## Atualização Automática Dentro do App

1. **Verificação ao Iniciar:** sempre que você abre o JoystickPxg, após 2,5 segundos ele consulta silenciosamente o arquivo `version.json` no GitHub (sem travar a inicialização e sem exibir erro se você estiver sem internet).
2. **Aviso Amigável:** se existir uma versão mais nova, aparece uma janela mostrando:
   - Sua versão atual e a nova versão disponível;
   - Resumo das novidades/correções;
   - Confirmação de que `profiles/`, `assets/` e `settings.json` permanecerão intactos.
3. **Atualização em 1 Clique:** ao clicar em **Sim**, o `UpdateManager` baixa o pacote em pasta temporária, substitui apenas os arquivos do motor e reinicia o JoystickPxg automaticamente na nova versão.

### Verificação Manual e Preferência

No menu superior **`Atualizações`** (ou pelo clique direito no ícone da bandeja):
- **`Verificar atualizações agora...`** — consulta o GitHub na hora e informa se você já está atualizado ou se há nova versão.
- **`Verificar automaticamente ao iniciar`** — marque ou desmarque para ligar/desligar o aviso automático na inicialização.
- **`Versão atual: vX.Y.Z`** — mostra rapidamente qual versão está rodando.

---

## Para Quem Publica Novas Versões (Mantenedor)

### 1. Publicar uma Nova Versão para o Atualizador do App

Sempre que corrigir um bug ou adicionar uma função:
1. Abra `version.json` na raiz do repositório e incremente `"version"` (ex.: `"1.0.0"` → `"1.0.1"`) e atualize `"notes"`.
2. Faça o commit e envie (`git push`) para o GitHub.
3. Assim que qualquer usuário abrir o JoystickPxg (ou clicar em *Verificar atualizações agora*), o aviso aparecerá automaticamente!

### 2. Gerar Pacote Portátil (ZIP) e Instalador (`.exe`)

Execute o script de empacotamento no PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\build_release.ps1
```

O script lê automaticamente a versão em `version.json` e gera tudo em uma pasta própria dentro de `installer/vX.Y.Z/` (ignorada pelo Git):
- **`installer/vX.Y.Z/JoystickPxg-vX.Y.Z-portable.zip`**: pacote portátil limpo, sem `profiles/*.json` nem `settings.json` locais.
- **`installer/vX.Y.Z/JoystickPxg-Setup-vX.Y.Z.exe`**: instalador do Windows compilado automaticamente quando o **Inno Setup 6 (`ISCC.exe`)** estiver instalado na máquina (usando `installer/JoystickPxg.iss`, que exibe `JoystickPxg "vX.Y.Z"` e protege `profiles/`, `assets/` e `settings.json`).
