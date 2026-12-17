# Projet-03-Audit-du-durcissement-Linux-PAM-SELinux-et-administration-SSH

Projet réalisé dans le cadre du module **Audit de Sécurité** — Projet 03.
Objectif : mesurer et démontrer le niveau de durcissement d'un serveur Linux (Rocky Linux 9)
concernant l'administration SSH, les privilèges sudo, la robustesse PAM (anti-bruteforce)
et l'application effective de SELinux.

**Auteur** : Lahmar Youssef

## Sommaire
 
- [Machine virtuelle de test (prête à l'emploi)](#machine-virtuelle-de-test-prête-à-lemploi)
- [1. Contexte et objectifs](#1-contexte-et-objectifs)
- [2. Architecture mise en place](#2-architecture-mise-en-place)
- [3. Méthodologie d'audit](#3-méthodologie-daudit)
- [4. Outils utilisés](#4-outils-utilisés)
- [5. Tests effectués et résultats](#5-tests-effectués-et-résultats)
  - [5.1 Configuration SSH](#51-configuration-ssh)
  - [5.2 Restriction des privilèges sudo](#52-restriction-des-privilèges-sudo)
  - [5.3 Verrouillage de compte PAM (pam_faillock)](#53-verrouillage-de-compte-pam-pam_faillock)
  - [5.4 SELinux](#54-selinux)
  - [5.5 Audit des services réseau et du pare-feu](#55-audit-des-services-réseau-et-du-pare-feu)
  - [5.6 Script d'audit automatisé](#56-script-daudit-automatisé)
  - [5.7 Préparation de la machine virtuelle](#57-préparation-de-la-machine-virtuelle)
- [6. Vulnérabilités identifiées](#6-vulnérabilités-identifiées-état-initial-avant-durcissement)
- [7. Recommandations](#7-recommandations)
- [8. Résumé des contrôles effectués](#8-résumé-des-contrôles-effectués)
- [9. Rejouer l'audit](#9-rejouer-laudit)
- [10. Lien du dépôt GitHub du projet](#10-lien-du-dépôt-github-du-projet)
 
---

## Machine virtuelle de test (prête à l'emploi)

Une image VMware complète du lab, avec tous les durcissements déjà appliqués, est disponible ici :

🔗 **[Télécharger la VM (.zip, ~1,6 Go)](https://drive.google.com/file/d/1GInpi6jfrB6VF8iYw2GomHZTB1k__VLH/view?usp=drive_link)**

L'archive contient 3 fichiers indissociables (`.ovf`, `.vmdk`, `.mf`) à garder dans le même dossier.
Import : **VMware** → Fichier → Ouvrir le `.ovf` ; **VirtualBox** → Fichier → Importer un appliance.

| Compte | Mot de passe | Rôle |
|---|---|---|
| `labadmin` | `youssef.1313` | Membre du groupe `wheel`, accès sudo complet |
| `labuser1` | `qwerty123!` | Compte standard, privilèges sudo restreints |

⚠️ La connexion SSH se fait **uniquement par clé** (mot de passe désactivé, voir section 5.1).
Pour un accès direct, utiliser la **console VMware/VirtualBox** (login texte classique).
L'adresse IP peut varier selon le réseau (DHCP) — utiliser `ip a` après démarrage.

---

## 1. Contexte et objectifs

Ce projet a pour but d'évaluer le niveau de durcissement d'un serveur Linux et de vérifier
la maîtrise des accès administratifs et des privilèges. L'audit porte sur quatre axes
principaux : la configuration SSH, la gestion des privilèges sudo, la robustesse PAM
face aux attaques par force brute, et l'application effective de SELinux.

Chaque contrôle a fait l'objet d'une configuration **puis d'un test actif** destiné à
prouver son efficacité réelle, et non d'une simple revue de configuration passive.

## 2. Architecture mise en place

- **Hyperviseur** : VMware Workstation
- **Système audité** : Rocky Linux 9.9 (Blue Onyx), installation Minimal
- **IP de la VM** : 192.168.45.138 (DHCP, interface `ens160`)
- **Comptes de test** :
  - `labadmin` (membre du groupe `wheel`, compte d'administration)
  - `labuser1` (compte standard, privilèges restreints, mot de passe : `qwerty123!`)

![Boot de l'installeur](screenshots/01_boot_menu.png)
![Installation Summary](screenshots/02_installation_summary.png)
![Premier login réussi](screenshots/03_premier_login.png)
![Adresse IP de la VM](screenshots/04_ip_a.png)
![Création des comptes de test](screenshots/05_creation_comptes.png)

## 3. Méthodologie d'audit

L'audit a été mené en plusieurs phases successives :
1. Durcissement et test de la configuration SSH
2. Restriction des privilèges sudo pour un compte standard
3. Configuration et test du verrouillage de compte via PAM (pam_faillock)
4. Vérification de l'état SELinux et démonstration d'un refus d'accès réel
5. Audit des services réseau exposés et du pare-feu
6. Script d'audit automatisé
7. Préparation de la VM pour évaluation

## 4. Outils utilisés

- `sshd` / `ssh-keygen` / `ssh-copy-id` — configuration et test de l'authentification SSH
- `visudo` — gestion des règles de privilèges sudo
- `authselect` — gestion du profil PAM (profil `minimal` avec `pam_faillock`)
- `faillock` — vérification et gestion du verrouillage de comptes
- `getenforce`, `sestatus`, `ausearch`, `restorecon` — audit et correction SELinux
- `ss`, `systemctl`, `firewall-cmd` — audit des services et du pare-feu
- Script bash personnalisé (`audit_check.sh`) — automatisation de la vérification globale

## 5. Tests effectués et résultats

### 5.1 Configuration SSH

**Contrôles appliqués** (`/etc/ssh/sshd_config`) :
```
PermitRootLogin no
PasswordAuthentication no
PubkeyAuthentication yes
AllowUsers labadmin labuser1
```

**Point d'attention découvert pendant l'audit** : le fichier d'override généré par
l'installeur Anaconda (`/etc/ssh/sshd_config.d/01-permitrootlogin.conf`) contenait encore
`PermitRootLogin yes` et était inclus **en priorité** dans `sshd_config` (via `Include`
en tout début de fichier). OpenSSH retenant la première valeur rencontrée pour une
directive donnée, ce fichier annulait silencieusement la restriction posée dans le
fichier principal. Il a été corrigé, puis la cohérence de l'ensemble vérifiée par `grep`
avant redémarrage. Ce point illustre l'importance de vérifier l'intégralité des fichiers
inclus lors d'un audit SSH, pas seulement le fichier principal.

**Tests réalisés** :
- Connexion par clé SSH : **réussie** sans mot de passe
- Connexion par mot de passe (`labadmin`) : **refusée** — `Permission denied (publickey,gssapi-keyex,gssapi-with-mic)`
- Connexion en `root` : **refusée** — confirmée par le journal serveur :
  `User root from 192.168.45.1 not allowed because not listed in AllowUsers`

![Génération de la clé SSH](screenshots/06_ssh_keygen.png)
![Connexion par clé réussie](screenshots/07_connexion_cle.png)
![sshd_config avant durcissement](screenshots/08_sshd_config_avant.png)
![sshd_config après durcissement](screenshots/09_sshd_config_apres.png)
![Découverte de l'override Anaconda](screenshots/10_decouverte_override.png)
![Confirmation du correctif](screenshots/11_confirmation_correctif.png)
![Test de syntaxe et redémarrage](screenshots/12_test_syntaxe_restart.png)
![Test de connexion par clé depuis le client](screenshots/13_test_connexion_cle.png)
![Refus mot de passe et root](screenshots/14_tests_refus_mdp_root.png)
![Journal /var/log/secure](screenshots/15_logs_secure.png)

### 5.2 Restriction des privilèges sudo

Règle appliquée pour `labuser1` via `/etc/sudoers.d/labuser1` :
```
labuser1 ALL=(ALL) /usr/bin/systemctl status sshd, /usr/bin/whoami
```

**Tests réalisés** :
- `sudo systemctl status sshd` : **autorisé**
- `sudo systemctl restart sshd` : **refusé** — `labuser1 is not allowed to execute '/bin/systemctl restart sshd'...`
- `sudo whoami` : **autorisé**, confirme l'élévation effective vers root pour la commande permise

![Règle sudoers confirmée](screenshots/16_sudoers_regle.png)
![Tests des privilèges sudo](screenshots/17_tests_sudo.png)

### 5.3 Verrouillage de compte PAM (pam_faillock)

Activation via `authselect select minimal with-faillock --force`, avec configuration explicite
(`/etc/security/faillock.conf`) :
```
deny = 3
unlock_time = 60
```
*(valeur réduite à 60 secondes à des fins de démonstration en laboratoire ; une valeur
de production recommandée serait de 600 secondes ou plus)*

**Tests réalisés** :
- 3 tentatives de connexion échouées sur `labuser1` → confirmées via `faillock --user labuser1`
  (3 entrées marquées valides)
- Après le délai de verrouillage, connexion avec le bon mot de passe : **réussie**,
  avec trace explicite : `There were 4 failed login attempts since the last successful login`

![Configuration faillock.conf](screenshots/18_faillock_conf.png)
![3 échecs et faillock --user](screenshots/19_echecs_faillock.png)
![Déverrouillage après délai](screenshots/20_deverrouillage.png)

### 5.4 SELinux

**État vérifié** :
```
SELinux status: enabled
Current mode: enforcing
Mode from config file: enforcing
```

**Démonstration du refus effectif** : un fichier créé dans `/home/labadmin` (contexte
`user_home_t`) a été déplacé avec `mv` vers `/var/www/html/` sans restauration de contexte
(`mv` conserve le contexte d'origine, contrairement à `cp`). Résultat :
- Accès HTTP au fichier : **403 Forbidden**
- Confirmation via le journal d'audit :
```
type=AVC: denied { read } for pid=17385 comm="httpd" name="test_selinux.html"
scontext=system_u:system_r:httpd_t:s0 tcontext=unconfined_u:object_r:user_home_t:s0
```

**Correction appliquée** :
```bash
restorecon -Rv /var/www/html/
```
Résultat : contexte relabellisé en `httpd_sys_content_t`, accès HTTP rétabli avec succès.

![getenforce et sestatus](screenshots/21_getenforce_sestatus.png)
![Page servie avec succès (baseline)](screenshots/22_httpd_baseline_ok.png)
![Refus SELinux 403](screenshots/23_refus_selinux_403.png)
![Journal AVC](screenshots/24_log_avc.png)
![Correction restorecon réussie](screenshots/25_restorecon_succes.png)

### 5.5 Audit des services réseau et du pare-feu

**Services en écoute** (`ss -tulpn`) : uniquement `chronyd` (local), `sshd` (22), `httpd` (80,
installé pour les besoins de la démonstration SELinux). Aucun service superflu détecté.

**Services activés au démarrage** : 31 unités, toutes standards pour une installation
Rocky Linux Minimal (`auditd`, `chronyd`, `crond`, `firewalld`, `sshd`, `sssd`...).
Aucun service non désiré identifié.

**Pare-feu (`firewall-cmd --list-all`)** : seuls les services `cockpit`, `dhcpv6-client`
et `ssh` sont explicitement autorisés sur la zone `public`. Le port 80 (httpd) n'est
**pas** ouvert dans le pare-feu, bien que le service soit actif — constat positif illustrant
un principe de défense en profondeur : même un service lancé reste inaccessible depuis
le réseau tant qu'il n'est pas explicitement autorisé.

![Services en écoute](screenshots/26_ss_tulpn.png)
![Services actifs au démarrage](screenshots/27_unit_files_enabled.png)

### 5.6 Script d'audit automatisé

Un script `audit_check.sh` (voir ci-dessous) centralise l'ensemble des vérifications
ci-dessus en une seule exécution, facilitant les audits répétés ou la vérification rapide
de l'état de durcissement du système. Une première exécution a révélé une erreur de
permission (oubli d'un `sudo` dans le script) ; après correction, le script s'exécute
intégralement sans erreur.

![Contenu du script audit_check.sh](screenshots/28_script_audit_check.png)
![Exécution finale du script](screenshots/29_execution_script_finale.png)

### 5.7 Préparation de la machine virtuelle

La VM complète a été exportée au format OVF depuis VMware Workstation (**Fichier → Exporter
vers OVF**), produisant trois fichiers indissociables (`.ovf`, `.vmdk` de 1,63 Go, `.mf`),
regroupés en une archive et mis à disposition via le lien de téléchargement en haut de
ce document (le dépôt GitHub ne pouvant héberger un fichier de cette taille).

![Export VMware en cours](screenshots/30_export_vmware.png)
![Fichiers exportés](screenshots/31_fichiers_exportes.png)
![Upload sur Google Drive](screenshots/32_upload_drive.png)

## 6. Vulnérabilités identifiées (état initial avant durcissement)

- Authentification SSH par mot de passe initialement active (risque de force brute à distance)
- Connexion root SSH initialement possible
- Absence de restriction sudo granulaire pour les comptes non-administrateurs
- Absence de politique de verrouillage de compte après échecs d'authentification
- Fichier de contexte SELinux incorrect pouvant exposer des données sensibles via un
  service web mal configuré (risque démontré via le test de déplacement de fichier)

## 7. Recommandations

- Maintenir l'authentification SSH par clé uniquement, avec rotation périodique des clés
- Étendre la restriction `AllowUsers` à mesure que de nouveaux comptes sont créés
- Définir des règles sudo nominatives et limitées au strict nécessaire pour chaque rôle
- Conserver `unlock_time` à une valeur de production réaliste (≥ 600 secondes) en dehors
  du contexte de test
- Maintenir SELinux en mode `Enforcing` et utiliser systématiquement `restorecon` après
  tout déplacement de fichier impliquant un changement de contexte
- Documenter et réviser périodiquement les règles de pare-feu à mesure que de nouveaux
  services sont installés

## 8. Résumé des contrôles effectués

| Contrôle | Résultat |
|---|---|
| SSH : connexion par clé uniquement | ✅ Conforme |
| SSH : root login désactivé (y compris override Anaconda corrigé) | ✅ Conforme |
| sudo : privilèges restreints par utilisateur | ✅ Conforme |
| PAM : verrouillage après 3 échecs | ✅ Conforme |
| SELinux : mode Enforcing actif | ✅ Conforme |
| SELinux : refus effectif sur mauvais contexte, puis correction | ✅ Démontré |
| Pare-feu : port 80 non exposé malgré httpd actif | ✅ Conforme (défense en profondeur) |
| Services actifs au démarrage | ✅ Aucun service superflu détecté |

## 9. Rejouer l'audit

```bash
chmod +x audit_check.sh
./audit_check.sh
```

## 10. Lien du dépôt GitHub du projet

https://github.com/yousseflhmr-boop/Projet-03-Audit-du-durcissement-Linux-PAM-SELinux-et-administration-SSH
