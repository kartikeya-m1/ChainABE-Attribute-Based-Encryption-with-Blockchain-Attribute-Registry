<#!
Demo automation script for the toy on-chain Attribute-Based Encryption project.
Run from project root:  powershell -ExecutionPolicy Bypass -File .\demo.ps1
Optional switches:
  -ForceNpmInstall   Re-run npm install even if node_modules exists
  -KeepNode          Do not stop the spawned Hardhat node on exit
  -NoColor           Disable ANSI color output
#>
param(
  [switch]$ForceNpmInstall,
  [switch]$KeepNode,
  [switch]$NoColor
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# ANSI color helpers (fallback to plain if disabled)
if ($NoColor -or -not ($Host.UI.SupportsVirtualTerminal)) {
  $cInfo = $cWarn = $cErr = $cOk = $cDim = ''
  $cReset = ''
} else {
  $cInfo = "`e[36m"; $cWarn = "`e[33m"; $cErr = "`e[31m"; $cOk = "`e[32m"; $cDim = "`e[90m"; $cReset = "`e[0m"
}
function Write-Info($m){ Write-Host "$cInfo[i]$cReset $m" }
function Write-Ok($m){ Write-Host "$cOk[OK]$cReset $m" }
function Write-Warn($m){ Write-Host "$cWarn[!]$cReset $m" }
function Write-Err($m){ Write-Host "$cErr[x]$cReset $m" }

# Move to script directory (handles spaces in path)
Push-Location -LiteralPath $PSScriptRoot
$root = (Get-Location).ProviderPath

# --- Checks ---
function Assert-Command($name) {
  if (-not (Get-Command $name -ErrorAction SilentlyContinue)) {
    throw "Required command '$name' not found in PATH"
  }
}
Assert-Command node
Assert-Command npm
Assert-Command npx
Assert-Command python

# --- NPM Install / Compile ---
if ($ForceNpmInstall -or -not (Test-Path node_modules)) {
  Write-Info "Installing npm dependencies..."
  npm install | Write-Host
  Write-Ok "npm install complete"
} else { Write-Info "node_modules present; skipping npm install (use -ForceNpmInstall to override)" }

Write-Info "Compiling contracts..."
npx hardhat compile | Write-Host
Write-Ok "Compile complete"

# --- Start Hardhat node (background) ---
$port = 8545
function Test-PortOpen($p){
  try {
    $client = New-Object System.Net.Sockets.TcpClient
    $iar = $client.BeginConnect('127.0.0.1',$p,$null,$null)
    if ($iar.AsyncWaitHandle.WaitOne(300)) { $client.EndConnect($iar); $client.Close(); return $true }
    $client.Close(); return $false
  } catch { return $false }
}

$nodeAlready = Test-PortOpen $port
if ($nodeAlready) {
  Write-Warn "Port $port already open; assuming Hardhat node running. Will reuse."
  $hardhatProc = $null
} else {
  Write-Info "Starting Hardhat node..."
  # Start a new PowerShell process minimized to run the node
  $hardhatProc = Start-Process -FilePath "powershell" -ArgumentList "-NoLogo","-NoProfile","-ExecutionPolicy","Bypass","-Command","npx hardhat node" -WindowStyle Minimized -PassThru
  # Wait for port to open
  $deadline = (Get-Date).AddSeconds(20)
  while (-not (Test-PortOpen $port)) {
    if ((Get-Date) -gt $deadline) { throw "Timed out waiting for Hardhat node to start" }
    Start-Sleep -Milliseconds 400
  }
  Write-Ok "Hardhat node running (PID $($hardhatProc.Id))"
}

# --- Deploy & Seed ---
Write-Info "Deploying and seeding contract..."
$deployOutput = npx hardhat run --network localhost scripts/deploy.js 2>&1
$deployOutputStr = $deployOutput | Out-String
Write-Host $deployOutputStr

if (-not ($deployOutputStr -match 'CONTRACT=\s*(0x[0-9a-fA-F]{40})')) { throw "Could not parse CONTRACT address from deploy output" }
$contractAddress = $Matches[1]
if (-not ($deployOutputStr -match 'USER=\s*(0x[0-9a-fA-F]{40})')) { throw "Could not parse USER address from deploy output" }
$userAddress = $Matches[1]
Write-Ok "Deployed contract: $contractAddress"
Write-Ok "Demo user address: $userAddress"

# --- Python virtual env & requirements ---
$venvPath = Join-Path $root 'python_client/.venv'
$pyExec = Join-Path $venvPath 'Scripts/python.exe'
if (-not (Test-Path $pyExec)) {
  Write-Info "Creating Python virtual environment..."
  python -m venv $venvPath
  Write-Ok "Virtual environment created"
}

Write-Info "Installing Python requirements..."
& $pyExec -m pip install --upgrade pip > $null
& $pyExec -m pip install -r python_client/requirements.txt | Write-Host
Write-Ok "Python dependencies installed"

# --- Create client_config.json ---
$configPath = Join-Path 'python_client' 'client_config.json'
$configObj = @{ rpc = 'http://127.0.0.1:8545'; contract_address = $contractAddress; user_address = $userAddress }
$configJson = ($configObj | ConvertTo-Json -Depth 3)
$configJson | Set-Content -Path $configPath -Encoding UTF8
Write-Ok "Wrote $configPath"

# --- Run Python client ---
Write-Info "Running Python ABE client demo..."
& $pyExec (Join-Path $root 'python_client/client.py') | Write-Host
Write-Ok "Client run complete"

if ($hardhatProc -and -not $KeepNode) {
  Write-Info "Stopping Hardhat node (PID $($hardhatProc.Id))"
  try { Stop-Process -Id $hardhatProc.Id -Force } catch { Write-Warn "Failed to stop node: $_" }
}

Write-Host "`n${cOk}DONE${cReset} Demo finished.`n"
Write-Host "Summary:"
Write-Host " Contract: $contractAddress"
Write-Host " Demo User: $userAddress"
Write-Host " Config: python_client/client_config.json"
Write-Host " To rerun client only: cd python_client; ..\\python_client\\.venv\\Scripts\\python.exe client.py"

Pop-Location
