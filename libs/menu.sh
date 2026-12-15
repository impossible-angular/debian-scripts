exitScript() {
  echoB
  echoB "------------------------------------------------------------"
  echoB "       Script execution finished. Goodbye!"
  echoB "------------------------------------------------------------"
  exit 0
}
export -f exitScript

showMenu() {
  local -n itemsRef="$1"
  local entry key label cmd
  local caption="${2:-Menu}"

  clear
  echoE "============================================================"
  echoE "                 ${caption}"
  [[ -n "${TARGET_USER:-}" ]] && echoE "     ${GREEN} Target User ${RED}${TARGET_USER}${GREEN} found at ${RED}${TARGET_HOME_DIR}${NC}"
  echoE "============================================================"
  echoE "------------------------------------------------------------"
  for entry in "${itemsRef[@]}"; do
    IFS='|' read -r key label cmd <<< "$entry"
    echoE "    ${key}) ${label}"
  done
  echoE "------------------------------------------------------------"
}

runMenuChoice() {
  local -n itemsRef="$1"
  local selected="$2"
  local entry key label cmd

  for entry in "${itemsRef[@]}"; do
    IFS='|' read -r key label cmd <<< "$entry"
    if [[ "$key" == "$selected" ]]; then
      eval "$cmd"
      return $?
    fi
  done

  return 1
}

menu() {
  local arrayName="$1"
  local caption="${2:-Menu}"
  local choice

  while true; do
    showMenu "$arrayName" "$caption"
    read -r -p "Enter choice [0-9]: " choice || break

    if runMenuChoice "$arrayName" "$choice"; then
      read -r -p "Press Enter to return to menu..." _ || true
    else
      echoE "Invalid option. Press Enter to try again."
      read -r _ || true
    fi
  done
}

export -f showMenu runMenuChoice menu