# 🚀 Post-Install Setup (Arch Linux & Windows)

Scripts automatizados e modulares de pós-instalação para **Arch Linux** (Wayland / WSL) e **Windows** (PowerShell).

---

## 🐧 Arch Linux (interativo com `gum` ou não interativo)

Por padrão o instalador é **interativo**: basta rodar o script e escolher as opções na interface do **`gum`**. Para automação (VM, testes, reinstalações) há flags — veja [Flags e variáveis](#flags-e-variáveis).

### 💿 Guia do `archinstall` (Recomendações na Instalação Base)

Caso você instale o Arch Linux utilizando o instalador oficial **`archinstall`**, siga estas orientações para garantir uma base limpa:

- **Type / Profile:** Escolha **`Minimal`** (Hyprland ou Noctalia via este script).
- **Network Configuration (Rede):** configure a rede no `archinstall` como preferir. Os perfis gráficos instalam e habilitam o NetworkManager (desabilitando `iwd`/`systemd-networkd` a partir do próximo boot, então pode ser preciso reconectar o Wi‑Fi) e instalam `wlctl-bin` (AUR), um TUI para Wi‑Fi, Ethernet e VPN que usa o NetworkManager. Ele precisa do serviço NetworkManager ativo. [wlctl](https://github.com/aashish-thapa/wlctl).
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
| `-p, --profile NOME` | `hyprland`, `hyprland-noctalia` ou `wsl` |
| `-y, --yes` | Não pergunta nada; Chaotic AUR, gaming e autologin ficam desligados (exige `--profile`) |
| `--dry-run` | Mostra o plano e sai |
| `--[no-]chaotic` | Chaotic AUR |
| `--[no-]gaming` | Setup de jogos (a GPU é detectada: AMD, Intel ou NVIDIA) |
| `--[no-]autologin` | Greeter com/sem login automático (desligado por padrão) |
| `--[no-]git` | Configuração do Git |

Exemplo não interativo: `GIT_USER_NAME="Fulano" GIT_USER_EMAIL=f@x.com ./install.sh -y -p hyprland --no-gaming`

Variáveis de ambiente opcionais: `DOTFILES_REPO`, `DOTFILES_DIR`, `POST_INSTALL_LOCALE` (padrão `pt_BR.UTF-8`), `POST_INSTALL_TIMEZONE` (padrão `America/Sao_Paulo`), `GIT_USER_NAME`, `GIT_USER_EMAIL`, `POST_INSTALL_LOGFILE`.

---

### 2. O que acontece durante a execução interativa?

Ao rodar `./install.sh`, o script:

1. Verifica os pré-requisitos (`git`, `curl`) e instala o `gum` automaticamente se necessário.
2. Abre um menu interativo para você selecionar o seu ambiente:
   - **Hyprland**: Hyprland + Waybar + Walker + Regreet + Catppuccin
   - **Hyprland (Noctalia)**: Hyprland integrado com a suíte Noctalia Shell
   - **Arch WSL**: Ambiente Arch WSL focado em ferramentas de desenvolvimento CLI
3. Nos perfis **window manager** (`Hyprland` e `Hyprland (Noctalia)`), o script:
   - Instala o **wlctl** para gerenciar Wi‑Fi, Ethernet e VPN pelo terminal via NetworkManager.
   - Configura o **UFW** (`deny incoming` / `allow outgoing`, SSH só se o `sshd` estiver habilitado) e habilita o `ufw.service` para persistir no boot.
   - Habilita o **Bluetooth** (`bluetooth.service`) sem iniciar o applet do Blueman junto com a sessão.
   - Habilita o **PipeWire/WirePlumber** para áudio.
4. Pergunta interativamente (com confirmação visual):

   - Se deseja habilitar o **Chaotic AUR** (binários pré-compilados do AUR).
   - Se deseja instalar o setup de **Jogos** (Steam nativo via Pacman + Multilib, Vulkan Radeon, Lutris, GameMode, LACT, GOverlay).
   - Se deseja configurar o seu **perfil do Git** (Nome e E-mail, gravados em `~/.gitconfig.local`, e Delta pager).
   - (Nos perfis com greeter) se deseja habilitar o **login automático**.

5. Mostra uma caixa de confirmação estilizada antes de iniciar o processo.
6. Cria os diretórios XDG `~/Downloads`, `~/Documentos`, `~/Imagens`, `~/Músicas`, `~/Vídeos` e `~/Projetos` e, nos perfis gráficos, os adiciona como bookmarks do **Nautilus**.
7. Aplica Stow aos dotfiles base (em todos os perfis), incluindo `agents`, `fish`, `opencode`, `scripts` e `starship`. Esses módulos usam `--no-folding` para manter os diretórios graváveis do usuário fora do repositório; em `scripts`, atalhos e ícones são vinculados individualmente para que instaladores não gravem dentro dos dotfiles. As instruções compartilhadas de `agents` são expostas nos caminhos globais do OpenCode e do Codex. `opencode/service.json` fica fora por ser estado local.
8. Aplica higiene/manutenção do sistema: limita o cache do pacman (`paccache`), limita o journal a 500 MB. Não configura swap/zram nem `fstrim.timer`.
9. Ajusta o `pacman.conf` (`Color`, `ILoveCandy`, `ParallelDownloads = 10`) e o `makepkg.conf` (`MAKEFLAGS=-j$(nproc)`).

### Comportamento e segurança

- **Etapas não-críticas não derrubam o script**: se uma falhar, ela vai para a lista de falhas do resumo final e as demais continuam. Só a atualização/instalação dos pacotes oficiais aborta tudo.
- **Pode rodar de novo**: arquivos de `/etc` só são reescritos se o conteúdo mudou, sempre com backup `*.bak.<data>`.
- **Dotfiles**: o `stow` **nunca usa `--adopt`**. Se um arquivo existente conflita, ele é movido para `*.bak.<data>` e o link é criado; o repositório de dotfiles não é modificado.
- **AUR**: os pacotes são instalados com `--noconfirm` (PKGBUILDs não são revisados) e pacotes `-git` compilam o HEAD do upstream.
- **Autologin**: vem desligado por padrão. O `initial_session` do greetd entra sem senha; evite habilitar em máquinas compartilhadas ou sem criptografia de disco. O `gnome-keyring` não é destravado automaticamente.
- **Log**: `~/post-install-*.log` contém as mensagens do script **e** a saída do pacman/yay.

---

## 🪟 Windows (PowerShell)

O script para Windows instala automaticamente os gerenciadores **Winget** e **Chocolatey**, ferramentas de desenvolvimento, terminal moderno, runtimes do Visual C++ e utilitários essenciais.

### ⚠️ Requisitos

1. Abra o **PowerShell normal, sem administrador**. O script pede elevação uma vez (UAC) e instala numa segunda janela o que precisa de admin; o resto segue sem elevação, porque apps como o Spotify recusam instalar como admin.
2. O Windows bloqueia por padrão scripts locais devido à `ExecutionPolicy`. Para rodar **sem bloqueios e sem frescura**, use a flag `-ExecutionPolicy Bypass`.

---

### ⚡ Como Executar no Windows (Sem Frescura)

Parâmetros opcionais: `-InstallWsl` (habilita o WSL2 e instala o Arch — depois rode `./install.sh --profile wsl` dentro dele), `-SkipTweaks` (não altera extensões/tema/busca/Photo Viewer), `-SkipUpgrade` (não roda `winget upgrade --all`), `-GitUserName` e `-GitUserEmail` (gravados em `~/.gitconfig.local`; sem eles, o script mantém a identidade que já existir), `-DotfilesPath` e `-DotfilesRepoUrl` (caminho/URL dos dotfiles), `-PowerShellModules` (módulos do PowerShell 7, ex: `@('PSReadLine','PSFzf')`). Ao final o script lista os itens que falharam.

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

- **Gerenciadores de Pacotes:** `Winget` (e winget-tui), `Chocolatey` e `Scoop` (com `ai-memory`, `odin-nightly` e `scoop-search`).
- **Desenvolvimento:** Git, Visual Studio Community, VS Code, Zed, Docker Desktop, Neovim, Python 3.14, Python Launcher, FFmpeg, Yaak, Go, Rust, Zig, Deno, Node.js LTS, Android Platform Tools, PowerToys.
- **IA:** Claude, OpenCode, Pi, GitHub Copilot CLI, RTK.
- **Terminal & Shell:** Windows Terminal Preview, PowerShell 7, Starship, fzf, zoxide, bat, delta, ripgrep (rg), fd, eza, lazygit, lazydocker, CaskaydiaCove Nerd Font, JetBrainsMono Nerd Font (só a família `NF`).
- **Módulos do PowerShell 7:** `PSReadLine`, `PSFzf` e `CompletionPredictor` (instalados da PowerShell Gallery).
- **Aplicações & Utilitários:** Spotify, Spotifast, Steam, osu!, MSI Afterburner + RTSS, Helium, SumatraPDF, 7-Zip, VLC, Notepad++, Paint.NET, qBittorrent, Revo Uninstaller, f.lux, Handy, yt-dlp.
- **Runtimes & Sistema:** Pacotes redistribuíveis Microsoft Visual C++ (2005, 2008, 2010, 2012, 2013 e 2015-2022, x86/x64).
- **Configurações aplicadas:**
  - **Dotfiles:** clona (ou atualiza) o repositório em `-DotfilesPath` (padrão: `dotfiles` na Área de Trabalho), sem perguntar nada, e copia para os caminhos do Windows: perfil do PowerShell 7, `.gitconfig`, Starship, lazygit, OpenCode, `.agents`, Neovim, Zed e Windows Terminal. Arquivos iguais são ignorados e os diferentes ganham backup `*.bak.<data>`.
  - **Sistema:** extensões e arquivos ocultos visíveis, tema escuro, busca sem sugestões do Bing e restauração do clássico **Windows Photo Viewer**.

---

## 📁 Estrutura do Projeto

```
post-install-setup/
├── install.sh                     # Ponto de entrada (interativo com gum ou via flags)
├── .github/workflows/lint.yml     # CI: ShellCheck, shfmt, perfis (Arch) e testes PowerShell
├── .gitignore                     # Logs, backups e arquivos de agentes
├── tests/
│   ├── check-windows.ps1          # Valida sintaxe, cópia de configs e fases sem executar o instalador
│   └── check-packages.sh          # Valida perfis e existência dos pacotes (rodado num container Arch)
├── .shellcheckrc                  # Exceções para arquivos carregados via source
├── .editorconfig                  # Padronização de indentação/fim de linha
├── LICENSE                        # Licença MIT
├── lib/                           # Módulos reutilizáveis (Core)
│   ├── log.sh                     # Cores ANSI, logging e sumário final
│   ├── checks.sh                  # Validação de Arch, root, rede, disco, dependências, gum e sudo keepalive
│   ├── packages.sh                # Pacman, Yay, Chaotic-AUR, pacman.conf/makepkg.conf
│   ├── network.sh                 # UFW
│   └── system.sh                  # Locale, dotfiles (stow), Docker, Fish, Git, Bluetooth, áudio, manutenção, Greeter, Gaming, XDG/Bookmarks
├── profiles/                      # Definições de pacotes por ambiente
│   ├── base.env                   # Pacotes CLI universais
│   ├── desktop.env                # Pacotes GUI compartilhados
│   ├── wayland-wm.env             # Stack compartilhado de WMs Wayland (Fcitx, Foot, Walker, etc.)
│   ├── hyprland.sh                # Perfil Hyprland padrão
│   ├── hyprland-noctalia.sh       # Perfil Hyprland com Noctalia
│   └── wsl.sh                     # Perfil Arch WSL
├── config/                        # Arquivos de configuração estáticos
│   └── greeter/                   # Configs de login (Greetd / ReGreet); @USER@ é substituído pelo seu usuário
└── windows/                       # Automação Windows PowerShell
    ├── post-install.ps1           # Script de pós-instalação do Windows
    └── Restore_Windows_...reg     # Tweaks do registro para o Photo Viewer
```
