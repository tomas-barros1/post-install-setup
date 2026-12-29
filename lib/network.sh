#!/bin/bash

# O wlctl depende do NetworkManager. A troca vale a partir do próximo boot (sem
# --now), para não derrubar a conexão usada pela instalação.
setup_networkmanager() {
  log_step "Habilitando NetworkManager..."

  if ! sudo systemctl enable NetworkManager.service &>/dev/null; then
    log_warn "Falha ao habilitar NetworkManager.service"
    FAILED_STEPS+=("network:networkmanager")
    return 1
  fi

  # Dois gerenciadores de rede disputam a interface
  local unit
  for unit in iwd.service systemd-networkd.service; do
    if systemctl is-enabled --quiet "$unit" 2>/dev/null; then
      if sudo systemctl disable "$unit" &>/dev/null; then
        log_warn "  $unit desabilitado; após o reboot, reconecte o Wi-Fi com 'wlctl'"
      else
        FAILED_STEPS+=("network:disable-$unit")
      fi
    fi
  done

  log_info "  ✓ NetworkManager habilitado"
}

setup_firewall() {
  log_step "Configurando firewall (UFW)..."

  sudo ufw default deny incoming &>/dev/null || FAILED_STEPS+=("ufw:default-in")
  sudo ufw default allow outgoing &>/dev/null || FAILED_STEPS+=("ufw:default-out")

  # Só abre SSH se existir um servidor SSH habilitado
  if systemctl is-enabled --quiet sshd.service 2>/dev/null; then
    if sudo ufw limit ssh &>/dev/null; then
      log_info "  ✓ SSH liberado (com rate limit), pois sshd está habilitado"
    else
      log_warn "Falha ao liberar SSH no UFW"
      FAILED_STEPS+=("ufw:allow-ssh")
    fi
  fi

  if sudo ufw status | grep -q '^Status: active'; then
    log_info "UFW já estava ativo"
  elif sudo ufw --force enable &>/dev/null; then
    log_info "UFW ativado!"
  else
    log_warn "Falha ao ativar UFW"
    FAILED_STEPS+=("ufw:enable")
  fi

  # Sem o serviço habilitado, as regras não são carregadas no boot (Arch)
  if sudo systemctl enable ufw.service &>/dev/null; then
    log_info "  ✓ ufw.service habilitado (persiste após reboot)"
  else
    log_warn "Falha ao habilitar ufw.service"
    FAILED_STEPS+=("ufw:service")
  fi
}
