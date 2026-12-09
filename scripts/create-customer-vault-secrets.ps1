$ErrorActionPreference = 'Stop'

$region = $env:OCI_REGION
$compartmentId = $env:OCI_COMPARTMENT_ID
$vaultId = $env:OCI_VAULT_ID
$keyId = $env:OCI_VAULT_KEY_ID
$appUsername = $env:CUSTOMER_DB_USERNAME
$localConfig = Join-Path $PSScriptRoot 'local-oci-config.ps1'
if (Test-Path -LiteralPath $localConfig) { . $localConfig }
if (-not $region) { $region = 'af-casablanca-1' }
if (-not $compartmentId -or -not $vaultId -or -not $keyId -or -not $appUsername) {
    throw 'Set OCI_COMPARTMENT_ID, OCI_VAULT_ID, OCI_VAULT_KEY_ID, and CUSTOMER_DB_USERNAME, or provide an ignored scripts/local-oci-config.ps1.'
}
$projectRoot = Split-Path -Parent $PSScriptRoot
$ociCommand = Get-Command oci.exe -ErrorAction SilentlyContinue
if ($ociCommand) {
    $oci = $ociCommand.Source
} else {
    $oci = Join-Path $env:TEMP 'ecommerce-oke-oci-cli\Scripts\oci.exe'
}
if (-not (Test-Path -LiteralPath $oci)) {
    throw 'OCI CLI was not found. Install/configure OCI CLI with profile DEFAULT, then rerun.'
}

function Invoke-OciCli {
    param(
        [Parameter(Mandatory = $true)][string]$Arguments,
        [Parameter(Mandatory = $true)][string]$Operation
    )

    $startInfo = New-Object System.Diagnostics.ProcessStartInfo
    $startInfo.FileName = $oci
    $startInfo.Arguments = $Arguments
    $startInfo.WorkingDirectory = $projectRoot
    $startInfo.UseShellExecute = $false
    $startInfo.CreateNoWindow = $true
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true

    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $startInfo
    try {
        [void]$process.Start()
        $stdoutTask = $process.StandardOutput.ReadToEndAsync()
        $stderrTask = $process.StandardError.ReadToEndAsync()
        $process.WaitForExit()
        $stdout = $stdoutTask.Result
        $stderr = $stderrTask.Result

        if ($process.ExitCode -ne 0) {
            throw "OCI CLI failed during '$Operation' (exit code $($process.ExitCode)). Stderr was captured separately; no secret payload was printed."
        }

        # OCI progress messages may be written to stderr even when the command
        # succeeds. They are intentionally kept separate from the JSON output.
        return $stdout
    }
    finally {
        $process.Dispose()
    }
}

function New-OciVaultSecret {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][string]$Value
    )

    $payloadName = 'customer-vault-' + [guid]::NewGuid().ToString('N') + '.json'
    $payloadRelativePath = 'scripts/' + $payloadName
    $payloadFile = Join-Path $PSScriptRoot $payloadName
    try {
        $request = @{
            compartmentId        = $compartmentId
            keyId                = $keyId
            secretName           = $Name
            secretContentContent = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Value))
            secretContentStage   = 'CURRENT'
            vaultId              = $vaultId
            waitForState         = @('ACTIVE')
        } | ConvertTo-Json -Depth 5 -Compress

        $utf8WithoutBom = New-Object System.Text.UTF8Encoding($false)
        [IO.File]::WriteAllText($payloadFile, $request, $utf8WithoutBom)
        $jsonUri = 'file://' + $payloadRelativePath
        $arguments = 'vault secret create-base64 --from-json "{0}" --profile DEFAULT --region {1}' -f $jsonUri, $region
        $response = Invoke-OciCli -Arguments $arguments -Operation "create secret $Name"
        $metadata = $response | ConvertFrom-Json

        [pscustomobject]@{
            secretName = $Name
            state      = $metadata.data.'lifecycle-state'
        }
    }
    finally {
        if (Test-Path -LiteralPath $payloadFile) {
            Remove-Item -LiteralPath $payloadFile -Force
        }
    }
}

$listArguments = 'vault secret list --compartment-id {0} --vault-id {1} --all --profile DEFAULT --region {2}' -f $compartmentId, $vaultId, $region
$listJson = Invoke-OciCli -Arguments $listArguments -Operation 'list Vault secret metadata'
$inventory = $listJson | ConvertFrom-Json
$existingNames = @($inventory.data | ForEach-Object { $_.'secret-name' })

$createUsername = $existingNames -notcontains 'customer-db-username'
$createPassword = $existingNames -notcontains 'customer-db-password'

if (-not $createUsername) {
    Write-Host 'customer-db-username already exists; leaving it unchanged.'
}
if (-not $createPassword) {
    Write-Host 'customer-db-password already exists; leaving it unchanged.'
}
if (-not $createUsername -and -not $createPassword) {
    Write-Host 'Both application secrets are already present. No changes made.'
    return
}

$passwordSecure = $null
$passwordPtr = [IntPtr]::Zero
$passwordPlain = $null
try {
    if ($createPassword) {
        $passwordSecure = Read-Host 'Mot de passe pour le rÃ´le PostgreSQL customer_app' -AsSecureString
        $passwordPtr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($passwordSecure)
        $passwordPlain = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($passwordPtr)
        if ([string]::IsNullOrWhiteSpace($passwordPlain)) {
            throw 'The application password cannot be empty.'
        }
    }

    if ($createUsername) {
        New-OciVaultSecret -Name 'customer-db-username' -Value $appUsername
    }
    if ($createPassword) {
        New-OciVaultSecret -Name 'customer-db-password' -Value $passwordPlain
    }
}
finally {
    $passwordPlain = $null
    if ($passwordPtr -ne [IntPtr]::Zero) {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($passwordPtr)
    }
    if ($passwordSecure) {
        $passwordSecure.Dispose()
    }
}
