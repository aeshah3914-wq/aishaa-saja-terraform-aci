# Infrastructure as Code with Terraform and Azure ACI

**Course:** Cloud Computing & DevOps Engineering  
**Instructor:** M.Sc. Abdelhakim Rashid  
**Project:** Project 2 — CloudScale containerized web application

## Authors

| Student | ID |
| --- | ---: |
| Aishaa Hassan | 3914 |
| Saja Salah | 4292 |

## Project description

This project packages a small CloudScale landing page in Docker, publishes the image to Docker Hub, and deploys it to Azure Container Instances (ACI) with Terraform. Terraform stores state in a private Azure Storage container. GitHub Actions checks Terraform on pull requests, builds an image tagged with the commit SHA on pushes to `main`, and waits for production environment approval before applying infrastructure changes.

**Repository:** [aeshah3914-wq/aishaa-saja-terraform-aci](https://github.com/aeshah3914-wq/aishaa-saja-terraform-aci)  
**Public Docker Hub image repository:** [aishaa3914/cloudscale-project2](https://hub.docker.com/r/aishaa3914/cloudscale-project2)  
**Application port:** TCP 80  
**Deployment URL:** `http://<ACI-FQDN>` (or `http://<ACI-PUBLIC-IP>`)

## Architecture

```mermaid
flowchart LR
  Dev[Students] -->|build| Docker[Docker image]
  Docker -->|push public image| Hub[Docker Hub]
  Dev -->|pull request| PR[GitHub Actions: fmt, validate, plan]
  PR -->|OIDC: pull_request| AzureLoginPR[Azure login]
  Dev -->|push to main| Build[GitHub Actions: build and push SHA tag]
  Build --> Hub
  Build --> Approval[GitHub Environment: production approval]
  Approval -->|OIDC: environment:production| Apply[Terraform apply]
  PR --> Terraform[Terraform]
  Apply --> Terraform
  Terraform --> State[Azure Storage: private tfstate container]
  Terraform --> RG[Resource group: aishaa-proj2-aci-rg]
  RG --> ACI[Azure Container Instance: Linux]
  Hub -->|authenticated image pull| ACI
  ACI --> IP[Public IP + DNS label]
  Browser[Web browser] -->|HTTP :80| IP
```

All Azure resources carry `Project=Project2`, `Environment=production`, and `StudentName=Aishaa Hassan` tags, as required by the handout. The page and author table list both teammates.

## Application and Docker

The page lives in `app/index.html`. The Docker image uses Nginx and exposes port 80. `docker/startup.sh` is the container startup script: it checks that the page exists and then runs Nginx in the foreground, allowing the container runtime to track the process. The Dockerfile configures this script as the image entrypoint; `main.tf` also names the same startup command for ACI.

Build and run locally from the repository root:

```powershell
docker build -t aishaa-project2-aci:local .
docker run --rm -p 8080:80 --name cloudscale-preview aishaa-project2-aci:local
```

Open `http://localhost:8080`. Stop the local preview with Ctrl+C.

### Push the public Docker Hub image

1. Create a **public** Docker Hub repository named `cloudscale-project2` under the `aishaa3914` namespace.
2. Create a Docker Hub access token in Docker Hub account settings. Do not put the token in source code, a `.tfvars` file, or chat.
3. Sign in interactively and push the local image:

   ```powershell
   docker login --username <DOCKERHUB_USERNAME>
   docker tag aishaa-project2-aci:local <DOCKERHUB_USERNAME>/cloudscale-project2:local
   docker push <DOCKERHUB_USERNAME>/cloudscale-project2:local
   ```

   Docker prompts for the token without requiring it in the command. Use Docker Desktop's credential helper when offered.
4. Confirm the `local` tag appears in the public repository. GitHub Actions later publishes an additional immutable tag equal to the commit SHA.

## Azure and Terraform setup

### 1. Check the Azure for Students subscription first

Azure Policy on the signed-in **Azure for Students** subscription allows `Italy North`, `Switzerland North`, `Germany West Central`, `Poland Central`, and `France Central`. The selected deployment region is **Italy North** (`italynorth`): it appears in the allowed policy values and in the provider location lists for ACI container groups, Storage accounts, and User Assigned Managed Identities. `Microsoft.ContainerInstance` and `Microsoft.Storage` are registered; `Microsoft.ManagedIdentity` was registered for GitHub OIDC.

The signed-in account has the **Owner** role on the Azure for Students subscription. Provider location metadata confirms that ACI is offered in Italy North, but this does not guarantee available quota; if Azure rejects deployment for capacity, capture that exact error and choose another allowed region from the list above.

Sign in to Azure CLI and verify the active subscription:

```powershell
az login
az account list --output table
az account show --query "{name:name, id:id, tenantId:tenantId, user:user.name}" --output json
```

### 2. Bootstrap the remote state storage

Terraform's AzureRM backend stores state in a private Blob container. The bootstrap is separate because Terraform cannot initialize a backend that does not exist yet.

> **Cost and access:** The script creates a resource group and a Standard LRS storage account, which can incur Azure charges. Review the expected charge and confirm the region before running it. Remote state access uses Microsoft Entra ID; the user and CI identity need `Storage Blob Data Contributor` on the state container. The script prints the exact scope but does not grant that role automatically.

```powershell
.
scripts\bootstrap-state.ps1 -Location "italynorth" -SubscriptionId "<SUBSCRIPTION_ID>"
```

The script writes only non-secret backend names to the ignored local file `backend.local.hcl`. It does not print or store the temporary storage account key used to create the private container. Grant the least-privilege Blob Data role to the local account and later to the GitHub OIDC principal at the **container** scope; do not grant it at the subscription scope.

### 3. Configure Terraform inputs and initialize

Set the Docker Hub username and access token in the current PowerShell session. The sensitive token is entered at a hidden prompt and kept in process memory; do not save it in a `.tfvars` file.

```powershell
$env:TF_VAR_dockerhub_username = Read-Host "Docker Hub username"
$secureToken = Read-Host "Docker Hub access token" -AsSecureString
$tokenPointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secureToken)
try {
    $env:TF_VAR_dockerhub_token = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($tokenPointer)
} finally {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($tokenPointer)
}
$env:TF_VAR_location = "italynorth"

terraform init -backend-config=backend.local.hcl
terraform fmt -recursive
terraform validate
terraform plan
```

Terraform creates the resource group `aishaa-proj2-aci-rg` and an ACI group named `aishaa-saja-proj2-aci`. The ACI group uses a public IP, DNS label, HTTP port 80, and a Docker Hub image. Registry credentials are declared as sensitive input variables, so Terraform hides them in normal CLI output. Terraform state still records the ACI registry credential; keep the state container private and protected.

When finished with local planning, clear the current shell's token variables:

```powershell
Remove-Item Env:TF_VAR_dockerhub_token
Remove-Item Env:TF_VAR_dockerhub_username
```

`outputs.tf` reports the public IP, FQDN, and full URL after a successful apply.

## GitHub Actions and OIDC

`.github/workflows/terraform.yml` has two paths:

1. **Pull request to `main`:** formats Terraform, initializes the remote backend, validates the configuration, and runs a plan. Azure authentication uses the immutable GitHub OIDC subject `repo:aeshah3914-wq@273965360/aishaa-saja-terraform-aci@1494035293:pull_request`.
2. **Push to `main`:** builds and pushes the Docker image as `<username>/cloudscale-project2:<commit-sha>`. The Terraform apply job waits on the `production` GitHub Environment and deploys that exact image tag. Azure OIDC uses the subject `repo:aeshah3914-wq@273965360/aishaa-saja-terraform-aci@1494035293:environment:production`.

GitHub repositories created after July 15, 2026 use immutable OIDC subjects that include owner and repository IDs. This repository's two subjects above were confirmed from a real workflow token exchange. See [GitHub's OIDC reference](https://docs.github.com/en/actions/reference/security/oidc).

### Configure GitHub repository secrets and variables

Add these **Actions secrets** in **Settings → Secrets and variables → Actions**:

| Secret | Value |
| --- | --- |
| `AZURE_CLIENT_ID` | Client ID for the OIDC app registration or user-assigned managed identity |
| `AZURE_TENANT_ID` | Microsoft Entra tenant ID |
| `AZURE_SUBSCRIPTION_ID` | Azure for Students subscription ID |
| `DOCKERHUB_USERNAME` | Docker Hub username |
| `DOCKERHUB_TOKEN` | Docker Hub access token |
| `TFSTATE_RESOURCE_GROUP` | State resource group name printed by the bootstrap script |
| `TFSTATE_STORAGE_ACCOUNT` | State storage account name printed by the bootstrap script |
| `TFSTATE_CONTAINER` | `tfstate` |

`AZURE_LOCATION` is an optional repository **Actions variable**; the workflow and Terraform default to the confirmed `italynorth` region if it is not set.

### Configure Azure federation and GitHub approval

1. Create or select an Entra app registration for GitHub Actions. If the student tenant does not permit app registrations, use a user-assigned managed identity that supports federated credentials. The identity needs **Contributor** at the subscription scope to create the required resource group, plus **Storage Blob Data Contributor** on the state container. Assigning these roles changes access; obtain the subscription owner's approval first.
2. Add federated credentials to the same identity, with the exact subject format emitted by GitHub. This repository uses immutable subjects:
   - Pull request: `repo:aeshah3914-wq@273965360/aishaa-saja-terraform-aci@1494035293:pull_request`.
   - Production environment: `repo:aeshah3914-wq@273965360/aishaa-saja-terraform-aci@1494035293:environment:production`.
   - Audience: `api://AzureADTokenExchange`.
3. In GitHub, open **Settings → Environments → New environment**, create `production`, then configure **Required reviewers** and prevent self-review if available. This reviewer rule is a repository setting; YAML cannot enforce it by itself.
4. Add a PR branch protection rule for `main` if your instructor expects the PR plan to pass before merging.

Keep all credentials in GitHub Secrets or interactive prompts. Never commit tokens, `terraform.tfstate`, `.tfvars`, backend access keys, or `.terraform/`.

## Lab manual: end-to-end steps

1. **Confirm the subscription.** Select the Azure for Students subscription in Portal, confirm your role, inspect the allowed-locations policy, and ensure `Microsoft.ContainerInstance` is registered.
2. **Build the app image.** Run `docker build -t aishaa-project2-aci:local .`. The Dockerfile copies the web page and startup script into Nginx.
3. **Run the local preview.** Run `docker run --rm -p 8080:80 aishaa-project2-aci:local`, open `http://localhost:8080`, and verify both authors' names and IDs.
4. **Publish the image.** Create the public Docker Hub repository, log in interactively, tag the image with the repository name, and push the `local` tag.
5. **Bootstrap state.** After reviewing storage cost and selecting an allowed region, run `scripts/bootstrap-state.ps1`. This creates the remote backend resource group, storage account, and private container.
6. **Grant least-privilege state access.** Give the local identity Blob Data Contributor at the state container scope. Later, grant the GitHub OIDC identity the same role at that scope.
7. **Initialize Terraform.** Enter the Docker Hub username and token interactively, set the allowed region, and run `terraform init -backend-config=backend.local.hcl`.
8. **Inspect the plan.** Run `terraform fmt -recursive`, `terraform validate`, and `terraform plan`. Read each planned resource before approving an apply.
9. **Publish the project repository.** Create or use the team's GitHub repository, store CI credentials in Actions Secrets, and add the location as an Actions variable.
10. **Enable OIDC and the deployment gate.** Configure the pull-request and `production` federated subjects, then add a required reviewer to GitHub's `production` Environment.
11. **Open a pull request.** Push a feature branch and open a PR to `main`. The workflow runs formatting, validation, and plan.
12. **Deploy through main.** After review and merge, Actions pushes a SHA-tagged Docker image. A designated reviewer approves the `production` deployment job, which runs Terraform apply.
13. **Verify the deployment.** Open the Terraform output URL and confirm both authors appear. In Azure Portal, check the application resource group and ACI group. Capture genuine screenshots for the report.

## Screenshots

Save genuine screenshots under `screenshots/` with these filenames. Do not replace them with terminal text or mock images.
The image links below are the required submission locations; the actual captures still need to be added after their corresponding Docker, Terraform, GitHub, and Azure steps have run.

1. Docker image build success
2. Image pushed to Docker Hub
3. `terraform plan`
4. `terraform apply`
5. Successful plan on a pull request
6. Approved production apply
7. App in the browser
8. Azure Portal resource group and resources

<!-- Add each actual capture at the matching path below. -->

![1. Docker build success](screenshots/01-docker-build.png)
![2. Docker Hub push](screenshots/02-dockerhub-push.png)
![3. Terraform plan](screenshots/03-terraform-plan.png)
![4. Terraform apply](screenshots/04-terraform-apply.png)
![5. Successful PR plan](screenshots/05-pr-plan.png)
![6. Approved production apply](screenshots/06-approved-apply.png)
![7. Application in browser](screenshots/07-app-browser.png)
![8. Azure Portal resources](screenshots/08-azure-resources.png)

## Suggested team commits

Keep every commit under the GitHub account of the person who actually made it. Do not use another teammate's name or email as the commit author.

| Contributor | Suggested contribution |
| --- | --- |
| Aishaa Hassan | App and Docker files; local build and Docker Hub setup; Terraform variables, resources, outputs, and local plan |
| Saja Salah | Review/author the GitHub Actions workflow and OIDC setup; configure the production reviewer; capture PR/apply/Azure screenshots and review the lab manual |

Make at least six meaningful commits across both accounts as the work progresses. The current local history contains eight commits authored by Aishaa; Saja must make at least one genuine commit from her own account before submission. Suggested contributions are listed above. The final repository should show actual commits from both students.
Deployment Verification (Saja Salah)
- I opened the public URL and confirmed that the application loads: http://aishaa-saja-39144292-p2.italynorth.azurecontainer.io
- A pull request runs terraform plan, so changes can be reviewed before deployment.
- A push to main runs terraform apply only after manual approval in the production environment.
