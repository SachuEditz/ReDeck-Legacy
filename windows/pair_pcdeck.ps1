# One-time setup of a dedicated, forwarding-only local RSA key.
# Run while the verified PC Deck USB relay is listening on 127.0.0.1:2222.
$ErrorActionPreference = 'Stop'
$folder = Join-Path $env:LOCALAPPDATA 'PCDeck'
$key = Join-Path $folder 'ipod_rsa'
$pub = "$key.pub"
New-Item -ItemType Directory -Force -Path $folder | Out-Null
if (-not (Test-Path $key)) {
    Write-Host "Generating a key only for PC Deck's local iPod tunnel."
    Write-Host "For automatic connection, press Enter twice at the passphrase prompts."
    & ssh-keygen.exe -t rsa -b 2048 -f $key -C "PCDeck-iPod"
    if ($LASTEXITCODE -ne 0) { throw "Key generation failed" }
}
if (-not (Test-Path $pub)) { throw "Public key missing. Restore it or use a new key." }
$me = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
& icacls.exe $key /inheritance:r /grant:r "${me}:(R)" | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Could not restrict private key permissions" }

# Force a harmless command for a session request; -N remote forwarding never opens a session.
# Do not disable host verification and do not change the SSH server configuration.
$staged = Join-Path $folder ('pair-' + [guid]::NewGuid() + '.pub')
$restricted = 'command="/bin/false",no-agent-forwarding,no-X11-forwarding,no-pty ' + (Get-Content -Raw $pub).Trim()
try {
    [IO.File]::WriteAllText($staged, $restricted + "`n", [Text.Encoding]::ASCII)
    Write-Host "Enter your iPod mobile SSH password when asked (twice)."
    & scp.exe -O -P 2222 -o StrictHostKeyChecking=yes -o HostKeyAlgorithms=+ssh-rsa $staged 'mobile@127.0.0.1:/var/mobile/pcdeck-pair.pub'
    if ($LASTEXITCODE -ne 0) { throw "Public key transfer failed" }
    & ssh.exe -p 2222 -o StrictHostKeyChecking=yes -o HostKeyAlgorithms=+ssh-rsa mobile@127.0.0.1 'umask 077; mkdir -p ~/.ssh && chmod 700 ~/.ssh && touch ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys && (grep -Fqx -f /var/mobile/pcdeck-pair.pub ~/.ssh/authorized_keys || cat /var/mobile/pcdeck-pair.pub >> ~/.ssh/authorized_keys) && rm /var/mobile/pcdeck-pair.pub'
    if ($LASTEXITCODE -ne 0) { throw "Installing the public key failed" }
    Write-Host "Pairing installed. Stop any manual reverse SSH tunnel, enable Automatic USB tunnel in the companion, and press Start."
    Write-Host "Never share the private ipod_rsa file. The dedicated key does not permit an interactive session."
} finally {
    Remove-Item -LiteralPath $staged -Force -ErrorAction SilentlyContinue
}
