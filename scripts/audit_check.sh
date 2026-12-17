#!/bin/bash
echo "=============================================="
echo " AUDIT DE DURCISSEMENT LINUX - $(hostname)"
echo " Date : $(date)"
echo "=============================================="

echo -e "\n== 1. Configuration SSH =="
sudo grep -E "^PermitRootLogin|^PasswordAuthentication|^PubkeyAuthentication|^AllowUsers" /etc/ssh/sshd_config
sudo bash -c 'grep -E "^PermitRootLogin" /etc/ssh/sshd_config.d/*.conf 2>/dev/null'

echo -e "\n== 2. Règles sudo pour labuser1 =="
sudo cat /etc/sudoers.d/labuser1

echo -e "\n== 3. PAM faillock =="
authselect current
grep -E "^deny|^unlock_time" /etc/security/faillock.conf

echo -e "\n== 4. État SELinux =="
getenforce
sestatus | grep -E "SELinux status|Current mode"

echo -e "\n== 5. Services réseau en écoute =="
sudo ss -tulpn

echo -e "\n== 6. Services actifs au démarrage =="
systemctl list-unit-files --state=enabled | grep -v "disabled"

echo -e "\n== 7. Règles pare-feu =="
sudo firewall-cmd --list-all

echo -e "\n=============================================="
echo " FIN DE L'AUDIT"
echo "=============================================="
