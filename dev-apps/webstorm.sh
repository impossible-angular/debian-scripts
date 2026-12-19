#!/usr/bin/env bash
applyBashFlags
echoG "=============================== WebStorm IDE  ============================================"
echoE " It will:"
echoE "  - Download WebStorm IDE tarball from https://data.services.jetbrains.com"
echoE "  - Verify the SHA256 checksum"
echoE "  - Remove previous version if exists"
echoE "  - Extracting tar file to bin, lib, share"
installYesNo

isProcessRunning webstorm

tmp_dir="$(mktemp -d)"
trap 'rm -rf -- "${tmp_dir}"' EXIT
install_dir="/opt/webstorm"

api_url="https://data.services.jetbrains.com/products/releases?code=WS&latest=true&type=release"
json="$(curl -fsSL "$api_url")"

archive_url="$(printf '%s' "$json" | jq -r '.WS[0].downloads.linux.link')"
checksum_url="$(printf '%s' "$json" | jq -r '.WS[0].downloads.linux.checksumLink // empty')"
checksum_url="${checksum_url:-${archive_url}.sha256}"

archive_file="/tmp/$(basename "$archive_url")"
checksum_file="${archive_file}.sha256"

curl -fL "$archive_url" -o "$archive_file"
curl -fsSL "$checksum_url" -o "$checksum_file"

# remove old webstorm
removeDir $install_dir

# Extract the contents into /opt/webstorm
# --strip-components=1 ensures the files go directly into the folder
tar -xzf "$archive_file" -C "${install_dir}" --strip-components=1

# Create a Symlink (For Terminal Access)
ln -s /opt/webstorm/bin/webstorm.sh /usr/local/bin/webstorm

desktop_file_icon="${install_dir}/applications/webstorm.desktop"
# Create the Dash Icon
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