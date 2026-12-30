# shellcheck shell=bash
# Browsers, Ollama and the drivers for the graphics card
#------------------------------------------------------------------------------
# The service of Ollama stays off: systemctl enable --now ollama
apps=(chromium firefox mesa ollama-vulkan)
# In WSL, Vulkan gets to the graphics card through Direct3D 12 of Windows.
[[ "${IS_WSL}" != true ]] || apps+=(vulkan-dzn)
pacman_install_available "${apps[@]}"
unset apps
aur_install google-chrome
