<#
.SYNOPSIS
    Kiem tra ha tang ao hoa Hyper-V Core, mang ao 2 vung, may ao, snapshot va tuong lua Lop 1.
.DESCRIPTION
    Chay qua PowerShell Remoting tren HYPERV-CORE (192.168.187.200):
      Enter-PSSession -ComputerName 192.168.187.200 -Credential Administrator
#>

Write-Host "=== 1. DANH SACH VIRTUAL SWITCH (2 VUNG MANG) ===" -ForegroundColor Cyan
Get-VMSwitch | Select-Object Name, SwitchType | Format-Table -AutoSize

Write-Host "=== 2. DANH SACH MAY AO & TAI NGUYEN ===" -ForegroundColor Cyan
Get-VM | Select-Object Name, State, ProcessorCount,
    @{N='RAM_MB'; E={[math]::Round($_.MemoryAssigned / 1MB, 0)}}, Uptime | Format-Table -AutoSize

Write-Host "=== 3. CARD MANG GAN VAO 2 MAY AO ===" -ForegroundColor Cyan
Get-VMNetworkAdapter -VMName app-2324802010281, data-2324802010281 |
    Select-Object VMName, Name, SwitchName, MacAddress | Format-Table -AutoSize

Write-Host "=== 4. CHECKPOINT / SNAPSHOT ===" -ForegroundColor Cyan
Get-VMSnapshot -VMName app-2324802010281, data-2324802010281 |
    Select-Object VMName, Name, CreationTime | Format-Table -AutoSize

Write-Host "=== 5. TUONG LUA LOP 1 (WINDOWS DEFENDER FIREWALL TREN HYPERV-CORE) ===" -ForegroundColor Cyan
Get-NetFirewallProfile | Select-Object Name, Enabled, DefaultInboundAction, DefaultOutboundAction | Format-Table -AutoSize

Get-NetFirewallRule -Enabled True -Direction Inbound |
    Where-Object { $_.DisplayName -match "Windows Remote Management|Hyper-V" } |
    Select-Object DisplayName, Profile, Action | Format-Table -AutoSize
