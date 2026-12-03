#!/usr/bin/env bash
# =============================================================================
# cenario_vulneravel.sh - Monta o cenario INSEGURO para a atividade de
# Pentest e Hardening (checklist de 15 itens).
#
# ATENCAO: deixa a maquina vulneravel DE PROPOSITO. Use SOMENTE numa VM
# Ubuntu Server de laboratorio, recem-instalada, em rede isolada.
#
# Uso (na VM, com internet ainda ligada para instalar os pacotes):
#   sudo bash cenario_vulneravel.sh --sim-eu-sei-o-que-estou-fazendo
#
# Depois: tire um snapshot "cenario-vulneravel", isole a rede (host-only)
# e rode "sudo bash coleta.sh antes".
# =============================================================================
set -u

if [[ "${1:-}" != "--sim-eu-sei-o-que-estou-fazendo" ]]; then
    echo "Este script deixa a maquina INSEGURA. Rode so numa VM de laboratorio:" >&2
    echo "  sudo bash $0 --sim-eu-sei-o-que-estou-fazendo" >&2
    exit 1
fi
[[ $EUID -ne 0 ]] && { echo "Rode com sudo." >&2; exit 1; }
grep -qi ubuntu /etc/os-release || { echo "Feito para Ubuntu Server." >&2; exit 1; }

export DEBIAN_FRONTEND=noninteractive
passo() { echo; echo "[*] $*"; }

# --- 1. Atualizacoes: desliga as atualizacoes automaticas ---------------------
passo "Item 1 - desligando atualizacoes automaticas"
systemctl disable --now unattended-upgrades apt-daily.timer apt-daily-upgrade.timer 2>/dev/null
cat > /etc/apt/apt.conf.d/99lab-sem-auto <<'EOF'
APT::Periodic::Update-Package-Lists "0";
APT::Periodic::Unattended-Upgrade "0";
EOF

# --- 2 e 13. Servicos desnecessarios e protocolos inseguros -------------------
passo "Itens 2 e 13 - instalando Apache, FTP (vsftpd), Telnet e rpcbind"
apt-get update -qq
apt-get install -y -qq apache2 vsftpd rpcbind openssh-server
apt-get install -y -qq telnetd || apt-get install -y -qq inetutils-telnetd

# FTP com acesso anonimo e login local
sed -i 's/^#\?anonymous_enable=.*/anonymous_enable=YES/' /etc/vsftpd.conf
sed -i 's/^#\?local_enable=.*/local_enable=YES/'         /etc/vsftpd.conf
sed -i 's/^#\?write_enable=.*/write_enable=YES/'         /etc/vsftpd.conf
mkdir -p /srv/ftp && echo "Arquivo publico do FTP" > /srv/ftp/LEIAME.txt
systemctl enable --now apache2 vsftpd rpcbind
systemctl restart vsftpd   # o pacote ja sobe rodando; sem restart a config anonima nao vale
# Liga o inetd que existir (o nome muda entre versoes do Ubuntu) e garante a linha do telnet
for u in inetutils-inetd openbsd-inetd; do
    systemctl list-unit-files "$u.service" &>/dev/null && systemctl enable --now "$u" 2>/dev/null
done
grep -qE '^#?<?off>?#? *telnet' /etc/inetd.conf 2>/dev/null && update-inetd --enable telnet 2>/dev/null
systemctl restart inetutils-inetd openbsd-inetd 2>/dev/null

# --- 3. Firewall desligado ----------------------------------------------------
passo "Item 3 - desligando o firewall"
ufw --force disable

# --- 4. SSH inseguro ----------------------------------------------------------
# Arquivo 00-* vence os demais em sshd_config.d (vale o primeiro valor lido).
passo "Item 4 - SSH com root e senha liberados"
cat > /etc/ssh/sshd_config.d/00-lab-inseguro.conf <<'EOF'
PermitRootLogin yes
PasswordAuthentication yes
PermitEmptyPasswords no
MaxAuthTries 10
X11Forwarding yes
EOF
echo 'root:toor' | chpasswd
systemctl restart ssh

# --- 5. Contas que nao deveriam existir ---------------------------------------
passo "Item 5 - criando contas esquecidas/indevidas"
criar() { id "$1" &>/dev/null || useradd -m -s /bin/bash -c "$3" "$1"; echo "$1:$2" | chpasswd; }
criar estagiario 123456     "Ex-estagiario (desligado em 2025)"
criar teste      teste123   "Conta de teste"
criar deploy     'Senha@2026' "Deploy da aplicacao web"
# Segunda conta com UID 0 (equivale a root)
id suporte &>/dev/null || useradd -o -u 0 -g 0 -M -d /root -s /bin/bash -c "Suporte" suporte
echo 'suporte:suporte' | chpasswd

# --- 6. Sudo em excesso -------------------------------------------------------
passo "Item 6 - sudo para quem nao precisa"
usermod -aG sudo estagiario
echo 'teste ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/teste
chmod 440 /etc/sudoers.d/teste

# --- 7. Permissoes excessivas + cron de root com script gravavel --------------
passo "Item 7 - permissoes 777 e script de cron gravavel por todos"
mkdir -p /srv/backup /opt/scripts
echo "relatorio financeiro 2026 - CONFIDENCIAL" > /srv/backup/financeiro.csv
chmod -R 777 /srv/backup
cat > /opt/scripts/backup.sh <<'EOF'
#!/bin/bash
tar czf /tmp/backup.tgz /srv/backup 2>/dev/null
EOF
chmod 777 /opt/scripts/backup.sh
echo '*/5 * * * * root /opt/scripts/backup.sh' > /etc/cron.d/backup-lab
chmod 755 /home/estagiario /home/teste /home/deploy

# --- 8. Politica de senhas fraca ----------------------------------------------
passo "Item 8 - politica de senhas fraca"
sed -i 's/^PASS_MAX_DAYS.*/PASS_MAX_DAYS\t99999/' /etc/login.defs
sed -i 's/^PASS_MIN_LEN.*//'                      /etc/login.defs
apt-get remove -y -qq libpam-pwquality 2>/dev/null

# --- 9. Tentativas de login: sem protecao (padrao + MaxAuthTries 10) ----------
passo "Item 9 - sem fail2ban / faillock"
apt-get remove -y -qq fail2ban 2>/dev/null

# --- 10. Parametros de rede e kernel inseguros --------------------------------
passo "Item 10 - sysctl inseguro"
cat > /etc/sysctl.d/99-lab-inseguro.conf <<'EOF'
net.ipv4.ip_forward = 1
net.ipv4.conf.all.rp_filter = 0
net.ipv4.conf.default.rp_filter = 0
net.ipv4.conf.all.accept_redirects = 1
net.ipv4.conf.all.send_redirects = 1
net.ipv4.conf.all.accept_source_route = 1
net.ipv4.conf.all.log_martians = 0
net.ipv4.icmp_echo_ignore_broadcasts = 0
net.ipv6.conf.all.accept_redirects = 1
kernel.randomize_va_space = 0
EOF
sysctl --system >/dev/null

# --- 11. Logs e auditoria: sem auditd -----------------------------------------
passo "Item 11 - sem auditd"
apt-get remove -y -qq auditd 2>/dev/null

# --- 12. Arquivos sensiveis expostos ------------------------------------------
passo "Item 12 - arquivos sensiveis expostos"
chmod 644 /etc/shadow
cat > /var/www/html/config.php.bak <<'EOF'
<?php
// backup esquecido da configuracao da aplicacao
$db_host = "localhost";
$db_user = "deploy";
$db_pass = "Senha@2026";
EOF
chmod 644 /var/www/html/config.php.bak
sudo -u deploy mkdir -p /home/deploy/.ssh
[[ -f /home/deploy/.ssh/id_rsa ]] || sudo -u deploy ssh-keygen -q -t rsa -b 2048 -N '' -f /home/deploy/.ssh/id_rsa
chmod 755 /home/deploy/.ssh; chmod 644 /home/deploy/.ssh/id_rsa

# --- 14. SUID perigoso --------------------------------------------------------
passo "Item 14 - SUID em /usr/bin/find (escalada de privilegio)"
chmod u+s /usr/bin/find

# --- Marca ---------------------------------------------------------------------
echo "Cenario vulneravel aplicado em $(date '+%d/%m/%Y %H:%M')" > /root/LAB_INSEGURO.txt

echo
echo "[+] Cenario montado. Proximos passos:"
echo "    1. Desligue a VM e tire o snapshot 'cenario-vulneravel'."
echo "    2. Troque a rede da VM para host-only (isolada)."
echo "    3. sudo bash coleta.sh antes"
echo "    4. Pentest a partir da maquina de analise (nmap, hydra, ftp, curl...)."
