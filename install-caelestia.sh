#!/usr/bin/env bash
set -euo pipefail

GREEN='\033[0;32m'
BLUE='\033[0;34m'
NC='\033[0m'

info() { echo -e "${BLUE}[INFO]${NC} $1"; }
success() { echo -e "${GREEN}[OK]${NC} $1"; }

if [ "$EUID" -eq 0 ]; then
    echo "Ошибка: Не запускайте этот скрипт через sudo или от имени root. Запустите от обычного пользователя."
    exit 1
fi

info "Запрос прав sudo для установки системных пакетов..."
sudo -v

# Поддерживаем сессию sudo активной до завершения скрипта
while true; do sudo -n true; sleep 60; kill -0 "$$" || exit; done 2>/dev/null &

# 1. Подготовка системы и установка пакетов из apt
info "Шаг 1: Обновление системы и установка пакетов apt..."
sudo apt update
sudo apt upgrade -y

# Ставим композитор, Quickshell и библиотеки Qt6 / C++ (без конфликтующего libsdl2-dev)
sudo apt install -y \
  hyprland xdg-desktop-portal-hyprland xdg-desktop-portal-gtk \
  quickshell git cmake ninja-build meson build-essential pkg-config curl unzip \
  qt6-base-dev qt6-declarative-dev qt6-svg-dev qt6-wayland-dev qt6-wayland \
  qt6-shader-baker qt6-shadertools-dev qt6-multimedia-dev libqt6multimedia6 \
  libqt6svg6 qt6-image-formats-plugins \
  libiniparser-dev libfftw3-dev libasound2-dev libpulse-dev libpipewire-0.3-dev \
  libwayland-dev wayland-protocols libjemalloc-dev libxcb1-dev \
  libdrm-dev libqalculate-dev libaubio-dev libsensors-dev

# Ставим системные утилиты, шрифты и Rust
sudo apt install -y \
  ddcutil brightnessctl network-manager lm-sensors power-profiles-daemon \
  python3-pip python3-gi gir1.2-gtk-3.0 grim slurp wl-clipboard cliphist \
  fuzzel libnotify-bin libxml2-utils jq foot thunar firefox \
  fonts-material-design-icons-iconfont cargo rustc


TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

# 2. Сборка зависимостей из исходников
info "Шаг 2А: Сборка и установка libcava..."
git clone "https://github.com/LukashonakV/cava.git" "$TMP_DIR/libcava"
meson setup "$TMP_DIR/libcava/build" "$TMP_DIR/libcava" --prefix=/usr --libdir=lib/x86_64-linux-gnu
ninja -C "$TMP_DIR/libcava/build"
sudo ninja -C "$TMP_DIR/libcava/build" install
sudo ldconfig

info "Шаг 2Б: Сборка и установка QML-модуля M3Shapes..."
git clone "https://github.com/soramanew/m3shapes.git" "$TMP_DIR/qt6-m3shapes"
cmake -S "$TMP_DIR/qt6-m3shapes" -B "$TMP_DIR/qt6-m3shapes/build" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX=/usr \
  -DCMAKE_INSTALL_LIBDIR=/usr/lib/x86_64-linux-gnu
cmake --build "$TMP_DIR/qt6-m3shapes/build"
sudo cmake --install "$TMP_DIR/qt6-m3shapes/build"
sudo ldconfig

info "Шаг 2В: Сборка и установка Caelestia Shell..."
rm -rf ~/.config/quickshell/caelestia
mkdir -p ~/.config/quickshell
git clone "https://github.com/caelestia-dots/shell.git" ~/.config/quickshell/caelestia

cmake -S ~/.config/quickshell/caelestia -B ~/.config/quickshell/caelestia/build -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX=/usr \
  -DINSTALL_LIBDIR=/usr/lib/x86_64-linux-gnu \
  -DINSTALL_QMLDIR=/usr/lib/x86_64-linux-gnu/qt6/qml \
  -DINSTALL_QSCONFDIR="$HOME/.config/quickshell/caelestia"

cmake --build ~/.config/quickshell/caelestia/build
sudo cmake --install ~/.config/quickshell/caelestia/build
sudo chown -R "$USER:$USER" ~/.config/quickshell/caelestia
sudo ldconfig

# 3. Установка шрифтов (Cascadia Code Nerd Font + Material Symbols Rounded)
info "Шаг 3: Загрузка и установка шрифтов..."
mkdir -p ~/.local/share/fonts/CascadiaCode ~/.local/share/fonts/MaterialSymbols

curl -fL --retry 3 "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/CascadiaCode.zip" -o "$TMP_DIR/CascadiaCode.zip"
unzip -oq "$TMP_DIR/CascadiaCode.zip" "*.ttf" -d ~/.local/share/fonts/CascadiaCode

# Дополнительно ставим актуальный Material Symbols Rounded (нужен для Caelestia)
git clone --depth 1 --filter=blob:none --sparse "https://github.com/google/material-design-icons.git" "$TMP_DIR/mdi"
git -C "$TMP_DIR/mdi" sparse-checkout set variablefont
cp "$TMP_DIR/mdi/variablefont/MaterialSymbolsRounded"*.ttf ~/.local/share/fonts/MaterialSymbols/MaterialSymbolsRounded.ttf

# Rubik (из официального репозитория Google Fonts)
git clone --depth 1 "https://github.com/googlefonts/rubik.git" "$TMP_DIR/rubik"
find "$TMP_DIR/rubik/fonts/variable" -name "*.ttf" -exec cp {} ~/.local/share/fonts/Rubik/ \;

fc-cache -fv > /dev/null

# 4. Установка caelestia-cli и Dart Sass
info "Шаг 4: Установка caelestia-cli и Dart Sass..."
git clone "https://github.com/caelestia-dots/cli.git" "$TMP_DIR/caelestia-cli"
pip install --user "$TMP_DIR/caelestia-cli" --break-system-packages
sudo ln -sf ~/.local/bin/caelestia /usr/local/bin/caelestia

curl -fL --retry 3 "https://github.com/sass/dart-sass/releases/download/1.108.2/dart-sass-1.108.2-linux-x64.tar.gz" -o "$TMP_DIR/dart-sass.tar.gz"
sudo rm -rf /opt/dart-sass
sudo tar -xzf "$TMP_DIR/dart-sass.tar.gz" -C /opt/
sudo ln -sf /opt/dart-sass/sass /usr/local/bin/sass

mkdir -p ~/Pictures/Wallpapers
caelestia scheme set -n shadotheme

# 5. Установка Dotfiles
info "Шаг 5: Копирование и настройка Dotfiles..."
if [ -d ~/.config/hypr ]; then
    mv ~/.config/hypr ~/.config/hypr.bak."$(date +%s)"
fi

git clone "https://github.com/caelestia-dots/caelestia.git" "$TMP_DIR/caelestia-dots"

mkdir -p ~/.config/hypr ~/.config/caelestia
for dir in hypr foot fish btop fastfetch; do
    if [ -d "$TMP_DIR/caelestia-dots/$dir" ]; then
        mkdir -p "$HOME/.config/$dir"
        cp -r "$TMP_DIR/caelestia-dots/$dir/." "$HOME/.config/$dir/"
    fi
done

if [ -f "$TMP_DIR/caelestia-dots/starship.toml" ]; then
    cp "$TMP_DIR/caelestia-dots/starship.toml" ~/.config/starship.toml
fi

cat << 'EOF' > ~/.config/caelestia/hypr-vars.lua
return {
  terminal = "foot",
  browser = "firefox",
  explorer = "thunar",
  editor = "code",
}
EOF

info "Сборка hyprland-per-window-layout через Cargo (это может занять пару минут)..."
cargo install hyprland-per-window-layout
sudo ln -sf ~/.cargo/bin/hyprland-per-window-layout /usr/local/bin/hyprland-per-window-layout

cat << 'EOF' > ~/.config/caelestia/hypr-user.lua
hl.config({
  input = {
    kb_layout = "us,ru",
    kb_options = "grp:alt_shift_toggle",
  },
  env = {
    "QT_QPA_PLATFORM,wayland;xcb",
    "GDK_BACKEND,wayland,x11"
  }
})

hl.exec_cmd("hyprland-per-window-layout")
hl.exec_cmd("wl-paste --type text --watch cliphist store")
hl.exec_cmd("wl-paste --type image --watch cliphist store")
EOF

# 6. Базовая конфигурация оболочки
info "Шаг 6: Создание базовой конфигурации shell.json..."
cat << 'EOF' > ~/.config/caelestia/shell.json
{
  "services": {
    "weatherUnits": "Celsius",
    "clockFormat": "TwentyFourHour"
  },
  "bar": {
    "statusIcons": [
      { "id": "lockStatus", "enabled": true },
      { "id": "audio", "enabled": false },
      { "id": "microphone", "enabled": false },
      { "id": "kbLayout", "enabled": true },
      { "id": "network", "enabled": true },
      { "id": "bluetooth", "enabled": true },
      { "id": "battery", "enabled": true }
    ]
  }
}
EOF

success "Установка Caelestia Shell и Hyprland успешно завершена!"
echo ""
echo "Дальнейшие действия:"
echo "1. Завершите текущий сеанс (Log Out)."
echo "2. На экране входа нажмите на значок шестерёнки и выберите Hyprland."
echo "3. Горячие клавиши: Super — лаунчер, Super + T — терминал, Ctrl + Super + Alt + R — перезапуск оболочки."
