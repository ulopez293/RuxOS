#!/usr/bin/env bash
# RuxOS Trabajo: prepara un Ubuntu 24.04 LTS para trabajar, con el aspecto de RuxOS.
#
# Esta edición usa el kernel Linux de Ubuntu. No es el kernel propio de RuxOS.
# No redistribuye programas de nadie: los descarga de los repositorios oficiales de cada
# empresa y comprueba que su clave de firma sea exactamente la esperada.
#
# Uso:  bash instalar.sh [--sin componente]...   (se puede repetir sin riesgo)
# Componentes: edge teams vscode docker claude workspaces seguridad aspecto

set -euo pipefail

TODOS="edge teams vscode docker claude workspaces seguridad aspecto"
OMITIR=" "
azul=$'\e[1;34m'; verde=$'\e[1;32m'; ambar=$'\e[1;33m'; rojo=$'\e[1;31m'; fin=$'\e[0m'
paso()  { printf '\n%s==> %s%s\n' "$azul" "$*" "$fin"; }
bien()  { printf '%s  [ OK ]%s %s\n' "$verde" "$fin" "$*"; }
aviso() { printf '%s  [AVISO]%s %s\n' "$ambar" "$fin" "$*"; }
error() { printf '%s  [ERROR]%s %s\n' "$rojo" "$fin" "$*" >&2; exit 1; }

while [ $# -gt 0 ]; do
  case "$1" in
    --sin) [ $# -ge 2 ] || error "falta el componente después de --sin"
           [[ " $TODOS " == *" $2 "* ]] || error "componente desconocido: $2 (hay: $TODOS)"
           OMITIR+="$2 "; shift 2 ;;
    -h|--help|--ayuda) sed -n '2,12p' "$0"; exit 0 ;;
    *) error "opción desconocida: $1" ;;
  esac
done
quiere() { [[ "$OMITIR" != *" $1 "* ]]; }

# ───────────── Comprobaciones ─────────────
[ "$(id -u)" -ne 0 ] || error "ejecútalo con tu usuario normal, no como root (pedirá tu contraseña)"
. /etc/os-release
[ "${ID:-}" = ubuntu ] && [ "${VERSION_ID:-}" = 24.04 ] || error "hace falta Ubuntu 24.04 LTS (esto es ${PRETTY_NAME:-desconocido})"
[ "$(dpkg --print-architecture)" = amd64 ] || error "hace falta un PC de 64 bits (amd64)"
libre=$(df --output=avail -BG / | tail -1 | tr -dc 0-9)
[ "$libre" -ge 12 ] || error "hacen falta 12 GB libres y hay $libre"

echo "RuxOS Trabajo instalará:"
for c in $TODOS; do quiere "$c" && echo "  · $c"; done
echo "Al instalar estos programas aceptas las licencias de Microsoft, Docker, Anthropic y Amazon."
sudo true || error "tu usuario necesita permisos de administrador (sudo)"
# Mantiene el permiso durante la instalación.
while sleep 50; do sudo -n true 2>/dev/null || exit; done & VIVO=$!
trap 'kill $VIVO 2>/dev/null || true' EXIT

export DEBIAN_FRONTEND=noninteractive
APT=(sudo DEBIAN_FRONTEND=noninteractive apt-get -y -q -o DPkg::Lock::Timeout=300)

paso "Herramientas básicas"
"${APT[@]}" update
"${APT[@]}" install ca-certificates curl gnupg
bien "listas"

# clave <url> <destino> <huella>: descarga una clave y exige que sea la esperada.
clave() {
  local tmp huella
  tmp=$(mktemp -d)
  curl -fsSL --proto '=https' --retry 3 -o "$tmp/k" "$1" || error "no se pudo descargar $1"
  huella=$(GNUPGHOME="$tmp" gpg --batch --show-keys --with-colons "$tmp/k" 2>/dev/null | awk -F: '/^pub/{p=1} /^fpr/&&p{print $10; p=0}')
  # Primera clave principal del archivo; no se acepta ninguna otra clave principal inesperada.
  [ "$(head -1 <<<"$huella")" = "$3" ] || error "la clave de $1 no es la esperada: no se instala nada de ahí"
  case "$2" in
    *.gpg) GNUPGHOME="$tmp" gpg --batch --yes --dearmor -o "$tmp/o" "$tmp/k" ;;
    *) mv "$tmp/k" "$tmp/o" ;;
  esac
  sudo install -D -m 0644 "$tmp/o" "$2"
  rm -rf "$tmp"
  bien "clave verificada: ${3: -16}"
}
fuente() { sudo tee "/etc/apt/sources.list.d/$1" >/dev/null; }

paso "Repositorios oficiales"
MICROSOFT=BC528686B50D79E339D3721CEB3E94ADBE1229CF
ANTHROPIC=31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE
DOCKER=9DC858229FC7DD38854AE2D88D81803C0EBFCD88
AMAZON=A6BF651A1797E7C4A825CA2FBEB35010ADB332E7
PAQUETES=()
if quiere edge || quiere teams || quiere vscode; then
  clave https://packages.microsoft.com/keys/microsoft.asc /usr/share/keyrings/microsoft.gpg $MICROSOFT
fi
if quiere edge || quiere teams; then
  # Al instalarse, Edge guarda esta misma fuente como microsoft-edge.sources: no se duplica.
  [ -e /etc/apt/sources.list.d/microsoft-edge.sources ] ||
    fuente microsoft-edge.list <<<"deb [arch=amd64 signed-by=/usr/share/keyrings/microsoft.gpg] https://packages.microsoft.com/repos/edge stable main"
  PAQUETES+=(microsoft-edge-stable)
fi
if quiere vscode; then
  sudo rm -f /etc/apt/sources.list.d/vscode.list
  fuente vscode.sources <<'F'
Types: deb
URIs: https://packages.microsoft.com/repos/code
Suites: stable
Components: main
Architectures: amd64
Signed-By: /usr/share/keyrings/microsoft.gpg
F
  echo "code code/add-microsoft-repo boolean false" | sudo debconf-set-selections
  PAQUETES+=(code)
fi
if quiere docker; then
  clave https://download.docker.com/linux/ubuntu/gpg /etc/apt/keyrings/docker.asc $DOCKER
  fuente docker.sources <<'F'
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: noble
Components: stable
Architectures: amd64
Signed-By: /etc/apt/keyrings/docker.asc
F
  PAQUETES+=(docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin docker-ce-rootless-extras uidmap dbus-user-session)
fi
if quiere claude; then
  clave https://downloads.claude.ai/claude-desktop/key.asc /usr/share/keyrings/claude-desktop-archive-keyring.asc $ANTHROPIC
  clave https://downloads.claude.ai/keys/claude-code.asc /etc/apt/keyrings/claude-code.asc $ANTHROPIC
  fuente claude-desktop.list <<<"deb [arch=amd64,arm64 signed-by=/usr/share/keyrings/claude-desktop-archive-keyring.asc] https://downloads.claude.ai/claude-desktop/apt/stable stable main"
  fuente claude-code.list <<<"deb [signed-by=/etc/apt/keyrings/claude-code.asc] https://downloads.claude.ai/claude-code/apt/stable stable main"
  PAQUETES+=(claude-desktop claude-code)
fi
if quiere workspaces; then
  clave https://workspaces-client-linux-public-key.s3-us-west-2.amazonaws.com/ADB332E7.asc /etc/apt/keyrings/amazon-workspaces.asc $AMAZON
  fuente amazon-workspaces-clients.list <<<"deb [arch=amd64 signed-by=/etc/apt/keyrings/amazon-workspaces.asc] https://d3nt0h4h6pmmc4.cloudfront.net/ubuntu noble main"
  PAQUETES+=(workspacesclient)
fi
quiere seguridad && PAQUETES+=(ufw unattended-upgrades apparmor)
quiere aspecto && PAQUETES+=(dconf-cli librsvg2-common)

paso "Programas (varios minutos según tu conexión)"
"${APT[@]}" update
"${APT[@]}" install "${PAQUETES[@]}"
bien "instalados"

# ───────────── Docker sin permisos de administrador ─────────────
if quiere docker; then
  paso "Docker en modo sin root"
  # El grupo «docker» equivale a ser administrador. Así, un contenedor malicioso que
  # escape solo tendría los permisos de tu usuario.
  sudo systemctl disable --now docker.service docker.socket containerd.service >/dev/null 2>&1 || true
  if [ -n "${XDG_RUNTIME_DIR:-}" ] && systemctl --user show-environment >/dev/null 2>&1; then
    # --force: el Docker del sistema acaba de desactivarse a propósito.
    dockerd-rootless-setuptool.sh install --force >/tmp/ruxos-docker.log 2>&1 \
      && docker info --format '{{.SecurityOptions}}' 2>/dev/null | grep -q rootless \
      && bien "Docker activo sin root" \
      || aviso "Docker no arrancó; revisa /tmp/ruxos-docker.log"
  else
    aviso "abre una sesión de escritorio y ejecuta: dockerd-rootless-setuptool.sh install --force"
  fi
fi

# ───────────── Teams ─────────────
if quiere teams; then
  paso "Microsoft Teams (app web oficial)"
  sudo tee /usr/share/applications/ruxos-teams.desktop >/dev/null <<'F'
[Desktop Entry]
Type=Application
Name=Microsoft Teams
Comment=Teams como app web en Microsoft Edge
Exec=microsoft-edge-stable --app=https://teams.microsoft.com/v2/
Icon=ruxos-teams
Categories=Network;Office;InstantMessaging;
StartupNotify=true
F
  # Icono neutro propio: no se copia el logotipo de Microsoft.
  sudo install -d /usr/share/icons/hicolor/scalable/apps
  sudo tee /usr/share/icons/hicolor/scalable/apps/ruxos-teams.svg >/dev/null <<'F'
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect width="64" height="64" rx="14" fill="#5358c9"/><path d="M14 18h36a4 4 0 0 1 4 4v18a4 4 0 0 1-4 4H32l-10 9v-9h-8a4 4 0 0 1-4-4V22a4 4 0 0 1 4-4z" fill="#fff"/><g fill="#5358c9"><circle cx="22" cy="31" r="3"/><circle cx="32" cy="31" r="3"/><circle cx="42" cy="31" r="3"/></g></svg>
F
  sudo gtk-update-icon-cache -q /usr/share/icons/hicolor 2>/dev/null || true
  bien "acceso directo creado"
fi

# ───────────── Navegador ─────────────
if quiere edge; then
  paso "Navegador con ajustes seguros"
  sudo install -d /etc/opt/edge/policies/recommended
  sudo tee /etc/opt/edge/policies/recommended/ruxos.json >/dev/null <<'F'
{
  "SmartScreenEnabled": true,
  "SmartScreenPuaEnabled": true,
  "TrackingPrevention": 2,
  "AutomaticHttpsDefault": 2,
  "BackgroundModeEnabled": false
}
F
  bien "protección contra sitios y descargas maliciosos, rastreadores limitados (puedes cambiarlo)"
fi

# Cowork, dentro de la app de Claude, usa una máquina virtual aislada.
if quiere claude && getent group kvm >/dev/null; then sudo usermod -aG kvm "$USER"; fi

# ───────────── Seguridad ─────────────
if quiere seguridad; then
  paso "Seguridad"
  sudo ufw default deny incoming >/dev/null
  sudo ufw default allow outgoing >/dev/null
  if [ -n "${SSH_CONNECTION:-}" ]; then
    sudo ufw allow OpenSSH >/dev/null
    aviso "estás conectado por SSH: se deja abierto ese puerto"
  fi
  sudo ufw --force enable >/dev/null
  bien "cortafuegos: nadie puede iniciar conexiones hacia tu PC"
  sudo tee /etc/apt/apt.conf.d/52ruxos-actualizaciones >/dev/null <<'F'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
Unattended-Upgrade::Origins-Pattern {
  "site=packages.microsoft.com";
  "site=downloads.claude.ai";
  "site=d3nt0h4h6pmmc4.cloudfront.net";
};
F
  bien "actualizaciones de seguridad automáticas (Ubuntu, Edge, VS Code, Claude y WorkSpaces)"
  sudo tee /etc/sysctl.d/60-ruxos.conf >/dev/null <<'F'
# Menos información del kernel para un atacante local
kernel.kptr_restrict = 2
kernel.dmesg_restrict = 1
kernel.kexec_load_disabled = 1
# Red: no aceptar cambios de ruta de terceros
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv6.conf.all.accept_redirects = 0
net.ipv6.conf.default.accept_redirects = 0
net.ipv4.conf.all.send_redirects = 0
F
  sudo sysctl -q -p /etc/sysctl.d/60-ruxos.conf
  bien "kernel reforzado"
fi

# ───────────── Aspecto ─────────────
if quiere aspecto; then
  paso "Aspecto RuxOS"
  sudo install -d /usr/share/backgrounds/ruxos
  sudo tee /usr/share/backgrounds/ruxos/ruxos.svg >/dev/null <<'F'
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 2560 1440" width="2560" height="1440">
<defs><linearGradient id="f" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#070b18"/><stop offset="1" stop-color="#10264f"/></linearGradient></defs>
<rect width="2560" height="1440" fill="url(#f)"/>
<path d="M0 0V1440M96 0V1440M192 0V1440M288 0V1440M384 0V1440M480 0V1440M576 0V1440M672 0V1440M768 0V1440M864 0V1440M960 0V1440M1056 0V1440M1152 0V1440M1248 0V1440M1344 0V1440M1440 0V1440M1536 0V1440M1632 0V1440M1728 0V1440M1824 0V1440M1920 0V1440M2016 0V1440M2112 0V1440M2208 0V1440M2304 0V1440M2400 0V1440M2496 0V1440M0 0H2560M0 96H2560M0 192H2560M0 288H2560M0 384H2560M0 480H2560M0 576H2560M0 672H2560M0 768H2560M0 864H2560M0 960H2560M0 1056H2560M0 1152H2560M0 1248H2560M0 1344H2560M0 1440H2560" stroke="#2f8cff" stroke-opacity=".07" stroke-width="2"/>
<g transform="translate(1500 260) scale(7)" opacity=".5">
<defs>
<linearGradient id="azul" x1="0" y1="0" x2="1" y2="1">
<stop offset="0" stop-color="#8ad8ff"/>
<stop offset=".45" stop-color="#2f8cff"/>
<stop offset="1" stop-color="#1640c2"/>
</linearGradient>
<mask id="cortes">
<rect width="128" height="128" fill="#fff"/>
<g fill="#000">
<path d="M73 43l15-2-6 5.5z"/>
<path d="M110 49l5.5 1-4 2.5z"/>
</g>
<g stroke="#000" stroke-width="2.2" fill="none" stroke-linecap="round" stroke-linejoin="round">
<path d="M62 35l6 18 13 10"/>
<path d="M49 82l12 7 11-5"/>
<path d="M50 100l13 6 11-4"/>
</g>
</mask>
</defs>
<g fill="url(#azul)" mask="url(#cortes)">
<path d="M46 35C34 21 22 13 3 8c15 9 25 19 34 34z"/>
<path d="M55 31C49 19 45 10 36 2c4 14 6 24 7 35z"/>
<path d="M38 42 56 30l18 2 10 6 12 2 22 8 4 6-10 2-16 2-12 4-2 2 20 2 8 4-14 4-18 2-8 6c-4 14 0 26 10 42H46c-6-20-10-38-6-54 2-12-4-20-2-30z"/>
<path d="M106 57.5l-3 .4 1.6 5zM97 58.8l-3 .5 1.6 5z"/>
<path d="M40 55 27 58l13 7zM38 73 23 78l15 5zM40 93 25 100l16 2zM44 111 31 119l15-1z"/>
</g>
</g>
</svg>
F
  sudo install -d /etc/dconf/profile /etc/dconf/db/local.d
  [ -f /etc/dconf/profile/user ] || echo "user-db:user" | sudo tee /etc/dconf/profile/user >/dev/null
  grep -q '^system-db:local$' /etc/dconf/profile/user || echo "system-db:local" | sudo tee -a /etc/dconf/profile/user >/dev/null
  # Son valores por defecto: tus propios cambios siempre mandan.
  sudo tee /etc/dconf/db/local.d/00-ruxos >/dev/null <<'F'
[org/gnome/desktop/background]
picture-uri='file:///usr/share/backgrounds/ruxos/ruxos.svg'
picture-uri-dark='file:///usr/share/backgrounds/ruxos/ruxos.svg'
picture-options='zoom'
primary-color='#0b1530'

[org/gnome/desktop/interface]
color-scheme='prefer-dark'
gtk-theme='Yaru-blue-dark'
icon-theme='Yaru-blue'

[org/gnome/desktop/screensaver]
lock-enabled=true
picture-uri='file:///usr/share/backgrounds/ruxos/ruxos.svg'

[org/gnome/desktop/session]
idle-delay=uint32 300

[org/gnome/desktop/media-handling]
autorun-never=true

[org/gnome/shell]
favorite-apps=['microsoft-edge.desktop', 'ruxos-teams.desktop', 'com.microsoft.VSCode.desktop', 'com.anthropic.Claude.desktop', 'com.amazon.workspacesclient.desktop', 'org.gnome.TextEditor.desktop', 'org.gnome.Nautilus.desktop', 'org.gnome.Terminal.desktop']
F
  sudo dconf update
  bien "fondo, tema oscuro azul y barra con tus programas"
fi

paso "Listo"
echo "Cierra la sesión y vuelve a entrar para verlo todo."
quiere docker && echo "Comprueba Docker con:  docker run --rm hello-world"
quiere claude && echo "Claude: abre la app, o escribe «claude» en una terminal dentro de tu proyecto."
exit 0
