#!/usr/bin/env bash
# =============================================================================
# coleta.sh - Coleta de evidencias do checklist de Hardening (15 itens)
#
# Uso:
#   sudo bash coleta.sh antes     # ANTES de alterar qualquer configuracao
#   sudo bash coleta.sh depois    # DEPOIS de aplicar o hardening
#   bash coleta.sh diff           # compara antes x depois
#
# O script SO LE informacoes. Ele nao altera nenhuma configuracao.
# Saida: ~/evidencias/<fase>/NN_item.txt
# =============================================================================

FASE="${1:-}"
BASE="${SUDO_USER:+/home/$SUDO_USER}"
BASE="${BASE:-$HOME}/evidencias"

if [[ "$FASE" == "diff" ]]; then
    if [[ ! -d "$BASE/antes" || ! -d "$BASE/depois" ]]; then
        echo "Rode primeiro 'antes' e 'depois'." >&2; exit 1
    fi
    diff -r "$BASE/antes" "$BASE/depois" > "$BASE/diff_antes_depois.txt"
    echo "Diff salvo em $BASE/diff_antes_depois.txt"
    exit 0
fi

if [[ "$FASE" != "antes" && "$FASE" != "depois" ]]; then
    echo "Uso: sudo bash $0 antes|depois|diff" >&2; exit 1
fi

if [[ $EUID -ne 0 ]]; then
    echo "Rode com sudo (varios itens precisam de root)." >&2; exit 1
fi

OUT="$BASE/$FASE"
mkdir -p "$OUT"

# Executa um comando e grava no arquivo com cabecalho; nao aborta se falhar.
run() {
    local arq="$1"; shift
    {
        echo "### \$ $*"
        bash -c "$*" 2>&1 || echo "(comando retornou erro ou nao existe)"
        echo
    } >> "$OUT/$arq"
}

# Cabecalho comum em todos os arquivos
cab() {
    echo "# $2" > "$OUT/$1"
    echo "# Fase: $FASE | Host: $(hostname) | Data: $(date '+%d/%m/%Y %H:%M:%S')" >> "$OUT/$1"
    echo >> "$OUT/$1"
}

echo "[*] Coletando evidencias ($FASE) em $OUT ..."

# --- 00. Ambiente --------------------------------------------------------------
cab 00_ambiente.txt "Descricao do ambiente"
run 00_ambiente.txt "cat /etc/os-release"
run 00_ambiente.txt "uname -a"
run 00_ambiente.txt "hostname"
run 00_ambiente.txt "ip a"
run 00_ambiente.txt "ip route"
run 00_ambiente.txt "nproc; free -h; df -h /"

# --- 01. Atualizacoes ----------------------------------------------------------
cab 01_atualizacoes.txt "Item 1 - Atualizacoes do sistema"
if command -v apt >/dev/null; then
    run 01_atualizacoes.txt "apt update -qq"
    run 01_atualizacoes.txt "apt list --upgradable 2>/dev/null"
    run 01_atualizacoes.txt "echo \"Total pendente: \$(apt list --upgradable 2>/dev/null | grep -c '\\[')\""
elif command -v yum >/dev/null; then
    run 01_atualizacoes.txt "yum check-update"
fi

# --- 02. Servicos --------------------------------------------------------------
cab 02_servicos.txt "Item 2 - Servicos em execucao"
run 02_servicos.txt "systemctl --type=service --state=running --no-pager"
run 02_servicos.txt "systemctl list-unit-files --type=service --state=enabled --no-pager"
run 02_servicos.txt "ss -tulpn"

# --- 03. Firewall --------------------------------------------------------------
cab 03_firewall.txt "Item 3 - Firewall"
run 03_firewall.txt "ufw status verbose"
run 03_firewall.txt "iptables -L -n -v"
run 03_firewall.txt "nft list ruleset"
run 03_firewall.txt "firewall-cmd --list-all"

# --- 04. SSH -------------------------------------------------------------------
cab 04_ssh.txt "Item 4 - SSH"
run 04_ssh.txt "systemctl status ssh sshd --no-pager"
run 04_ssh.txt "sshd -T | grep -Ei 'permitrootlogin|passwordauthentication|pubkeyauthentication|maxauthtries|allowusers|allowgroups|permitemptypasswords|x11forwarding|port |protocol'"

# --- 05. Contas de usuario -----------------------------------------------------
cab 05_contas.txt "Item 5 - Contas de usuario"
run 05_contas.txt "cat /etc/passwd"
run 05_contas.txt "awk -F: '\$3>=1000 && \$3<65534 {print \$1, \$3, \$7}' /etc/passwd"
run 05_contas.txt "grep -Ev 'nologin|false' /etc/passwd"
run 05_contas.txt "awk -F: '\$3==0 {print \"UID 0:\", \$1}' /etc/passwd"
run 05_contas.txt "lastlog"

# --- 06. Privilegios administrativos -------------------------------------------
cab 06_sudo.txt "Item 6 - Privilegios administrativos"
run 06_sudo.txt "getent group sudo"
run 06_sudo.txt "getent group wheel"
run 06_sudo.txt "getent group adm"
run 06_sudo.txt "ls -l /etc/sudoers.d"
run 06_sudo.txt "grep -rv '^#' /etc/sudoers /etc/sudoers.d/ | grep -v '^\s*$'"
run 06_sudo.txt "grep -r NOPASSWD /etc/sudoers /etc/sudoers.d/"

# --- 07. Permissoes de arquivos ------------------------------------------------
cab 07_permissoes.txt "Item 7 - Permissoes de arquivos"
run 07_permissoes.txt "umask"
run 07_permissoes.txt "ls -ld /tmp /var/tmp /home/*"
run 07_permissoes.txt "find / -xdev -type f -perm -o+w 2>/dev/null"
run 07_permissoes.txt "find / -xdev -type d -perm -o+w ! -perm -1000 2>/dev/null"
run 07_permissoes.txt "find / -xdev \( -nouser -o -nogroup \) 2>/dev/null | head -50"

# --- 08. Senhas ----------------------------------------------------------------
cab 08_senhas.txt "Item 8 - Politica de senhas"
run 08_senhas.txt "grep -E '^PASS_' /etc/login.defs"
run 08_senhas.txt "awk -F: '\$2==\"\" {print \"SEM SENHA:\", \$1}' /etc/shadow"
run 08_senhas.txt "for u in \$(awk -F: '\$3>=1000 && \$3<65534 {print \$1}' /etc/passwd); do echo \"== \$u\"; chage -l \$u; done"
run 08_senhas.txt "dpkg -l | grep -i pwquality"
run 08_senhas.txt "grep -v '^#' /etc/security/pwquality.conf | grep -v '^\s*$'"
run 08_senhas.txt "grep -E 'pam_pwquality|pam_cracklib|pam_unix' /etc/pam.d/common-password"

# --- 09. Tentativas de login ---------------------------------------------------
cab 09_login.txt "Item 9 - Tentativas de login"
run 09_login.txt "lastb | head -20"
run 09_login.txt "grep -c 'Failed password' /var/log/auth.log"
run 09_login.txt "grep 'Failed password' /var/log/auth.log | tail -20"
run 09_login.txt "systemctl status fail2ban --no-pager"
run 09_login.txt "fail2ban-client status sshd"
run 09_login.txt "grep -E 'pam_faillock|pam_tally' /etc/pam.d/*"

# --- 10. Rede e kernel ---------------------------------------------------------
cab 10_kernel.txt "Item 10 - Parametros de rede e kernel"
for p in net.ipv4.ip_forward net.ipv4.conf.all.rp_filter net.ipv4.conf.default.rp_filter \
         net.ipv4.conf.all.accept_redirects net.ipv4.conf.all.send_redirects \
         net.ipv4.conf.all.accept_source_route net.ipv4.tcp_syncookies \
         net.ipv4.icmp_echo_ignore_broadcasts net.ipv4.conf.all.log_martians \
         net.ipv6.conf.all.accept_redirects kernel.randomize_va_space; do
    run 10_kernel.txt "sysctl $p"
done
run 10_kernel.txt "ls -l /etc/sysctl.d/"

# --- 11. Logs e auditoria ------------------------------------------------------
cab 11_logs.txt "Item 11 - Logs e auditoria"
run 11_logs.txt "ls -l /var/log"
run 11_logs.txt "systemctl status rsyslog auditd --no-pager"
run 11_logs.txt "tail -n 30 /var/log/auth.log"
run 11_logs.txt "grep -c sudo /var/log/auth.log"
run 11_logs.txt "journalctl -p warning -b --no-pager | tail -30"
run 11_logs.txt "last -n 10"
run 11_logs.txt "grep -v '^#' /etc/logrotate.conf | grep -v '^\s*$'"
run 11_logs.txt "crontab -l; ls -l /etc/cron.d /etc/cron.daily; cat /etc/crontab"
run 11_logs.txt "ls -l /etc/cron.allow /etc/cron.deny"

# --- 12. Arquivos sensiveis ----------------------------------------------------
cab 12_sensiveis.txt "Item 12 - Arquivos sensiveis"
run 12_sensiveis.txt "ls -l /etc/passwd /etc/shadow /etc/group /etc/gshadow /etc/sudoers"
run 12_sensiveis.txt "ls -l /etc/ssh/"
run 12_sensiveis.txt "ls -ld /root /root/.ssh /home/*/.ssh"
run 12_sensiveis.txt "ls -l /root/.ssh /home/*/.ssh"
run 12_sensiveis.txt "find /home /root -name 'id_*' -exec ls -l {} \; 2>/dev/null"
run 12_sensiveis.txt "ls -la /home/*/.bash_history /root/.bash_history"

# --- 13. Protocolos inseguros --------------------------------------------------
cab 13_protocolos.txt "Item 13 - Protocolos inseguros"
run 13_protocolos.txt "ss -tulpn | grep -E ':(21|23|25|69|80|110|111|139|143|445|512|513|514)\b'"
run 13_protocolos.txt "dpkg -l | grep -Ei 'telnet|ftp|rsh|rlogin|tftp|nis|talk|xinetd'"
run 13_protocolos.txt "rpm -qa | grep -Ei 'telnet|ftp|rsh'"

# --- 14. SUID / SGID -----------------------------------------------------------
cab 14_suid.txt "Item 14 - Arquivos SUID e SGID"
run 14_suid.txt "echo '--- SUID ---'; find / -xdev -perm -4000 -type f -exec ls -l {} \; 2>/dev/null"
run 14_suid.txt "echo '--- SGID ---'; find / -xdev -perm -2000 -type f -exec ls -l {} \; 2>/dev/null"

# --- Extras do slide de Hardening ----------------------------------------------
cab 16_extras.txt "Extras - Ctrl+Alt+Del, USB, historico"
run 16_extras.txt "systemctl is-enabled ctrl-alt-del.target; systemctl status ctrl-alt-del.target --no-pager"
run 16_extras.txt "ls /etc/modprobe.d/; grep -r usb-storage /etc/modprobe.d/"
run 16_extras.txt "grep -r HISTFILE /etc/profile /etc/profile.d/ /etc/bash.bashrc"

# --- Lynis (opcional) ----------------------------------------------------------
if command -v lynis >/dev/null; then
    echo "[*] Rodando lynis (pode demorar alguns minutos)..."
    lynis audit system --quiet --no-colors > "$OUT/17_lynis.txt" 2>&1
    grep -iE 'hardening[ _]index' /var/log/lynis-report.dat "$OUT/17_lynis.txt" 2>/dev/null \
        > "$OUT/17_lynis_indice.txt"
    {
        echo "warnings: $(grep -c '^warning\[\]=' /var/log/lynis-report.dat)"
        echo "sugestoes: $(grep -c '^suggestion\[\]=' /var/log/lynis-report.dat)"
    } >> "$OUT/17_lynis_indice.txt"
    cp /var/log/lynis-report.dat "$OUT/17_lynis-report.dat" 2>/dev/null
else
    echo "lynis nao instalado (sudo apt install lynis)" > "$OUT/17_lynis.txt"
fi

# Permissoes: dono = usuario que chamou o sudo; ninguem mais le
[[ -n "$SUDO_USER" ]] && chown -R "$SUDO_USER": "$BASE"
chmod -R go-rwx "$BASE"

echo "[+] Pronto. Arquivos em $OUT:"
ls -1 "$OUT"
echo
echo "ATENCAO: antes de colocar prints no relatorio, remova senhas, hashes e chaves."
