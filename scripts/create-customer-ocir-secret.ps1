$ErrorActionPreference = 'Stop'

$registry = 'af-casablanca-1.ocir.io'
$namespace = 'commerce'
$env:KUBECONFIG = Join-Path $env:TEMP 'ecommerce-oke-private-kubeconfig'
$env:OCI_CLI_SUPPRESS_FILE_PERMISSIONS_WARNING = 'True'
$ociBin = Join-Path $env:TEMP 'ecommerce-oke-oci-cli\Scripts'
if (Test-Path -LiteralPath $ociBin) {
    $env:PATH = "$ociBin;$env:PATH"
}

$kubectlCommand = Get-Command kubectl.exe -ErrorAction SilentlyContinue
if ($kubectlCommand) {
    $kubectl = $kubectlCommand.Source
} else {
    $kubectl = 'C:\Program Files\Docker\Docker\resources\bin\kubectl.exe'
}
if (-not (Test-Path -LiteralPath $kubectl)) {
    throw 'kubectl was not found.'
}
if (-not (Test-Path -LiteralPath $env:KUBECONFIG)) {
    throw 'Private OKE kubeconfig was not found. Reopen the Bastion tunnel first.'
}

$ociUsername = Read-Host 'Nom OCIR du compte pull (namespace/domaine/utilisateur)'
$tokenSecure = Read-Host 'Auth Token du compte pull en lecture seule' -AsSecureString
$tokenPtr = [IntPtr]::Zero
$tokenPlain = $null

try {
    $tokenPtr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($tokenSecure)
    $tokenPlain = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($tokenPtr)
    if ([string]::IsNullOrWhiteSpace($ociUsername) -or [string]::IsNullOrWhiteSpace($tokenPlain)) {
        throw 'OCIR username and pull token are required.'
    }

    $auth = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("${ociUsername}:$tokenPlain"))
    $registryAuth = @{}
    $registryAuth[$registry] = @{
        username = $ociUsername
        password = $tokenPlain
        auth     = $auth
    }
    $dockerConfig = @{ auths = $registryAuth } | ConvertTo-Json -Depth 5 -Compress
    $dockerConfigBase64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($dockerConfig))

    $secret = @{
        apiVersion = 'v1'
        kind       = 'Secret'
        metadata   = @{ name = 'customer-ocir'; namespace = $namespace }
        type       = 'kubernetes.io/dockerconfigjson'
        data       = @{ '.dockerconfigjson' = $dockerConfigBase64 }
    } | ConvertTo-Json -Depth 7 -Compress

    $secret | & $kubectl --server='https://127.0.0.1:16443' --tls-server-name='10.0.3.9' apply -f -
    if ($LASTEXITCODE -ne 0) {
        throw 'Kubernetes did not accept customer-ocir. The token was not printed.'
    }
}
finally {
    $tokenPlain = $null
    $dockerConfig = $null
    $secret = $null
    if ($tokenPtr -ne [IntPtr]::Zero) {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($tokenPtr)
    }
    if ($tokenSecure) {
        $tokenSecure.Dispose()
    }
}
