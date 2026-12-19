#!/usr/bin/env bash
applyBashFlags
clear
echoG "=============================== WebStorm IDE  ============================================"
echoE " It will:"
echoE "  - Download WebStorm IDE tarball from https://data.services.jetbrains.com"
echoE "  - Verify the SHA256 checksum"
echoE "  - Remove previous version if exists"
echoE "  - Extracting tarball to /opt/webstorm"
echoE "  - Create a Symlink (For Terminal Access)"
echoE "  - Create the Dash Icon"
installYesNo

tmp_dir="$(mktemp -d)"
trap 'rm -rf -- "${tmp_dir}"' EXIT

install_dir="/opt/webstorm"
if processByPattern "exist" webstorm; then
  echoR "Close WebStorm first, then re-run this script."
  if yesNo "Do you want to kill it from script?"; then
    processByPattern "kill" webstorm
  else
    exit 1
  fi
fi

api_url="https://data.services.jetbrains.com/products/releases?code=WS&latest=true&type=release"
json="$(curl -fsSL "$api_url")"

archive_url="$(printf '%s' "$json" | jq -r '.WS[0].downloads.linux.link')"
checksum_url="$(printf '%s' "$json" | jq -r '.WS[0].downloads.linux.checksumLink // empty')"
checksum_url="${checksum_url:-${archive_url}.sha256}"

archive_file="/tmp/$(basename "$archive_url")"
checksum_file="${archive_file}.sha256"

echoG "Downloads $archive_file and $checksum_file"
curl -fL "$archive_url" -o "$archive_file"
curl -fsSL "$checksum_url" -o "$checksum_file"

verifyingSHA256checksum $checksum_file $archive_file

echoG "Remove old WebStorm dir after downloading and verifying the new tarball"
removeDir $install_dir
mkdir -p "$install_dir"

echoG "Extract the contents into /opt/webstorm"
# --strip-components=1 ensures the files go directly into the folder
tar -xzf "$archive_file" -C "$install_dir" --strip-components=1

echoG "Create or replace a Symlink (For Terminal Access)"
ln -sfn "${install_dir}/bin/webstorm.sh" /usr/local/bin/webstorm

echoG "Create the Dash Icon"
setTargetDesktopUser
desktop_file_icon="${TARGET_HOME_DIR}/.local/share/applications/webstorm.desktop"
cat <<EOF > "${desktop_file_icon}"
[Desktop Entry]
Version=1.0
Type=Application
Name=WebStorm
Icon=/opt/webstorm/bin/webstorm.svg
Exec="/opt/webstorm/bin/webstorm.sh" %f
Comment=The smartest JavaScript IDE
Categories=Development;IDE;
Terminal=false
StartupWMClass=jetbrains-webstorm
EOF

# Set execute permission
chmod +x /opt/webstorm/bin/webstorm.sh

echoG "=============================== WebStorm IDE Installed ==================================="