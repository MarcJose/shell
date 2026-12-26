# Migration notice for machines with the old, self-updating profile.
#
# The old profile downloaded this file from GitHub (branch main) on every boot
# and copied it over $PROFILE. That mechanism is replaced: the profile now
# lives in windows\profile.ps1 of a local clone and only updates to signed
# releases (see README). This file stays so old machines show how to switch
# instead of failing on a missing download. Until then it only loads the
# personal additions in Microsoft.PowerShell_profile.local.ps1.

$dotfilesClone = Join-Path $HOME '.dotfiles'
if (Test-Path -LiteralPath (Join-Path $dotfilesClone 'windows\profile.ps1')) {
    . (Join-Path $dotfilesClone 'windows\profile.ps1')
    Write-Warning "Dotfiles: run '& `"$dotfilesClone\windows\install.ps1`"' once to finish the switch."
} else {
    Write-Warning 'Dotfiles: this profile is outdated and no longer updates itself. To switch:'
    Write-Host "  git clone https://github.com/MarcJose/shell.git `"$dotfilesClone`""
    Write-Host "  & `"$dotfilesClone\windows\install.ps1`" -Release"

    # The new profile above loads this file itself.
    $dotfilesLocal = Join-Path (Split-Path -Parent $PROFILE) 'Microsoft.PowerShell_profile.local.ps1'
    if (Test-Path -LiteralPath $dotfilesLocal) {
        try { . $dotfilesLocal } catch { Write-Warning "Dotfiles: $dotfilesLocal failed: $_" }
    }
    Remove-Variable dotfilesLocal -ErrorAction SilentlyContinue
}
Remove-Variable dotfilesClone -ErrorAction SilentlyContinue
