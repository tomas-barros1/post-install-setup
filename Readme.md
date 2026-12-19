# 🚀 Post-Install Setup (Arch Linux & Windows)

Scripts automatizados e modulares de pós-instalação para **Arch Linux** (Wayland / WSL) e **Windows** (PowerShell).

---

## 🐧 Arch Linux (interativo com `gum` ou não interativo)

Por padrão o instalador é **interativo**: basta rodar o script e escolher as opções na interface do **`gum`**. Para automação (VM, testes, reinstalações) há flags — veja [Flags e variáveis](#flags-e-variáveis).

### 💿 Guia do `archinstall` (Recomendações na Instalação Base)

Caso você instale o Arch Linux utilizando o instalador oficial **`archinstall`**, siga estas orientações para garantir uma base limpa:

- **Type / Profile:** Escolha **`Minimal`** (Hyprland, Sway ou Noctalia via este script).
- **Network Configuration (Rede) — ⚠️ MUITO IMPORTANTE:**
  - Escolha uma instalação **minimalista** de rede. O script usa **`iwd` + `impala`** para Wi‑Fi (o próprio `iwd` faz o DHCP) e **`systemd-resolved`** só para DNS, e desativa o `NetworkManager` (o `systemd-networkd` só fica ativo para o DHCP do cabo, quando a conexão durante a instalação é cabeada).
  - ❌ **NUNCA escolha _"Copy ISO configuration"_**: essa opção copia as regras temporárias do `systemd-networkd` da ISO, causando conflitos crônicos de sysctl, DNS e disputa de interface.
- **Audio Server:** Pode deixar em branco; o script instala e habilita **PipeWire + WirePlumber** de forma explícita.
- **Driver Gráfico:** Escolha o driver correspondente ao seu hardware (ex: `AMD / ATI (open-source)`, `Intel` ou `Nvidia`).
- **Additional Packages:** Adicione pelo menos **`git`** e **`curl`**.
- **User Account:** Crie seu usuário e adicione-o como **sudo / wheel**.

---

### 1. Clonar e Executar

```bash
git clone https://github.com/tomas-barros1/post-install-setup.git
cd post-install-setup
chmod +x install.sh
./install.sh
```

Simular sem alterar nada (mostra perfil e lista de pacotes):

```bash
./install.sh --profile hyprland --dry-run
```

---

### Flags e variáveis

| Flag | Efeito |
| --- | --- |
| `-p, --profile NOME` | `hyprland`, `hyprland-noctalia`, `sway` ou `wsl` |
| `-y, --yes` | Não pergunta nada, aceita os padrões (exige `--profile`) |
| `--dry-run` | Mostra o plano e sai |
| `--[no-]chaotic` | Chaotic AUR |
| `--[no-]gaming` | Setup de jogos (a GPU é detectada: AMD, Intel ou NVIDIA) |
| `--[no-]mirrors` | Otimizar mirrors com `reflector` |
| `--[no-]autologin` | Greeter com/sem login automático |
| `--[no-]git` | Configuração do Git |

Exemplo não interativo: `GIT_USER_NAME="Fulano" GIT_USER_EMAIL=f@x.com ./install.sh -y -p hyprland --no-gaming`

Variáveis de ambiente opcionais: `DOTFILES_REPO`, `DOTFILES_DIR`, `POST_INSTALL_LOCALE` (padrão `pt_BR.UTF-8`), `POST_INSTALL_TIMEZONE` (padrão `America/Sao_Paulo`), `POST_INSTALL_REGDOM` (padrão `BR`), `POST_INSTALL_MIRROR_COUNTRIES`, `POST_INSTALL_WIRED_NETWORKD`, `GIT_USER_NAME`, `GIT_USER_EMAIL`, `POST_INSTALL_LOGFILE`.

---

### 2. O que acontece durante a execução interativa?

Ao rodar `./install.sh`, o script:

1. Verifica os pré-requisitos (`git`, `curl`) e instala o `gum` automaticamente se necessário.
2. Abre um menu interativo para você selecionar o seu ambiente:
   - **Hyprland**: Hyprland + Waybar + Walker + Regreet + Catppuccin
   - **Hyprland (Noctalia)**: Hyprland integrado com a suíte Noctalia Shell
   - **Sway**: Sway WM + Waybar + Walker + Regreet
   - **Arch WSL**: Ambiente Arch WSL focado em ferramentas de desenvolvimento CLI
3. Nos perfis **window manager** (`Hyprland`, `Hyprland (Noctalia)` e `Sway`), o script:
   - Instala **`iwd`**, **`impala`** e `wireless-regdb` (e define o regdomain, padrão `BR`).
   - Masca o **`NetworkManager`** e habilita `iwd` (puro) e `systemd-resolved` (DNS, que o `iwd` usa por padrão). Cabo: o `iwd` não cuida de ethernet, então com `POST_INSTALL_WIRED_NETWORKD=auto` (padrão) o DHCP cabeado via `systemd-networkd` é mantido se a rota padrão da instalação passa por uma interface cabeada; use `true` ou `false` para forçar. **A troca de rede só vale a partir do próximo boot**, e é feita por último para não interromper downloads.
   - Aplica ajustes para tentar desativar o **power save do Wi‑Fi** (o tweak do `iwlwifi` só se houver placa Intel).
   - Configura o **UFW** (`deny incoming` / `allow outgoing`, SSH só se o `sshd` estiver habilitado) e habilita o `ufw.service` para persistir no boot.
   - Habilita o **Bluetooth** (`bluetooth.service`) sem iniciar o applet do Blueman junto com a sessão.
   - Habilita o **PipeWire/WirePlumber** para áudio.
4. Pergunta interativamente (com confirmação visual):

   - Se deseja habilitar o **Chaotic AUR** (binários pré-compilados do AUR).
   - Se deseja instalar o setup de **Jogos** (Steam nativo via Pacman + Multilib, Vulkan Radeon, Lutris, GameMode, LACT, GOverlay).
   - Se deseja configurar o seu **perfil do Git** (Nome, E-mail e Delta pager).
   - Se deseja otimizar os **mirrors** com `reflector` e (nos perfis com greeter) o **login automático**.

5. Mostra uma caixa de confirmação estilizada antes de iniciar o processo.
6. Cria os diretórios XDG `~/Downloads`, `~/Documentos`, `~/Imagens`, `~/Músicas`, `~/Vídeos` e `~/Projetos` e, nos perfis gráficos, os adiciona como bookmarks do **Nautilus**.
7. Configura os agentes de IA instalados com **ai-memory** (memória de longo prazo) e **RTK** (otimização de comandos), incluindo Codex, OpenCode, Cursor, Copilot CLI, Antigravity CLI, Gemini CLI e Claude Code quando presentes, e registra o MCP do ai-memory no **Zed** (`ai-memory install-mcp --client zed`; o Zed só tem MCP, sem hooks de captura). A instalação e os hooks do pacman usam o **mesmo script** (`/usr/local/bin/ai-agents-refresh`), então a detecção dos agentes é idêntica nos dois casos.
8. Instala dois hooks do pacman:
   - `ai-agents-refresh.hook` (pós-transação): roda quando um agente, o **RTK** ou o **Zed** é **instalado pela primeira vez** (integra ai-memory + RTK a ele; no Zed, só o MCP) e quando `ai-memory` ou `opencode` são instalados/atualizados. Se o `ai-memory` foi atualizado, o serviço de usuário é reiniciado (o binário novo aplica as migrações do banco); quando só o `ai-memory` está na transação, o RTK não é reaplicado. Roda ~45 s depois da transação (via `systemd-run`) e loga em `/var/log/ai-agents-refresh.log`.
   - `ai-memory-backup.hook` (pré-transação): faz backup do ai-memory antes de atualizá-lo, em `~/.local/share/ai-memory-backups/` (mantém os 5 mais recentes). As migrações do banco só andam para frente: um binário antigo não abre dados já migrados.

   **Por que upgrades de agentes/RTK não disparam refresh:** os hooks gravados nos agentes são comandos nativos (`rtk hook claude`, `ai-memory hook --event ...`) que chamam o binário instalado, então atualizar o binário já basta. O refresh só é necessário quando o ai-memory é atualizado, quando um agente (ou o RTK) é instalado ou quando o OpenCode muda de versão (o ai-memory escolhe o plugin V1/V2 no setup; o plugin do RTK exige OpenCode 1.18.29+). Se um upgrade do RTK mudar o formato do que ele grava nos agentes, rode `sudo /usr/local/bin/ai-agents-refresh` manualmente.
9. Aplica higiene/manutenção do sistema: limita o cache do pacman (`paccache`), limita o journal a 500 MB. Não configura swap/zram nem `fstrim.timer`.
10. Ajusta o `pacman.conf` (`Color`, `ILoveCandy`, `ParallelDownloads = 10`) e o `makepkg.conf` (`MAKEFLAGS=-j$(nproc)`).

### Comportamento e segurança

- **Etapas não-críticas não derrubam o script**: se uma falhar, ela vai para a lista de falhas do resumo final e as demais continuam. Só a atualização/instalação dos pacotes oficiais aborta tudo.
- **Pode rodar de novo**: arquivos de `/etc` só são reescritos se o conteúdo mudou, sempre com backup `*.bak.<data>`.
- **Dotfiles**: o `stow` **nunca usa `--adopt`**. Se um arquivo existente conflita, ele é movido para `*.bak.<data>` e o link é criado; o repositório de dotfiles não é modificado.
- **AUR**: os pacotes são instalados com `--noconfirm` (PKGBUILDs não são revisados) e pacotes `-git` compilam o HEAD do upstream.
- **Autologin**: o `initial_session` do greetd entra sem senha — só recomendado com disco criptografado. Nele o `gnome-keyring` não é destravado (só no login pelo regreet). Use `--no-autologin` para desativar.
- **Log**: `~/post-install-*.log` contém as mensagens do script **e** a saída do pacman/yay.

### Se o Wi‑Fi não conectar depois do reboot

```bash
impala                 # TUI do iwd
iwctl station wlan0 connect "NOME_DA_REDE"
systemctl status iwd systemd-resolved
```

Para voltar ao NetworkManager: `sudo systemctl unmask NetworkManager && sudo systemctl enable --now NetworkManager` (e desabilite o `iwd`).

> 💡 **ai-memory + RTK:** os pacotes `ai-memory-bin` e `rtk-bin` vêm do AUR. O `ai-memory` roda como serviço de usuário (`ai-memory.service`) em `127.0.0.1:49374`; o `rtk` é configurado globalmente para cada agente detectado. Para reaplicar as integrações manualmente (ex.: depois de instalar um agente fora do pacman), rode `sudo /usr/local/bin/ai-agents-refresh` (ou `sudo /usr/local/bin/ai-agents-refresh --restart` para reiniciar o serviço antes). Se o WSL ainda não estiver com systemd (o `/etc/wsl.conf` só vale após `wsl --shutdown`), o setup do ai-memory roda com `--no-service`; depois do reinício rode `sudo /usr/local/bin/ai-agents-refresh --restart` para subir o serviço. Os hooks gravam o caminho absoluto do binário: se houver um `ai-memory` em `~/.local/bin` sombreando o do pacote (`/usr/bin`), o refresh avisa no log. Se o `~/.claude` (ou similar) ou o `~/.config/zed/settings.json` vier dos seus dotfiles via `stow`, o setup escreve através do symlink e o repositório de dotfiles fica com alterações pendentes.

---

## 🪟 Windows (PowerShell)

O script para Windows instala automaticamente os gerenciadores **Winget** e **Chocolatey**, ferramentas de desenvolvimento, terminal moderno, runtimes do Visual C++ e utilitários essenciais.

### ⚠️ Requisitos

1. Abra o **PowerShell** como **Administrador** (botão direito no Menu Iniciar ou Terminal -> _Executar como Administrador_).
2. O Windows bloqueia por padrão scripts locais devido à `ExecutionPolicy`. Para rodar **sem bloqueios e sem frescura**, use a flag `-ExecutionPolicy Bypass`.

---

### ⚡ Como Executar no Windows (Sem Frescura)

Parâmetros opcionais: `-InstallWsl` (habilita o WSL2 e instala o Arch — depois rode `./install.sh --profile wsl` dentro dele), `-SkipTweaks` (não altera extensões/tema/busca/Photo Viewer), `-SkipUpgrade` (não roda `winget upgrade --all`), `-GitUserName` e `-GitUserEmail` (configuração do Git), `-DotfilesPath` e `-DotfilesRepoUrl` (caminho/URL dos dotfiles), `-PowerShellModules` (módulos do PowerShell 7, ex: `@('PSReadLine','PSFzf')`) e `-NeovimConfigPath` (caminho da config do astro-nvim). Ao final o script lista os itens que falharam.

#### Opção A — Executar direto em uma única linha (Recomendado):

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\windows\post-install.ps1
```

#### Opção B — Liberar a sessão atual do PowerShell e rodar:

```powershell
Set-ExecutionPolicy Bypass -Scope Process -Force
.\windows\post-install.ps1
```

> 💡 **Dica (Arquivo baixado da Web):** Se você baixou o repositório em arquivo `.zip` pela internet e o Windows bloqueou os scripts, desbloqueie com:
>
> ```powershell
> Unblock-File .\windows\post-install.ps1
> ```

---

### 📦 O que o script do Windows instala?

- **Gerenciadores de Pacotes:** `Winget`, `Chocolatey` e `Scoop`.
- **Desenvolvimento:** Git, Visual Studio Community, Docker Desktop, Neovim, Python 3.14, Python Launcher, FFmpeg, Yaak, Go, Rust, Node.js LTS, PowerToys.
- **Terminal & Shell:** Windows Terminal, PowerShell 7, Starship, fzf, zoxide, bat, delta, ripgrep (rg), fd, eza, lazygit, lazydocker, Cascadia Code Nerd Font, JetBrains Mono Nerd Font.
- **Módulos do PowerShell 7:** `PSReadLine` e `PSFzf` (instalados da PowerShell Gallery).
- **Aplicações & Utilitários:** Spotify, Steam, MSI Afterburner + RTSS, Helium, SumatraPDF, 7-Zip, VLC, Notepad++, Paint.NET, qBittorrent, Revo Uninstaller, f.lux, Handy, yt-dlp.
- **Runtimes & Sistema:** Pacotes redistribuíveis Microsoft Visual C++ (2005, 2008, 2010, 2012, 2013 e 2015-2022, x86/x64).
- **Configurações aplicadas:**
  - **Git:** pede nome e e-mail. Enter aceita os valores de `-GitUserName` e `-GitUserEmail` ou, na ausência deles, a identidade global atual. A configuração do `delta` e do `zdiff3` é opcional.
  - **Dotfiles:** procura o repositório em `-DotfilesPath` (padrão: `~/Desktop/dotfiles`). Se a pasta não existir, pergunta se deseja clonar e solicita a URL e o destino. `-DotfilesRepoUrl` sugere a URL, mas não dispensa a confirmação. Copia `Microsoft.PowerShell_profile.ps1` e procura o `settings.json` do Windows Terminal em caminhos que contenham `terminal`.
  - **Neovim:** copia a pasta do astro-nvim para `%LOCALAPPDATA%\nvim`.
  - **Sistema:** extensões e arquivos ocultos visíveis, tema escuro, busca sem sugestões do Bing e restauração do clássico **Windows Photo Viewer**.

---

## 📁 Estrutura do Projeto

```
post-install-setup/
├── install.sh                     # Ponto de entrada (interativo com gum ou via flags)
├── .github/workflows/lint.yml     # CI: ShellCheck, shfmt, perfis (Arch) e testes PowerShell
├── .gitignore                     # Logs, backups e arquivos de agentes
├── tests/
│   ├── check-windows.ps1          # Valida sintaxe e configuração do Git sem executar o instalador
│   └── check-packages.sh          # Valida perfis e existência dos pacotes (rodado num container Arch)
├── .shellcheckrc                  # Exceções para arquivos carregados via source
├── .editorconfig                  # Padronização de indentação/fim de linha
├── LICENSE                        # Licença MIT
├── lib/                           # Módulos reutilizáveis (Core)
│   ├── log.sh                     # Cores ANSI, logging e sumário final
│   ├── checks.sh                  # Validação de Arch, root, rede, disco, dependências, gum e sudo keepalive
│   ├── packages.sh                # Pacman, Yay, Chaotic-AUR, mirrors, pacman.conf/makepkg.conf
│   ├── network.sh                 # iwd, systemd-resolved, regdomain, power save do Wi‑Fi e UFW
│   ├── system.sh                  # Locale, dotfiles (stow), Docker, Fish, Git, Bluetooth, áudio, manutenção, agentes de IA, Greeter, Gaming, XDG/Bookmarks
│   ├── ai-agents-refresh.sh       # Script que integra ai-memory/RTK (usado no install e nos hooks)
│   ├── ai-agents-refresh.hook     # Hook do pacman (pós-transação)
│   └── ai-memory-backup.hook      # Hook do pacman (backup pré-upgrade do ai-memory)
├── profiles/                      # Definições de pacotes por ambiente
│   ├── base.env                   # Pacotes CLI universais
│   ├── desktop.env                # Pacotes GUI compartilhados
│   ├── wayland-wm.env             # Stack compartilhado de WMs Wayland (Fcitx, Foot, Walker, etc.)
│   ├── hyprland.sh                # Perfil Hyprland padrão
│   ├── hyprland-noctalia.sh       # Perfil Hyprland com Noctalia
│   ├── sway.sh                    # Perfil Sway WM
│   └── wsl.sh                     # Perfil Arch WSL
├── config/                        # Arquivos de configuração estáticos
│   └── greeter/                   # Configs de login (Greetd / ReGreet); @USER@ é substituído pelo seu usuário
└── windows/                       # Automação Windows PowerShell
    ├── post-install.ps1           # Script de pós-instalação do Windows
    └── Restore_Windows_...reg     # Tweaks do registro para o Photo Viewer
```
