#!/usr/bin/env bash
# =============================================================================
# hardening.sh - Aplica as correcoes do checklist de Hardening (15 itens)
# na VM ubuntu-lab (Ubuntu Server 26.04).
#
# Uso:
#   sudo bash hardening.sh            # aplica todos os itens
#   sudo bash hardening.sh 4 9 13     # aplica so os itens escolhidos
#
# Antes de mudar qualquer coisa, salva /etc e os arquivos tocados em
# /root/hardening-backup-<data>/. O "desfazer" completo e voltar o snapshot
# 02-cenario-vulneravel no VirtualBox.
#
# Log completo: /root/hardening.log
# =============================================================================
set -u

[[ $EUID -ne 0 ]] && { echo "Rode com sudo." >&2; exit 1; }
ADMIN="${SUDO_USER:-}"
if [[ -z "$ADMIN" || "$ADMIN" == "root" ]]; then
    echo "Rode com sudo a partir da sua conta de administrador (ex.: analista)." >&2; exit 1
fi

export DEBIAN_FRONTEND=noninteractive
DATA="$(date +%Y%m%d-%H%M%S)"
BKP="/root/hardening-backup-$DATA"
LOG=/root/hardening.log
mkdir -p "$BKP"
exec > >(tee -a "$LOG") 2>&1

passo() { echo; echo "=================================================================="; echo "[*] $*"; }
ok()    { echo "    [ok] $*"; }
salva() { for f in "$@"; do [[ -e "$f" ]] && cp -a --parents "$f" "$BKP/"; done; }

echo "### hardening.sh - $DATA - admin: $ADMIN"
tar czf "$BKP/etc-completo.tgz" /etc 2>/dev/null && ok "backup de /etc em $BKP/etc-completo.tgz"

# ---------------------------------------------------------------------------
item1() {
    passo "Item 1 - Atualizacoes: aplicar pendentes e religar atualizacoes automaticas"
    salva /etc/apt/apt.conf.d/99lab-sem-auto
    rm -f /etc/apt/apt.conf.d/99lab-sem-auto
    apt-get update -qq
    apt-get -y -qq -o Dpkg::Options::=--force-confold full-upgrade
    apt-get install -y -qq unattended-upgrades
    cat > /etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
EOF
    systemctl enable --now unattended-upgrades apt-daily.timer apt-daily-upgrade.timer
    ok "pendentes: $(apt list --upgradable 2>/dev/null | grep -c '\[')"
}

# ---------------------------------------------------------------------------
item2() {
    passo "Item 2 - Servicos: desativar o que nao e necessario"
    # Telnet/inetd, FTP e rpcbind sao removidos no item 13 (protocolos inseguros).
    # ModemManager: VM sem modem. Apache e SSH sao os servicos legitimos do servidor.
    for s in ModemManager.service; do
        systemctl disable --now "$s" 2>/dev/null && ok "desativado: $s"
    done
}

# ---------------------------------------------------------------------------
item3() {
    passo "Item 3 - Firewall (UFW): negar entrada, liberar so SSH e HTTP/HTTPS"
    apt-get install -y -qq ufw
    ufw --force reset >/dev/null
    ufw default deny incoming
    ufw default allow outgoing
    ufw limit 22/tcp comment 'SSH (com limite de conexoes)'
    ufw allow 80/tcp  comment 'HTTP'
    ufw allow 443/tcp comment 'HTTPS'
    ufw logging on
    ufw --force enable
    ufw status verbose
}

# ---------------------------------------------------------------------------
item4() {
    passo "Item 4 - SSH: sem root, so o administrador, menos tentativas"
    salva /etc/ssh/sshd_config.d/00-lab-inseguro.conf /etc/ssh/sshd_config.d/00-hardening.conf
    rm -f /etc/ssh/sshd_config.d/00-lab-inseguro.conf
    cat > /etc/ssh/sshd_config.d/00-hardening.conf <<EOF
# Hardening - atividade pratica
PermitRootLogin no
AllowUsers $ADMIN
PermitEmptyPasswords no
# Senha mantida no laboratorio (sem chaves distribuidas); mitigada por
# AllowUsers, MaxAuthTries, fail2ban e politica de senhas fortes.
PasswordAuthentication yes
PubkeyAuthentication yes
MaxAuthTries 3
LoginGraceTime 30
MaxSessions 3
ClientAliveInterval 300
ClientAliveCountMax 2
X11Forwarding no
AllowTcpForwarding no
AllowAgentForwarding no
Banner /etc/issue.net
LogLevel VERBOSE
EOF
    if sshd -t; then
        systemctl restart ssh
        ok "sshd validado e reiniciado"
    else
        echo "    [ERRO] configuracao do SSH invalida - restaurando a anterior"
        rm -f /etc/ssh/sshd_config.d/00-hardening.conf
        cp -a "$BKP/etc/ssh/sshd_config.d/00-lab-inseguro.conf" /etc/ssh/sshd_config.d/ 2>/dev/null
        systemctl restart ssh
    fi
}

# ---------------------------------------------------------------------------
item5() {
    passo "Item 5 - Contas: remover UID 0 extra, bloquear ex-estagiario, apagar conta de teste"
    salva /etc/passwd /etc/shadow /etc/group /etc/gshadow
    # 'suporte' tem UID 0 = root. userdel recusa (processos de UID 0 rodando),
    # entao a linha e removida direto, com backup acima.
    if grep -q '^suporte:' /etc/passwd; then
        sed -i '/^suporte:/d' /etc/passwd /etc/shadow
        ok "removida conta suporte (UID 0)"
    fi
    # Ex-estagiario: bloquear e expirar, mantendo os arquivos para auditoria
    if id estagiario &>/dev/null; then
        usermod -L -e 1 -s /usr/sbin/nologin estagiario
        ok "estagiario bloqueado, expirado e sem shell"
    fi
    # Conta de teste: nao tem funcao em producao
    if id teste &>/dev/null; then
        pkill -u teste 2>/dev/null; userdel -r teste 2>/dev/null
        ok "conta teste removida"
    fi
    # deploy: conta de servico - senha bloqueada (vazou no config.php.bak)
    if id deploy &>/dev/null; then
        passwd -l deploy >/dev/null
        ok "senha da conta deploy bloqueada"
    fi
    passwd -l root >/dev/null && ok "senha do root bloqueada (acesso so via sudo)"
    pwck -r >/dev/null 2>&1; grpck -r >/dev/null 2>&1
    awk -F: '$3==0 {print "    UID 0:", $1}' /etc/passwd
}

# ---------------------------------------------------------------------------
item6() {
    passo "Item 6 - Sudo: so o administrador"
    salva /etc/sudoers.d/teste
    gpasswd -d estagiario sudo 2>/dev/null && ok "estagiario fora do grupo sudo"
    rm -f /etc/sudoers.d/teste && ok "regra NOPASSWD da conta teste removida"
    getent group sudo
    grep -r NOPASSWD /etc/sudoers /etc/sudoers.d/ || ok "nenhuma regra NOPASSWD"
}

# ---------------------------------------------------------------------------
item7() {
    passo "Item 7 - Permissoes: tirar escrita global e fechar os homes"
    salva /etc/login.defs
    chown root:root /opt/scripts/backup.sh 2>/dev/null
    chmod 700 /opt/scripts/backup.sh 2>/dev/null && ok "/opt/scripts/backup.sh -> 700 root"
    chown -R root:root /srv/backup 2>/dev/null
    chmod 750 /srv/backup 2>/dev/null; chmod 640 /srv/backup/* 2>/dev/null && ok "/srv/backup -> 750/640"
    for h in /home/*; do chmod 750 "$h"; done && ok "homes -> 750"
    sed -i 's/^UMASK.*/UMASK\t\t027/' /etc/login.defs
    grep -q '^HOME_MODE' /etc/login.defs && sed -i 's/^HOME_MODE.*/HOME_MODE\t0750/' /etc/login.defs \
        || echo -e 'HOME_MODE\t0750' >> /etc/login.defs
    ok "UMASK 027 e HOME_MODE 0750 em /etc/login.defs"
    echo "    escrita global restante:"; find / -xdev -type f -perm -o+w 2>/dev/null | sed 's/^/      /'
}

# ---------------------------------------------------------------------------
item8() {
    passo "Item 8 - Senhas: qualidade minima e validade"
    salva /etc/login.defs /etc/security/pwquality.conf /etc/pam.d/common-password
    apt-get install -y -qq libpam-pwquality
    cat > /etc/security/pwquality.conf <<'EOF'
# Hardening - atividade pratica
minlen = 12
dcredit = -1
ucredit = -1
lcredit = -1
ocredit = -1
minclass = 3
maxrepeat = 3
dictcheck = 1
usercheck = 1
enforce_for_root
retry = 3
EOF
    sed -i 's/^PASS_MAX_DAYS.*/PASS_MAX_DAYS\t90/;  s/^PASS_MIN_DAYS.*/PASS_MIN_DAYS\t1/; s/^PASS_WARN_AGE.*/PASS_WARN_AGE\t14/' /etc/login.defs
    grep -q '^SHA_CRYPT_MIN_ROUNDS' /etc/login.defs || echo -e 'SHA_CRYPT_MIN_ROUNDS\t5000' >> /etc/login.defs
    # Aplica a validade nas contas humanas que continuam ativas
    for u in $(awk -F: '$3>=1000 && $3<65534 && $7 !~ /nologin|false/ {print $1}' /etc/passwd); do
        chage -M 90 -m 1 -W 14 "$u" && ok "validade aplicada: $u"
    done
    grep -E 'pam_pwquality' /etc/pam.d/common-password
}

# ---------------------------------------------------------------------------
item9() {
    passo "Item 9 - Tentativas de login: fail2ban no SSH"
    apt-get install -y -qq fail2ban; apt-get install -y -qq python3-systemd 2>/dev/null
    salva /etc/fail2ban/jail.local
    cat > /etc/fail2ban/jail.local <<'EOF'
[DEFAULT]
bantime  = 10m
findtime = 10m
maxretry = 5
backend  = systemd
# 10.0.2.2 = gateway NAT do VirtualBox (acesso administrativo via porta 2222)
ignoreip = 127.0.0.1/8 ::1 10.0.2.2

[sshd]
enabled = true
EOF
    systemctl enable fail2ban >/dev/null 2>&1
    systemctl restart fail2ban
    sleep 3
    fail2ban-client status sshd
}

# ---------------------------------------------------------------------------
item10() {
    passo "Item 10 - Rede e kernel: sysctl seguro"
    salva /etc/sysctl.d/99-lab-inseguro.conf
    rm -f /etc/sysctl.d/99-lab-inseguro.conf
    cat > /etc/sysctl.d/99-hardening.conf <<'EOF'
# Hardening - atividade pratica
net.ipv4.ip_forward = 0
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.default.rp_filter = 1
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv4.conf.all.secure_redirects = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.default.send_redirects = 0
net.ipv4.conf.all.accept_source_route = 0
net.ipv4.conf.default.accept_source_route = 0
net.ipv4.conf.all.log_martians = 1
net.ipv4.conf.default.log_martians = 1
net.ipv4.icmp_echo_ignore_broadcasts = 1
net.ipv4.icmp_ignore_bogus_error_responses = 1
net.ipv4.tcp_syncookies = 1
net.ipv6.conf.all.accept_redirects = 0
net.ipv6.conf.default.accept_redirects = 0
net.ipv6.conf.all.accept_source_route = 0
kernel.randomize_va_space = 2
kernel.kptr_restrict = 2
kernel.dmesg_restrict = 1
kernel.sysrq = 0
fs.protected_hardlinks = 1
fs.protected_symlinks = 1
fs.suid_dumpable = 0
EOF
    sysctl --system >/dev/null && ok "sysctl aplicado"
    # O UFW reaplica /etc/ufw/sysctl.conf a cada boot (vem com log_martians=0),
    # sobrescrevendo o 99-hardening.conf. Ajusta la tambem.
    if [[ -f /etc/ufw/sysctl.conf ]]; then
        salva /etc/ufw/sysctl.conf
        sed -i 's|^#\?net/ipv4/conf/all/log_martians=.*|net/ipv4/conf/all/log_martians=1|' /etc/ufw/sysctl.conf
        ok "log_martians=1 tambem em /etc/ufw/sysctl.conf"
    fi
    # Protocolos de rede raros, sem uso no servidor
    cat > /etc/modprobe.d/hardening-protocolos.conf <<'EOF'
install dccp /bin/false
install sctp /bin/false
install rds  /bin/false
install tipc /bin/false
EOF
    ok "dccp, sctp, rds e tipc bloqueados"
}

# ---------------------------------------------------------------------------
item11() {
    passo "Item 11 - Logs e auditoria: auditd com regras para arquivos criticos"
    apt-get install -y -qq auditd; apt-get install -y -qq audispd-plugins 2>/dev/null
    cat > /etc/audit/rules.d/hardening.rules <<'EOF'
# Hardening - atividade pratica
-w /etc/passwd   -p wa -k identidade
-w /etc/shadow   -p wa -k identidade
-w /etc/group    -p wa -k identidade
-w /etc/gshadow  -p wa -k identidade
-w /etc/sudoers   -p wa -k sudoers
-w /etc/sudoers.d -p wa -k sudoers
-w /etc/ssh/sshd_config   -p wa -k ssh
-w /etc/ssh/sshd_config.d -p wa -k ssh
-w /var/log/auth.log -p wa -k logs
-w /usr/bin/sudo -p x -k uso_sudo
-a always,exit -F arch=b64 -S execve -F euid=0 -F auid>=1000 -F auid!=unset -k comandos_root
EOF
    systemctl enable --now auditd >/dev/null 2>&1
    augenrules --load >/dev/null 2>&1
    auditctl -l | head -20
    systemctl is-active rsyslog >/dev/null && ok "rsyslog ativo (auth.log)"
}

# ---------------------------------------------------------------------------
item12() {
    passo "Item 12 - Arquivos sensiveis"
    salva /etc/shadow /var/www/html/config.php.bak
    chown root:shadow /etc/shadow /etc/gshadow
    chmod 640 /etc/shadow /etc/gshadow && ok "/etc/shadow e /etc/gshadow -> 640 root:shadow"
    chmod 644 /etc/passwd /etc/group
    if [[ -f /var/www/html/config.php.bak ]]; then
        mv /var/www/html/config.php.bak "$BKP/" && ok "config.php.bak retirado do site (guardado no backup)"
    fi
    if [[ -d /home/deploy/.ssh ]]; then
        chmod 700 /home/deploy/.ssh
        chmod 600 /home/deploy/.ssh/id_rsa 2>/dev/null
        ok "chave privada do deploy -> 600"
    fi
    for f in /etc/issue /etc/issue.net; do
        salva "$f"
        echo "Acesso restrito a usuarios autorizados. Todas as acoes sao registradas." > "$f"
    done
    ok "aviso legal em /etc/issue e /etc/issue.net"
}

# ---------------------------------------------------------------------------
item13() {
    passo "Item 13 - Protocolos inseguros: remover Telnet, FTP e rpcbind; HTTPS no Apache"
    # zz- : carregado DEPOIS do security.conf do Ubuntu (ServerTokens OS), senao nao vale
    systemctl disable --now inetutils-inetd vsftpd rpcbind rpcbind.socket 2>/dev/null
    apt-get purge -y -qq telnetd inetutils-telnetd inetutils-inetd vsftpd rpcbind 2>/dev/null
    apt-get autoremove -y -qq >/dev/null
    systemctl mask rpcbind.service rpcbind.socket 2>/dev/null
    ok "telnet, ftp e rpcbind removidos"
    # Apache: esconder versao, sem listagem de diretorio, HTTPS habilitado
    cat > /etc/apache2/conf-available/zz-hardening.conf <<'EOF'
ServerName ubuntu-lab
ServerTokens Prod
ServerSignature Off
TraceEnable Off
<Directory /var/www/>
    Options -Indexes
</Directory>
Header always set X-Content-Type-Options "nosniff"
Header always set X-Frame-Options "SAMEORIGIN"
EOF
    a2enmod -q headers ssl >/dev/null
    a2enconf -q zz-hardening >/dev/null
    a2ensite -q default-ssl >/dev/null
    if apache2ctl configtest 2>/dev/null; then
        systemctl reload apache2 || systemctl restart apache2
        ok "Apache: versao oculta, sem listagem, HTTPS na 443"
    else
        echo "    [ERRO] apache2ctl configtest falhou - verifique"; apache2ctl configtest
    fi
}

# ---------------------------------------------------------------------------
item14() {
    passo "Item 14 - SUID/SGID: retirar o que nao e necessario"
    chmod u-s /usr/bin/find && ok "SUID removido de /usr/bin/find (escalada de privilegio)"
    # ntfs-3g: servidor nao monta NTFS
    [[ -f /usr/bin/ntfs-3g ]] && chmod u-s /usr/bin/ntfs-3g && ok "SUID removido de /usr/bin/ntfs-3g"
}

# ---------------------------------------------------------------------------
item16() {
    passo "Extras - Ctrl+Alt+Del, USB storage"
    systemctl mask ctrl-alt-del.target >/dev/null 2>&1 && ok "Ctrl+Alt+Del desativado"
    echo "install usb-storage /bin/false" > /etc/modprobe.d/hardening-usb.conf && ok "usb-storage bloqueado"
}

# ---------------------------------------------------------------------------
ITENS=("$@")
[[ ${#ITENS[@]} -eq 0 ]] && ITENS=(1 2 3 4 5 6 7 8 9 10 11 12 13 14 16)
for i in "${ITENS[@]}"; do
    if declare -F "item$i" >/dev/null; then "item$i"; else echo "[!] item $i nao existe"; fi
done

echo
echo "[+] Hardening concluido. Backup: $BKP | Log: $LOG"
[[ -f /var/run/reboot-required ]] && echo "[!] Reinicie a VM (sudo reboot): o kernel/systemd foi atualizado."
echo "    Proximo passo: sudo bash coleta.sh depois && bash coleta.sh diff"
