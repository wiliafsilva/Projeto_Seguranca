# =============================================================================
# criar_vm.ps1 - Cria a VM "ubuntu-lab" no VirtualBox para a atividade de
# Pentest e Hardening.
#
# Uso (PowerShell, no Windows):
#   powershell -ExecutionPolicy Bypass -File criar_vm.ps1 -Iso "C:\Users\...\ubuntu-24.04.x-live-server-amd64.iso"
#
# Rede:
#   Placa 1 = NAT (internet, para instalar pacotes) + redirecionamento
#             localhost:2222 -> VM:22 (SSH/SCP a partir do Windows)
#   Placa 2 = Host-only (rede isolada Windows <-> VM, usada no pentest)
# Os discos ficam em %USERPROFILE%\VirtualBox VMs (fora do OneDrive).
# =============================================================================
param(
    [Parameter(Mandatory = $true)][string]$Iso,
    [string]$Nome   = "ubuntu-lab",
    [int]$MemoriaMB = 2048,
    [int]$Cpus      = 2,
    [int]$DiscoGB   = 25
)
$ErrorActionPreference = "Stop"

$vbox = "C:\Program Files\Oracle\VirtualBox\VBoxManage.exe"
if (-not (Test-Path $vbox)) { throw "VirtualBox nao encontrado. Instale com: winget install Oracle.VirtualBox" }
if (-not (Test-Path $Iso))  { throw "ISO nao encontrada: $Iso" }

function VBox { & $vbox @args; if ($LASTEXITCODE -ne 0) { throw "Falhou: VBoxManage $args" } }

if ((& $vbox list vms) -match "`"$Nome`"") { throw "Ja existe uma VM chamada $Nome." }

# Rede host-only: usa a primeira existente ou cria uma
$hostonly = (& $vbox list hostonlyifs | Select-String '^Name:\s+(.+)$' | Select-Object -First 1)
if (-not $hostonly) {
    VBox hostonlyif create | Out-Null
    $hostonly = (& $vbox list hostonlyifs | Select-String '^Name:\s+(.+)$' | Select-Object -First 1)
}
$hostonlyNome = $hostonly.Matches[0].Groups[1].Value.Trim()

Write-Host "[*] Criando a VM $Nome ..."
VBox createvm --name $Nome --ostype Ubuntu_64 --register
$pasta = Split-Path ((& $vbox showvminfo $Nome --machinereadable | Select-String '^CfgFile=').ToString().Split('"')[1])

VBox modifyvm $Nome --memory $MemoriaMB --cpus $Cpus --vram 16 `
    --graphicscontroller vmsvga --audio-enabled off `
    --boot1 dvd --boot2 disk --boot3 none --boot4 none `
    --nic1 nat --natpf1 "ssh,tcp,127.0.0.1,2222,,22" `
    --nic2 hostonly --hostonlyadapter2 "$hostonlyNome"

VBox createmedium disk --filename (Join-Path $pasta "$Nome.vdi") --size ($DiscoGB * 1024) --format VDI
VBox storagectl $Nome --name SATA --add sata --controller IntelAhci --portcount 2
VBox storageattach $Nome --storagectl SATA --port 0 --device 0 --type hdd --medium (Join-Path $pasta "$Nome.vdi")
VBox storageattach $Nome --storagectl SATA --port 1 --device 0 --type dvddrive --medium $Iso

Write-Host ""
Write-Host "[+] VM criada em $pasta"
Write-Host "    Rede host-only: $hostonlyNome"
Write-Host "    Para ligar:  & '$vbox' startvm $Nome"
Write-Host "    (ou abra o VirtualBox e clique em Iniciar)"
