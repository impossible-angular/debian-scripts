checkAndZeroReservedBlocks() {
  local device="${1:-}"
  local tuneOut blockCount reservedCount blockSize reservedGiB

  if [[ -z "$device" ]]; then
    echoE "Usage: checkAndZeroReservedBlocks <device_or_mount_path>"
    return 1
  fi

  # If a mount path was passed instead of a block device, resolve its source device
  if [[ -e "$device" && ! -b "$device" ]]; then
    device="$(findmnt -no SOURCE --target "$device" 2>/dev/null || true)"
  fi

  if [[ -z "$device" || ! -b "$device" ]]; then
    echoE "Invalid or non-block device: ${1:-}"
    return 1
  fi

  if ! command -v tune2fs >/dev/null 2>&1; then
    echoE "tune2fs not found (install e2fsprogs)."
    return 1
  fi

  tuneOut="$(tune2fs -l "$device" 2>/dev/null || true)"
  if [[ -z "$tuneOut" ]]; then
    echoE "Unable to read ext2/ext3/ext4 superblock on $device (check permissions or filesystem type)."
    return 1
  fi

  blockCount="$(awk -F: '/^Block count:/ {gsub(/^[[:space:]]+/, "", $2); print $2}' <<< "$tuneOut")"
  reservedCount="$(awk -F: '/^Reserved block count:/ {gsub(/^[[:space:]]+/, "", $2); print $2}' <<< "$tuneOut")"
  blockSize="$(awk -F: '/^Block size:/ {gsub(/^[[:space:]]+/, "", $2); print $2}' <<< "$tuneOut")"

  blockCount="${blockCount:-0}"
  reservedCount="${reservedCount:-0}"
  blockSize="${blockSize:-4096}"

  reservedGiB="$(awk -v r="$reservedCount" -v b="$blockSize" 'BEGIN { printf "%.2f", (r * b) / (1024^3) }')"

  echoB "Device:          $device"
  echoE "Block count:     $blockCount"
  echoE "Block size:      $blockSize"
  echoE "Reserved blocks: $reservedCount (~${reservedGiB} GiB)"

  if (( reservedCount == 0 )); then
    echoE "Reserved blocks already set to 0. Nothing to change."
    return 0
  fi

  if yesNo "Set reserved blocks on $device to 0?"; then
    tune2fs -m 0 "$device"
    echoB "Updated reserved blocks on $device to 0."
  else
    echoE "Skipped changing reserved blocks on $device."
  fi
}

export -f checkAndZeroReservedBlocks

checkFreeSpaceOnMergerFS() {
  df -h /srv/jellyfin/media /mnt/branchA /mnt/branchB
}