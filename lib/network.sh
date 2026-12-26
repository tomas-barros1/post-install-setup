#!/bin/bash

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
