[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$Location,

    [string]$SubscriptionId
)

$ErrorActionPreference = "Stop"

if (-not (Get-Command az -ErrorAction SilentlyContinue)) {
    throw "Azure CLI is required. Install it, reopen PowerShell, and sign in with 'az login'."
}

if ($SubscriptionId) {
    az account set --subscription $SubscriptionId
    if ($LASTEXITCODE -ne 0) { throw "Could not select the requested subscription." }
}

$account = az account show --query "{id:id, tenantId:tenantId}" --output json | ConvertFrom-Json
if ($LASTEXITCODE -ne 0 -or -not $account.id) {
    throw "No Azure CLI session is active. Run 'az login' and try again."
}

$stateResourceGroup = "aishaa-proj2-tfstate-rg"
$containerName = "tfstate"
$storageAccountName = "aishaa3914tf" + (Get-Random -Minimum 100000 -Maximum 999999).ToString()

$containerInstanceProvider = az provider show --namespace Microsoft.ContainerInstance --query registrationState --output tsv
if ($LASTEXITCODE -ne 0 -or $containerInstanceProvider -ne "Registered") {
    throw "Microsoft.ContainerInstance is not registered yet. Wait for registration to finish in Azure Portal."
}

Write-Host "Creating Terraform state storage in '$Location' for subscription $($account.id)."
Write-Host "Confirm this region is allowed by your Azure for Students policy before continuing."

az group create --name $stateResourceGroup --location $Location --tags Project=Project2 Environment=production StudentName="Aishaa Hassan" --output none
if ($LASTEXITCODE -ne 0) { throw "Could not create the Terraform state resource group." }

$nameCheck = az storage account check-name --name $storageAccountName --output json | ConvertFrom-Json
if ($LASTEXITCODE -ne 0 -or -not $nameCheck.nameAvailable) {
    throw "Generated storage name '$storageAccountName' is unavailable. Run the script again."
}

az storage account create `
    --name $storageAccountName `
    --resource-group $stateResourceGroup `
    --location $Location `
    --sku Standard_LRS `
    --kind StorageV2 `
    --min-tls-version TLS1_2 `
    --https-only true `
    --allow-blob-public-access false `
    --tags Project=Project2 Environment=production StudentName="Aishaa Hassan" `
    --output none
if ($LASTEXITCODE -ne 0) { throw "Could not create the state storage account." }

# Container creation uses the account key only in process memory. The key is
# never written to a file or printed. Terraform itself uses Entra ID / Azure CLI.
$storageKey = az storage account keys list --resource-group $stateResourceGroup --account-name $storageAccountName --query "[0].value" --output tsv
if ($LASTEXITCODE -ne 0 -or -not $storageKey) { throw "Could not retrieve the temporary storage key for container bootstrap." }
az storage container create --name $containerName --account-name $storageAccountName --account-key $storageKey --public-access off --output none
if ($LASTEXITCODE -ne 0) { throw "Could not create the private state container." }
$storageKey = $null

$backendConfig = @"
resource_group_name  = "$stateResourceGroup"
storage_account_name = "$storageAccountName"
container_name       = "$containerName"
key                  = "project2.tfstate"
use_azuread_auth     = true
use_cli              = true
"@
Set-Content -LiteralPath "backend.local.hcl" -Value $backendConfig -Encoding ascii

$containerScope = "/subscriptions/$($account.id)/resourceGroups/$stateResourceGroup/providers/Microsoft.Storage/storageAccounts/$storageAccountName/blobServices/default/containers/$containerName"
Write-Host "State container created. Local backend settings are in ignored file backend.local.hcl (no keys or tokens)."
Write-Host "Grant 'Storage Blob Data Contributor' on this container to the user and GitHub OIDC identity before Terraform init in CI:"
Write-Host "  az role assignment create --assignee-object-id <principal-object-id> --assignee-principal-type User --role 'Storage Blob Data Contributor' --scope '$containerScope'"
Write-Host "State resource group: $stateResourceGroup"
Write-Host "Storage account: $storageAccountName"
Write-Host "Container: $containerName"
Write-Host "Location: $Location"
