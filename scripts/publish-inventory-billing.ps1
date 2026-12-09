$ErrorActionPreference = 'Stop'
$localConfig = Join-Path $PSScriptRoot 'local-oci-config.ps1'
if (Test-Path -LiteralPath $localConfig) { . $localConfig }
$registry = if ($env:OCI_REGISTRY) { $env:OCI_REGISTRY } elseif ($registry) { $registry } else { 'af-casablanca-1.ocir.io' }
$ocirNamespace = if ($env:OCIR_NAMESPACE) { $env:OCIR_NAMESPACE } else { $ocirNamespace }
$username = if ($env:OCIR_USERNAME) { $env:OCIR_USERNAME } else { $username }
if (-not $ocirNamespace -or -not $username) { throw 'Set OCIR_NAMESPACE and OCIR_USERNAME or provide an ignored scripts/local-oci-config.ps1.' }
$imageTag = $env:IMAGE_TAG
if (-not $imageTag) {
    $commit = & git rev-parse --short=12 HEAD 2>$null
    if ($LASTEXITCODE -eq 0 -and $commit) { $imageTag = $commit.Trim() } else { $imageTag = 'manual-' + (Get-Date -Format 'yyyyMMddHHmmss') }
}
$images = @(
    "$registry/$ocirNamespace/ecommerce/inventory-service:$imageTag",
    "$registry/$ocirNamespace/ecommerce/billing-service:$imageTag"
)
$secureToken = Read-Host 'Saisir localement le jeton Auth Token OCI pour publier les images' -AsSecureString
$tokenPtr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secureToken)
$loggedIn = $false

try {
    $token = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($tokenPtr)
    $token | docker login $registry --username $username --password-stdin
    if ($LASTEXITCODE -ne 0) { throw 'Ã‰chec de la connexion OCIR.' }
    $loggedIn = $true

    foreach ($image in $images) {
        docker push $image
        if ($LASTEXITCODE -ne 0) { throw "Ã‰chec de publication: $image" }
    }
}
finally {
    if ($loggedIn) { docker logout $registry | Out-Null }
    if ($tokenPtr -ne [IntPtr]::Zero) {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($tokenPtr)
    }
    Remove-Variable token, secureToken -ErrorAction SilentlyContinue
}
