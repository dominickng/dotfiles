
OS := $(shell uname -s)
# Linux package manager: apt (Debian/Ubuntu) or dnf (Amazon Linux 2023/Fedora)
PKG := $(shell command -v apt-get >/dev/null 2>&1 && echo apt || \
         { command -v dnf >/dev/null 2>&1 && echo dnf; })
SYMLINK := ln -sfn
SANDVAULT_HOME := /Users/Shared/sv-$(USER)/user

# Git identity. Written to the untracked ~/.gitconfig.local that the tracked
# gitconfig includes. Prompted for interactively during make; skip the prompt
# by passing them, e.g. make GIT_NAME="Jane Doe" GIT_EMAIL="jane@example.com"
# An email without an @ is treated as a GitHub username and expanded to
# <username>@$(GIT_NOREPLY).
GIT_NAME    ?=
GIT_EMAIL   ?=
GIT_NOREPLY ?= users.noreply.github.com

DOTFILES = $(HOME)/.zsh $(HOME)/.zshrc $(HOME)/.zshenv \
           $(HOME)/.pythonrc.py $(HOME)/.vim $(HOME)/.vimrc \
           $(HOME)/.tmux.conf \
           $(HOME)/.gdb $(HOME)/.gdbinit $(HOME)/.gitconfig

COMMON_SYMLINKS = $(DOTFILES) \
                  $(HOME)/.config/nvim \
                  $(HOME)/.claude/CLAUDE.md $(HOME)/.claude/skills/commit \
                  $(HOME)/.codex/AGENTS.md \
                  $(HOME)/.codex/skills/commit \
                  $(HOME)/.local/bin/git-cleanup

MAC_SYMLINKS = $(COMMON_SYMLINKS) \
               $(HOME)/.tmux-osx.conf $(HOME)/.phoenix.js \
               $(HOME)/.config/ghostty \
               $(HOME)/Library/KeyBindings/DefaultKeyBinding.dict

LINUX_SYMLINKS = $(COMMON_SYMLINKS) $(HOME)/.inputrc

COMMON = $(DOTFILES) config nvim claude codex bin ssh-key tpm git-identity

MAC_ONLY = ghostty keybindings fonts $(HOME)/.tmux-osx.conf \
           $(HOME)/.phoenix.js macos

MAC_ALL = $(COMMON) $(MAC_ONLY)

LINUX_ALL = $(COMMON) $(HOME)/.inputrc

.PHONY: all mac linux linux-bootstrap linux-packages linux-packages-apt \
	linux-packages-dnf linux-packages- linux-extras linux-nvim linux-shell \
	ssh-key unlink destroy tpm vimplugins nvim ghostty claude codex keybindings \
	xcode homebrew packages mac-bootstrap config fonts macos sandvault \
	git-identity bin

all:
ifeq ($(OS),Darwin)
	$(MAKE) mac
else
	$(MAKE) linux
endif

mac: mac-bootstrap $(MAC_ALL)

linux: linux-bootstrap $(LINUX_ALL)

# Mac bootstrap chain

mac-bootstrap: xcode homebrew packages

xcode:
	xcode-select --install || true

homebrew:
	@command -v brew > /dev/null 2>&1 || \
		/bin/bash -c "$$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

packages: homebrew
	PATH=/opt/homebrew/bin:$(PATH) brew bundle --file=$(CURDIR)/Brewfile
	mkdir -p $(HOME)/.nvm

# Linux bootstrap chain

linux-bootstrap: linux-packages linux-nvim linux-shell

linux-packages: linux-packages-$(PKG)

linux-packages-:
	@echo "No supported package manager found (need apt-get or dnf)" >&2; exit 1

linux-packages-apt:
	sudo apt-get update
	sudo apt-get install -y \
		zsh git tmux curl wget build-essential \
		fd-find ripgrep python3 python3-pip nodejs npm \
		zsh-syntax-highlighting
	mkdir -p $(HOME)/.local/bin
	ln -sf $$(command -v fdfind) $(HOME)/.local/bin/fd || true
	@command -v gh >/dev/null 2>&1 || { \
		sudo mkdir -p -m 755 /etc/apt/keyrings && \
		curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
			| sudo tee /etc/apt/keyrings/githubcli-archive-keyring.gpg >/dev/null && \
		sudo chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg && \
		echo "deb [arch=$$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
			| sudo tee /etc/apt/sources.list.d/github-cli.list >/dev/null && \
		sudo apt-get update && sudo apt-get install -y gh; }

# node, npm and chsh are requested by path because their package names vary
# by release (e.g. nodejs24 on Amazon Linux 2027, chsh in util-linux-user vs
# util-linux). curl is skipped if present: Amazon Linux ships curl-minimal,
# which conflicts with the full curl package. glibc-langpack-en provides the
# en_US.UTF-8 locale that the nvim config sets (minimal images lack it).
linux-packages-dnf:
	sudo dnf install -y \
		zsh git tmux wget gcc gcc-c++ make tar gzip \
		python3 python3-pip /usr/bin/node /usr/bin/npm /usr/bin/chsh \
		glibc-langpack-en
	command -v curl >/dev/null 2>&1 || sudo dnf install -y curl
	@command -v gh >/dev/null 2>&1 || { \
		sudo curl -fsSL -o /etc/yum.repos.d/gh-cli.repo \
			https://cli.github.com/packages/rpm/gh-cli.repo && \
		sudo dnf install -y gh; }
	$(MAKE) linux-extras

# ripgrep, fd and zsh-syntax-highlighting aren't packaged for Amazon Linux
# 2023 (and it has no EPEL), so fetch them directly.
linux-extras:
	mkdir -p $(HOME)/.local/bin
	@command -v rg >/dev/null 2>&1 || { \
		tag=$$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://github.com/BurntSushi/ripgrep/releases/latest | sed 's|.*/||'); \
		curl -fsSL https://github.com/BurntSushi/ripgrep/releases/download/$$tag/ripgrep-$$tag-$$(uname -m)-unknown-linux-musl.tar.gz \
			| tar -xz -C $(HOME)/.local/bin --strip-components=1 --wildcards '*/rg'; }
	@command -v fd >/dev/null 2>&1 || { \
		tag=$$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://github.com/sharkdp/fd/releases/latest | sed 's|.*/||'); \
		curl -fsSL https://github.com/sharkdp/fd/releases/download/$$tag/fd-$$tag-$$(uname -m)-unknown-linux-musl.tar.gz \
			| tar -xz -C $(HOME)/.local/bin --strip-components=1 --wildcards '*/fd'; }
	@[ -d $(HOME)/.local/share/zsh-syntax-highlighting ] || \
		git clone --depth 1 https://github.com/zsh-users/zsh-syntax-highlighting \
			$(HOME)/.local/share/zsh-syntax-highlighting

linux-nvim:
	mkdir -p $(HOME)/.local/bin
	rm -rf $(HOME)/.local/nvim && mkdir -p $(HOME)/.local/nvim
	curl -fsSL https://github.com/neovim/neovim/releases/latest/download/nvim-linux-$$(uname -m | sed 's/aarch64/arm64/').tar.gz \
		| tar -xz -C $(HOME)/.local/nvim --strip-components=1
	ln -sf $(HOME)/.local/nvim/bin/nvim $(HOME)/.local/bin/nvim

linux-shell:
	@if [ "$${SHELL}" != "$$(command -v zsh)" ]; then \
		sudo chsh -s $$(command -v zsh) $(USER); \
		echo "Default shell set to zsh - re-login to take effect"; \
	else \
		echo "zsh is already the default shell"; \
	fi

# Shared setup

config:
	mkdir -p ~/.config

# Write the git identity to ~/.gitconfig.local (included by the tracked
# gitconfig). Prompts for name/email unless passed as GIT_NAME/GIT_EMAIL.
# Skips if the file already exists so re-runs don't clobber a machine-specific
# identity. Force a rewrite with `rm ~/.gitconfig.local`.
git-identity:
	@if [ -f $(HOME)/.gitconfig.local ]; then \
		echo "~/.gitconfig.local exists, skipping (rm it to regenerate)"; \
	else \
		name="$(GIT_NAME)"; email="$(GIT_EMAIL)"; \
		[ -n "$$name" ]  || { printf 'Git user name: ';  read name; }; \
		[ -n "$$email" ] || { printf 'Git user email or GitHub username: '; read email; }; \
		case "$$email" in ''|*@*) ;; *) email="$$email@$(GIT_NOREPLY)";; esac; \
		printf '[user]\n\tname = %s\n\temail = %s\n' \
			"$$name" "$$email" > $(HOME)/.gitconfig.local; \
		echo "Wrote git identity ($$name <$$email>) to ~/.gitconfig.local"; \
	fi

ssh-key:
	@if [ ! -f $(HOME)/.ssh/id_ed25519 ]; then \
		mkdir -p $(HOME)/.ssh && chmod 700 $(HOME)/.ssh; \
		ssh-keygen -t ed25519 -f $(HOME)/.ssh/id_ed25519 -N ""; \
		echo "SSH key generated at $(HOME)/.ssh/id_ed25519"; \
	else \
		echo "SSH key already exists, skipping"; \
	fi

tpm:
	@if [ ! -d $(HOME)/.tmux/plugins/tpm ]; then \
		mkdir -p ~/.tmux/plugins && \
		git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm; \
	fi
	$(HOME)/.tmux/plugins/tpm/bin/install_plugins || true

nvim: config
	$(SYMLINK) $(CURDIR)/nvim ~/.config/nvim

ghostty: config
	$(SYMLINK) $(CURDIR)/ghostty ~/.config/ghostty

# Monaco Nerd Font (used by the Ghostty config). Monaco is Apple-proprietary so
# it can't ship as a Homebrew cask; pull the patched build from its release.
fonts:
	@if ls $(HOME)/Library/Fonts/MonacoNerdFont-*.ttf >/dev/null 2>&1; then \
		echo "Monaco Nerd Font already installed"; \
	else \
		tmp=$$(mktemp -d); \
		curl -fsSL -o $$tmp/font.zip https://github.com/thep0y/monaco-nerd-font/releases/latest/download/MonacoNerdFont.zip; \
		unzip -o -q $$tmp/font.zip -d $(HOME)/Library/Fonts; \
		rm -rf $$tmp; \
		echo "Monaco Nerd Font installed"; \
	fi

keybindings:
	mkdir -p $(HOME)/Library/KeyBindings
	$(SYMLINK) $(CURDIR)/DefaultKeyBinding.dict $(HOME)/Library/KeyBindings/DefaultKeyBinding.dict

claude:
	mkdir -p $(HOME)/.claude/skills
	$(SYMLINK) $(CURDIR)/claude/CLAUDE.md $(HOME)/.claude/CLAUDE.md
	$(SYMLINK) $(CURDIR)/claude/commit $(HOME)/.claude/skills/commit
	@command -v claude > /dev/null 2>&1 || curl -fsSL https://claude.ai/install.sh | bash

bin:
	mkdir -p $(HOME)/.local/bin
	$(SYMLINK) $(CURDIR)/bin/git-cleanup $(HOME)/.local/bin/git-cleanup

codex:
	mkdir -p $(HOME)/.codex/skills
	$(SYMLINK) $(CURDIR)/codex/AGENTS.md $(HOME)/.codex/AGENTS.md
	$(SYMLINK) $(CURDIR)/claude/commit $(HOME)/.codex/skills/commit

macos:
	# Keyboard: fast key repeat, enable repeat in editors, no auto text munging
	defaults write -g KeyRepeat -int 2
	defaults write -g InitialKeyRepeat -int 15
	defaults write -g ApplePressAndHoldEnabled -bool false
	defaults write -g NSAutomaticCapitalizationEnabled -bool false
	defaults write -g NSAutomaticPeriodSubstitutionEnabled -bool false
	defaults write -g NSAutomaticQuoteSubstitutionEnabled -bool false
	defaults write -g NSAutomaticDashSubstitutionEnabled -bool false
	defaults write -g NSAutomaticSpellingCorrectionEnabled -bool false
	# Finder: path/status bars, column view, search the current folder
	defaults write com.apple.finder ShowPathbar -bool true
	defaults write com.apple.finder ShowStatusBar -bool true
	defaults write com.apple.finder FXPreferredViewStyle -string clmv
	defaults write com.apple.finder FXDefaultSearchScope -string SCcf
	# Dock: small icons, left, no recents, no autohide
	defaults write com.apple.dock tilesize -int 27
	defaults write com.apple.dock orientation -string left
	defaults write com.apple.dock show-recents -bool false
	defaults write com.apple.dock autohide -bool false
	# Desktop: hide widgets
	defaults write com.apple.WindowManager StandardHideWidgets -bool true
	# Screenshots: save PNGs without window shadow to ~/Screenshots
	mkdir -p $(HOME)/Screenshots
	defaults write com.apple.screencapture location -string "$(HOME)/Screenshots"
	defaults write com.apple.screencapture type -string png
	defaults write com.apple.screencapture disable-shadow -bool true
	# Scroll bars: always shown, clicking jumps to the clicked spot
	defaults write -g AppleShowScrollBars -string Always
	defaults write -g AppleScrollerPagingBehavior -bool true
	# Trackpad: tap to click, two-finger click/tap for secondary click
	defaults write com.apple.AppleMultitouchTrackpad Clicking -bool true
	defaults write com.apple.AppleMultitouchTrackpad TrackpadRightClick -bool true
	defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad Clicking -bool true
	defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadRightClick -bool true
	defaults -currentHost write -g com.apple.mouse.tapBehavior -int 1
	defaults -currentHost write -g com.apple.trackpad.enableSecondaryClick -bool true
	# Mouse speed
	defaults write -g com.apple.mouse.scaling -float 2
	# Hot corners: TL Mission Control, BL Desktop, BR App Windows
	defaults write com.apple.dock wvous-tl-corner -int 2
	defaults write com.apple.dock wvous-tl-modifier -int 0
	defaults write com.apple.dock wvous-bl-corner -int 4
	defaults write com.apple.dock wvous-bl-modifier -int 0
	defaults write com.apple.dock wvous-br-corner -int 3
	defaults write com.apple.dock wvous-br-modifier -int 0
	# Menu bar: 24-hour clock without AM/PM, battery percentage
	defaults write -g AppleICUForce24HourTime -bool true
	defaults write com.apple.menuextra.clock ShowAMPM -bool false
	defaults -currentHost write com.apple.controlcenter BatteryShowPercentage -bool true
	killall Finder Dock SystemUIServer ControlCenter || true
	@echo "Some keyboard and trackpad changes take effect after you log out and back in."

# Copy selected dotfiles into the Sandvault guest home so sandboxed agents
# inherit the config. Copies (not symlinks) because the repo isn't visible
# inside the sandbox. Opt-in: run `make sandvault`; no-op if sandvault is absent.

sandvault:
	@command -v sv >/dev/null 2>&1 || { echo "sandvault (sv) not installed, skipping"; exit 0; }
	mkdir -p $(SANDVAULT_HOME)/.zsh \
	         $(SANDVAULT_HOME)/.claude/skills \
	         $(SANDVAULT_HOME)/.codex/skills \
	         $(SANDVAULT_HOME)/.config \
	         $(SANDVAULT_HOME)/.sandvault/bin
	rsync -a  $(CURDIR)/sandvault/bin/   $(SANDVAULT_HOME)/.sandvault/bin/
	rsync -a  $(CURDIR)/zshrc            $(SANDVAULT_HOME)/.zshrc
	rsync -a  $(CURDIR)/zshenv           $(SANDVAULT_HOME)/.zshenv
	rsync -a  $(CURDIR)/zsh/             $(SANDVAULT_HOME)/.zsh/
	rsync -a  $(CURDIR)/gitconfig        $(SANDVAULT_HOME)/.gitconfig
	@[ -f $(HOME)/.gitconfig.local ] && rsync -a $(HOME)/.gitconfig.local $(SANDVAULT_HOME)/.gitconfig.local \
		|| echo "no ~/.gitconfig.local yet; run 'make git-identity' first for a sandbox git identity"
	rsync -a  $(CURDIR)/pythonrc.py      $(SANDVAULT_HOME)/.pythonrc.py
	rsync -a  $(CURDIR)/tmux.conf        $(SANDVAULT_HOME)/.tmux.conf
	rsync -a  $(CURDIR)/nvim/            $(SANDVAULT_HOME)/.config/nvim/
	rsync -aL $(CURDIR)/claude/CLAUDE.md $(SANDVAULT_HOME)/.claude/CLAUDE.md
	rsync -a  $(CURDIR)/claude/commit/   $(SANDVAULT_HOME)/.claude/skills/commit/
	rsync -aL $(CURDIR)/codex/AGENTS.md $(SANDVAULT_HOME)/.codex/AGENTS.md
	rsync -a  $(CURDIR)/claude/commit/   $(SANDVAULT_HOME)/.codex/skills/commit/

# Maintenance

ifeq ($(OS),Darwin)
PLATFORM_SYMLINKS = $(MAC_SYMLINKS)
else
PLATFORM_SYMLINKS = $(LINUX_SYMLINKS)
endif

unlink:
	@for f in $(PLATFORM_SYMLINKS); do \
		[ -L $$f ] && unlink $$f && echo "Removed $$f" || true; \
	done

destroy:
	-@for f in $(PLATFORM_SYMLINKS); do unlink $$f 2>/dev/null; done

$(HOME)/.%: ./%
	$(SYMLINK) $(CURDIR)/$* $@
